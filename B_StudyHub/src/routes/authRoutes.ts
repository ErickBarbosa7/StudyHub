import { Router } from 'express';
import { rateLimit } from 'express-rate-limit';
import {
  createGuest,
  googleLogin,
  login,
  logout,
  me,
  mergeGuest,
  refresh,
  register,
} from '../controllers/authController.js';
import { optionalAuth, requireAuth } from '../middleware/requireAuth.js';
import { listMyRooms } from '../controllers/roomController.js';

const FIFTEEN_MINUTES = 15 * 60 * 1000;

// Fuerza bruta: 10 intentos fallidos de login por IP cada 15 min.
const loginLimiter = rateLimit({
  windowMs: FIFTEEN_MINUTES,
  limit: 10,
  skipSuccessfulRequests: true,
  standardHeaders: 'draft-8',
  legacyHeaders: false,
  message: { error: 'Demasiados intentos. Espera unos minutos.' },
});

// Registro e invitados: evita crear cuentas o usuarios en masa.
const createLimiter = rateLimit({
  windowMs: FIFTEEN_MINUTES,
  limit: 30,
  standardHeaders: 'draft-8',
  legacyHeaders: false,
  message: { error: 'Demasiadas solicitudes. Espera unos minutos.' },
});

export const authRoutes = Router();

authRoutes.post('/guest', createLimiter, createGuest);
authRoutes.post('/refresh', refresh);
authRoutes.post('/register', createLimiter, optionalAuth, register);
authRoutes.post('/login', loginLimiter, optionalAuth, login);
authRoutes.post('/google', loginLimiter, optionalAuth, googleLogin);
authRoutes.post('/logout', logout);
authRoutes.post('/merge-guest', requireAuth, mergeGuest);

export const meRoutes = Router();

meRoutes.get('/', requireAuth, me);
meRoutes.get('/rooms', requireAuth, listMyRooms);
