import { Router } from 'express';
import { createGuest, refresh } from '../controllers/authController.js';

export const authRoutes = Router();

authRoutes.post('/guest', createGuest);
authRoutes.post('/refresh', refresh);
