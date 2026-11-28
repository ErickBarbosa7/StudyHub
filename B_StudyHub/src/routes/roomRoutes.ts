import { Router } from 'express';
import { createRoom, deleteRoom, getRoomByCode } from '../controllers/roomController.js';
import { requireAuth } from '../middleware/requireAuth.js';

export const roomRoutes = Router();

roomRoutes.post('/', requireAuth, createRoom);
roomRoutes.get('/:roomId', getRoomByCode);
roomRoutes.delete('/:roomId', requireAuth, deleteRoom);