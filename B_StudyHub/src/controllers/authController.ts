import type { Request, Response } from 'express';
import { UserModel } from '../models/User.js';
import {
  consumeRefreshToken,
  issueRefreshToken,
  signAccessToken,
  type UserKind,
} from '../auth/tokens.js';

async function sendSession(
  res: Response,
  userId: string,
  kind: UserKind,
  status = 200,
): Promise<void> {
  res.status(status).json({
    accessToken: signAccessToken({ userId, kind }),
    refreshToken: await issueRefreshToken(userId),
    user: { id: userId, kind },
  });
}

/** POST /api/auth/guest — crea una identidad de invitado. */
export async function createGuest(_req: Request, res: Response): Promise<void> {
  const user = await UserModel.create({ kind: 'guest' });
  await sendSession(res, user._id.toString(), 'guest', 201);
}

/** POST /api/auth/refresh — rota el refresh token y emite un access token nuevo. */
export async function refresh(req: Request, res: Response): Promise<void> {
  const { refreshToken } = (req.body ?? {}) as { refreshToken?: unknown };
  if (typeof refreshToken !== 'string' || refreshToken === '') {
    res.status(400).json({ error: 'refreshToken es obligatorio' });
    return;
  }

  const userId = await consumeRefreshToken(refreshToken);
  if (!userId) {
    res.status(401).json({ error: 'Sesión inválida o expirada' });
    return;
  }

  const user = await UserModel.findByIdAndUpdate(
    userId,
    { lastSeenAt: new Date() },
    { new: true },
  );
  if (!user) {
    res.status(401).json({ error: 'Sesión inválida o expirada' });
    return;
  }

  await sendSession(res, userId, user.kind as UserKind);
}
