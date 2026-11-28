import type { Request, Response } from 'express';
import { z } from 'zod';
import { UserModel } from '../models/User.js';
import { RoomModel } from '../models/Room.js';
import {
  consumeRefreshToken,
  issueRefreshToken,
  revokeRefreshToken,
  signAccessToken,
  signMergeToken,
  verifyMergeToken,
  type UserKind,
} from '../auth/tokens.js';
import { getDummyHash, hashPassword, verifyPassword } from '../auth/password.js';
import { verifyGoogleIdToken } from '../auth/google.js';
import { persistOwnedRooms } from '../services/roomLifecycle.js';

const MAX_DISPLAY_NAME_LENGTH = 15;

const emailSchema = z.string().trim().toLowerCase().pipe(z.email().max(254));
const passwordSchema = z.string().min(8).max(128);

const registerSchema = z.object({
  email: emailSchema,
  password: passwordSchema,
  displayName: z.string().trim().min(1).max(MAX_DISPLAY_NAME_LENGTH),
});

const loginSchema = z.object({
  email: emailSchema,
  // En login no se exige el mínimo: solo se compara con el hash.
  password: z.string().min(1).max(128),
});

const googleSchema = z.object({ idToken: z.string().min(1).max(4096) });
const refreshSchema = z.object({ refreshToken: z.string().min(1).max(200) });
const mergeSchema = z.object({ mergeToken: z.string().min(1).max(2000) });

const INVALID_CREDENTIALS = 'Email o contraseña incorrectos';

interface PublicUser {
  id: string;
  kind: UserKind;
  email?: string;
  displayName?: string;
}

function toPublicUser(user: {
  _id: { toString(): string };
  kind: string;
  email?: string | null;
  displayName?: string | null;
}): PublicUser {
  return {
    id: user._id.toString(),
    kind: user.kind as UserKind,
    ...(user.email ? { email: user.email } : {}),
    ...(user.displayName ? { displayName: user.displayName } : {}),
  };
}

async function sendSession(
  res: Response,
  user: PublicUser,
  status = 200,
  extra: Record<string, unknown> = {},
): Promise<void> {
  res.status(status).json({
    accessToken: signAccessToken({ userId: user.id, kind: user.kind }),
    refreshToken: await issueRefreshToken(user.id),
    user,
    ...extra,
  });
}

function badRequest(res: Response, error: z.ZodError): void {
  const field = error.issues[0]?.path[0];
  const messages: Record<string, string> = {
    email: 'Email no válido',
    password: 'La contraseña debe tener entre 8 y 128 caracteres',
    displayName: `El nombre debe tener entre 1 y ${MAX_DISPLAY_NAME_LENGTH} caracteres`,
  };
  res.status(400).json({
    error: (typeof field === 'string' && messages[field]) || 'Datos no válidos',
  });
}

/** POST /api/auth/guest — crea una identidad de invitado. */
export async function createGuest(_req: Request, res: Response): Promise<void> {
  const user = await UserModel.create({ kind: 'guest' });
  await sendSession(res, toPublicUser(user), 201);
}

/** POST /api/auth/refresh — rota el refresh token y emite un access token nuevo. */
export async function refresh(req: Request, res: Response): Promise<void> {
  const parsed = refreshSchema.safeParse(req.body ?? {});
  if (!parsed.success) {
    res.status(400).json({ error: 'refreshToken es obligatorio' });
    return;
  }

  const userId = await consumeRefreshToken(parsed.data.refreshToken);
  const user = userId
    ? await UserModel.findByIdAndUpdate(userId, { lastSeenAt: new Date() }, { new: true })
    : null;
  if (!user) {
    res.status(401).json({ error: 'Sesión inválida o expirada' });
    return;
  }

  await sendSession(res, toPublicUser(user));
}

/**
 * POST /api/auth/register — crea una cuenta. Si llega con token de invitado,
 * convierte ESE usuario (mismo _id): conserva sus salas, mensajes y avatar.
 */
export async function register(req: Request, res: Response): Promise<void> {
  const parsed = registerSchema.safeParse(req.body ?? {});
  if (!parsed.success) {
    badRequest(res, parsed.error);
    return;
  }
  const { email, password, displayName } = parsed.data;

  if (await UserModel.exists({ email })) {
    res.status(409).json({ error: 'Ese email ya tiene una cuenta. Inicia sesión.' });
    return;
  }

  const passwordHash = await hashPassword(password);
  const fields = { kind: 'account' as const, email, passwordHash, displayName, lastSeenAt: new Date() };

  try {
    let user = null;
    if (req.auth?.kind === 'guest') {
      user = await UserModel.findOneAndUpdate(
        { _id: req.auth.userId, kind: 'guest' },
        fields,
        { new: true },
      );
    }
    user ??= await UserModel.create(fields);
    // Las salas que creó como invitado pasan a ser persistentes (máx. 10).
    const savedRooms = await persistOwnedRooms(user._id.toString());
    await sendSession(res, toPublicUser(user), 201, { savedRooms });
  } catch (error) {
    // Carrera entre dos registros con el mismo email: el índice único decide.
    if ((error as { code?: number }).code === 11000) {
      res.status(409).json({ error: 'Ese email ya tiene una cuenta. Inicia sesión.' });
      return;
    }
    throw error;
  }
}

