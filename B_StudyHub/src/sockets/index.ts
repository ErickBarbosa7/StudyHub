import type { Server, Socket } from 'socket.io';
import { registerRoomHandler } from './roomHandler.js';
import { registerTaskHandler } from './taskHandler.js';
import { registerChatHandler } from './chatHandler.js';
import { registerPomodoroHandler } from './pomodoroHandler.js';
import { registerSocketAuth } from './auth.js';
import { registerSocketGuard } from './guard.js';
import { touchRoom } from '../services/roomLifecycle.js';

export function registerSocketHandlers(io: Server): void {
  registerSocketAuth(io);

  io.on('connection', (socket: Socket) => {
    console.log('Nuevo cliente conectado:', socket.id);
    // Spec 007 F2: membresía por sala y límite de frecuencia, antes de los handlers.
    registerSocketGuard(io, socket);

    // Cualquier evento con roomId cuenta como actividad (caducidad de salas de invitado).
    socket.onAny((_event, payload) => {
      const roomId = (payload as { roomId?: unknown } | undefined)?.roomId;
      if (typeof roomId === 'string' && roomId !== '') {
        void touchRoom(roomId).catch((error) => {
          console.error('[rooms] Error registrando actividad:', error);
        });
      }
    });

    registerRoomHandler(io, socket);
    registerTaskHandler(io, socket);
    registerChatHandler(io, socket);
    registerPomodoroHandler(io, socket);

    socket.on('disconnect', () => {
      console.log('Cliente desconectado:', socket.id);
    });
  });
}