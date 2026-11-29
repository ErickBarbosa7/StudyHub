import { Router } from 'express';
import { rateLimit } from 'express-rate-limit';
import {
  createRoom,
  deleteRoom,
  getRoomByCode,
  updateRoom,
} from '../controllers/roomController.js';
import { requireAuth } from '../middleware/requireAuth.js';

// Spec 007: frena adivinar códigos de sala por fuerza bruta.
const lookupLimiter = rateLimit({
  windowMs: 60 * 1000,
  limit: 30,
  standardHeaders: 'draft-8',
  legacyHeaders: false,
  message: { error: 'Demasiadas búsquedas. Espera un minuto.' },
});

export const roomRoutes = Router();

roomRoutes.post('/', requireAuth, createRoom);
roomRoutes.get('/:roomId', lookupLimiter, getRoomByCode);
roomRoutes.patch('/:roomId', requireAuth, updateRoom);
roomRoutes.delete('/:roomId', requireAuth, deleteRoom);