/**
 * POST /api/auth/login — si llega con token de invitado que tiene salas, la
 * respuesta incluye `guestRooms` y un `mergeToken` para ofrecer pasarlas a la
 * cuenta (el cliente pregunta al usuario; spec 001).
 */
export async function login(req: Request, res: Response): Promise<void> {
  const parsed = loginSchema.safeParse(req.body ?? {});
  if (!parsed.success) {
    res.status(401).json({ error: INVALID_CREDENTIALS });
    return;
  }
  const { email, password } = parsed.data;

  const user = await UserModel.findOne({ email, kind: 'account' });
  // Cuenta solo de Google: se compara con el hash falso para no revelar nada.
  const ok = await verifyPassword(password, user?.passwordHash ?? (await getDummyHash()));
  if (!user || !ok) {
    res.status(401).json({ error: INVALID_CREDENTIALS });
    return;
  }

  user.lastSeenAt = new Date();
  await user.save();
  const publicUser = toPublicUser(user);
  await sendSession(res, publicUser, 200, await mergeOffer(req, publicUser.id));
}

/** Si el invitado que inicia sesión tiene salas, ofrece pasarlas a la cuenta. */
async function mergeOffer(req: Request, accountId: string): Promise<Record<string, unknown>> {
  if (req.auth?.kind !== 'guest' || req.auth.userId === accountId) return {};
  const guestRooms = await RoomModel.countDocuments({ hostId: req.auth.userId });
  if (guestRooms === 0) return {};
  return { guestRooms, mergeToken: signMergeToken(accountId, req.auth.userId) };
}

/**
 * POST /api/auth/google — inicia sesión o crea cuenta con un ID token de
 * Google (spec 008). Orden de búsqueda: `googleSub`, luego email verificado
 * (vincula la cuenta existente). Si no existe, convierte al invitado actual
 * (como `register`) o crea una cuenta nueva.
 */
export async function googleLogin(req: Request, res: Response): Promise<void> {
  const parsed = googleSchema.safeParse(req.body ?? {});
  const identity = parsed.success ? await verifyGoogleIdToken(parsed.data.idToken) : null;
  if (!identity) {
    res.status(401).json({ error: 'No se pudo verificar tu cuenta de Google' });
    return;
  }
  const { sub, email, name } = identity;
  const now = new Date();

  try {
    const existing =
      (await UserModel.findOneAndUpdate({ googleSub: sub }, { lastSeenAt: now }, { new: true })) ??
      (await UserModel.findOneAndUpdate(
        { email, kind: 'account' },
        { googleSub: sub, lastSeenAt: now },
        { new: true },
      ));
    if (existing) {
      const publicUser = toPublicUser(existing);
      await sendSession(res, publicUser, 200, await mergeOffer(req, publicUser.id));
      return;
    }

    const displayName =
      (name ?? email.split('@')[0] ?? '').trim().slice(0, MAX_DISPLAY_NAME_LENGTH) || 'Estudiante';
    const fields = { kind: 'account' as const, email, googleSub: sub, displayName, lastSeenAt: now };
    let user = null;
    if (req.auth?.kind === 'guest') {
      user = await UserModel.findOneAndUpdate({ _id: req.auth.userId, kind: 'guest' }, fields, {
        new: true,
      });
    }
    user ??= await UserModel.create(fields);
    const savedRooms = await persistOwnedRooms(user._id.toString());
    await sendSession(res, toPublicUser(user), 201, { savedRooms });
  } catch (error) {
    if ((error as { code?: number }).code === 11000) {
      res.status(409).json({ error: 'Inténtalo de nuevo.' });
      return;
    }
    throw error;
  }
}

/** POST /api/auth/merge-guest — pasa a la cuenta las salas del invitado anterior. */
export async function mergeGuest(req: Request, res: Response): Promise<void> {
  const parsed = mergeSchema.safeParse(req.body ?? {});
  const accountId = req.auth!.userId;
  const guestId = parsed.success ? verifyMergeToken(parsed.data.mergeToken, accountId) : null;
  if (req.auth!.kind !== 'account' || !guestId) {
    res.status(400).json({ error: 'No se pudieron transferir las salas' });
    return;
  }

  const result = await RoomModel.updateMany({ hostId: guestId }, { hostId: accountId });
  await RoomModel.updateMany(
    { hostId: accountId, 'members.userId': { $ne: accountId } },
    { $push: { members: { userId: accountId, joinedAt: new Date() } } },
  );
  // Por encima del límite de 10 siguen siendo temporales, pero ya son suyas.
  const saved = await persistOwnedRooms(accountId);
  res.json({ merged: result.modifiedCount, saved });
}

/** POST /api/auth/logout — revoca el refresh token. */
export async function logout(req: Request, res: Response): Promise<void> {
  const parsed = refreshSchema.safeParse(req.body ?? {});
  if (parsed.success) await revokeRefreshToken(parsed.data.refreshToken);
  res.status(204).end();
}

/** GET /api/me — usuario actual. */
export async function me(req: Request, res: Response): Promise<void> {
  const user = await UserModel.findById(req.auth!.userId);
  if (!user) {
    res.status(401).json({ error: 'No autenticado' });
    return;
  }
  res.json(toPublicUser(user));
}
