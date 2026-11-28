import type { NextFunction, Request, Response } from 'express';
import { verifyAccessToken, type AuthIdentity } from '../auth/tokens.js';

declare global {
  // eslint-disable-next-line @typescript-eslint/no-namespace
  namespace Express {
    interface Request {
      auth?: AuthIdentity;
    }
  }
}

/** Exige `Authorization: Bearer <accessToken>` válido y deja la identidad en `req.auth`. */
export function requireAuth(req: Request, res: Response, next: NextFunction): void {
  const header = req.headers.authorization ?? '';
  const [scheme, token] = header.split(' ');
  const identity =
    scheme === 'Bearer' && token ? verifyAccessToken(token) : null;

  if (!identity) {
    res.status(401).json({ error: 'No autenticado' });
    return;
  }

  req.auth = identity;
  next();
}
