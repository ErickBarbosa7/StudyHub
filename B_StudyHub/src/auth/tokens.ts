import crypto from 'node:crypto';
import jwt from 'jsonwebtoken';
import { RefreshTokenModel } from '../models/RefreshToken.js';

export type UserKind = 'guest' | 'account';

export interface AuthIdentity {
  userId: string;
  kind: UserKind;
}

const ACCESS_TOKEN_TTL_SECONDS = 15 * 60;
const REFRESH_TOKEN_TTL_MS = 30 * 24 * 60 * 60 * 1000;

function getSecret(): string {
  const secret = process.env.JWT_SECRET;
  if (!secret || secret.length < 32) {
    throw new Error('JWT_SECRET no está definido o es demasiado corto (mínimo 32 caracteres)');
  }
  return secret;
}

/** Falla al arrancar si falta el secreto, en lugar de en la primera petición. */
export function assertAuthConfig(): void {
  getSecret();
}

export function signAccessToken(identity: AuthIdentity): string {
  return jwt.sign({ kind: identity.kind }, getSecret(), {
    subject: identity.userId,
    expiresIn: ACCESS_TOKEN_TTL_SECONDS,
    algorithm: 'HS256',
  });
}

/** Devuelve la identidad del token o `null` si es inválido o expiró. */
export function verifyAccessToken(token: string): AuthIdentity | null {
  try {
    const payload = jwt.verify(token, getSecret(), { algorithms: ['HS256'] });
    if (typeof payload === 'string' || typeof payload.sub !== 'string') {
      return null;
    }
    const kind = payload.kind === 'account' ? 'account' : 'guest';
    return { userId: payload.sub, kind };
  } catch {
    return null;
  }
}

function hashToken(token: string): string {
  return crypto.createHash('sha256').update(token).digest('hex');
}

export async function issueRefreshToken(userId: string): Promise<string> {
  const token = crypto.randomBytes(32).toString('base64url');
  await RefreshTokenModel.create({
    tokenHash: hashToken(token),
    userId,
    expiresAt: new Date(Date.now() + REFRESH_TOKEN_TTL_MS),
  });
  return token;
}

/**
 * Consume un refresh token (rotación): se borra al usarlo y devuelve el userId.
 * `null` si no existe o expiró.
 */
export async function consumeRefreshToken(token: string): Promise<string | null> {
  const doc = await RefreshTokenModel.findOneAndDelete({
    tokenHash: hashToken(token),
  });
  if (!doc || doc.expiresAt.getTime() < Date.now()) return null;
  return doc.userId.toString();
}
