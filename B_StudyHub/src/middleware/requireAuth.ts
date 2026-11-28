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

function identityFrom(req: Request): AuthIdentity | null {
  const header = req.headers.authorization ?? '';
  const [scheme, token] = header.split(' ');
  return scheme === 'Bearer' && token ? verifyAccessToken(token) : null;
}

/** Como [requireAuth] pero sin exigirlo: deja `req.auth` solo si hay token válido. */
export function optionalAuth(req: Request, _res: Response, next: NextFunction): void {
  const identity = identityFrom(req);
  if (identity) req.auth = identity;
  next();
}

/** Exige `Authorization: Bearer <accessToken>` válido y deja la identidad en `req.auth`. */
export function requireAuth(req: Request, res: Response, next: NextFunction): void {
  const identity = identityFrom(req);

  if (!identity) {
    res.status(401).json({ error: 'No autenticado' });
    return;
  }

  req.auth = identity;
  next();
}
