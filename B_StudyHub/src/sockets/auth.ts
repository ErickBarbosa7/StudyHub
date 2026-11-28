import type { Server } from 'socket.io';
import { verifyAccessToken } from '../auth/tokens.js';

/**
 * Rechaza conexiones sin access token válido en `handshake.auth.token`.
 * La identidad verificada queda en `socket.data.userId`; los handlers deben
 * usarla en lugar de cualquier id enviado en el payload (spec 001).
 */
export function registerSocketAuth(io: Server): void {
  io.use((socket, next) => {
    const token = (socket.handshake.auth as { token?: unknown } | undefined)?.token;
    const identity = typeof token === 'string' ? verifyAccessToken(token) : null;
    if (!identity) {
      next(new Error('unauthorized'));
      return;
    }
    socket.data.userId = identity.userId;
    socket.data.kind = identity.kind;
    next();
  });
}
