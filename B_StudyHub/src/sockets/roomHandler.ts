import type { Server, Socket } from 'socket.io';
import { finishJoin } from './guard.js';
import { RoomModel } from '../models/Room.js';
import { isValidAvatarSeed, pickAvatarSeed } from '../config/avatarSeeds.js';
import { cleanupPomodoroSession } from './pomodoroHandler.js';
import { addMember } from '../services/roomLifecycle.js';

export interface RoomUser {
  id: string;
  name: string;
  avatarSeed: string;
  socketId: string;
  /** true mientras el socket está caído pero dentro del periodo de gracia. */
  disconnected?: boolean;
}

interface JoinRoomPayload {
  roomId: string;
  user: {
    id: string;
    name: string;
    avatarSeed?: string;
  };
}

interface SetAvatarPayload {
  roomId: string;
  /** Ignorado: se usa la identidad del token. */
  userId?: string;
  avatarSeed: string;
}

interface LeaveRoomPayload {
  roomId: string;
  /** Ignorado: se usa la identidad del token. */
  userId?: string;
}

interface KickUserPayload {
  roomId: string;
  /** Ignorado: el host es quien presenta el token. */
  hostId?: string;
  /** Usuario a expulsar. */
  userId: string;
}

const usersByRoom = new Map<string, Map<string, RoomUser>>();
const MAX_USER_NAME_LENGTH = 15;

// Tiempo que se conserva a un usuario (y su sala) tras perder el socket, para
// que pueda volver tras inactividad o recargar la página (F5).
const DISCONNECT_GRACE_MS = 60 * 60 * 1000;
const pendingRemovals = new Map<string, NodeJS.Timeout>();

function removalKey(roomId: string, userId: string): string {
  return `${roomId}:${userId}`;
}

function cancelPendingRemoval(roomId: string, userId: string): void {
  const key = removalKey(roomId, userId);
  const timer = pendingRemovals.get(key);
  if (timer) {
    clearTimeout(timer);
    pendingRemovals.delete(key);
  }
}

function getRoomUsers(roomId: string): RoomUser[] {
  return Array.from(usersByRoom.get(roomId)?.values() ?? []).filter(
    (u) => !u.disconnected,
  );
}

// Seeds ocupadas por OTRA persona: la de uno mismo nunca bloquea elegir la suya.
function takenSeeds(roomId: string, exceptUserId: string): Set<string> {
  return new Set(
    getRoomUsers(roomId)
      .filter((u) => u.id !== exceptUserId)
      .map((u) => u.avatarSeed),
  );
}

function sendUsersUpdate(io: Server, roomId: string): void {
  const users = getRoomUsers(roomId).map(({ id, name, avatarSeed }) => ({
    id,
    name,
    avatarSeed,
  }));
  io.to(roomId).emit('room_users_update', users);
}

/** true si alguien sigue en la sala (o dentro del periodo de gracia). */
export function isRoomActive(roomId: string): boolean {
  return (usersByRoom.get(roomId)?.size ?? 0) > 0;
}

/** Saca a todos de una sala borrada por su dueño. */
export function closeRoom(io: Server, roomId: string): void {
  io.to(roomId).emit('room_deleted', { roomId });
  io.in(roomId).socketsLeave(roomId);
  for (const userId of usersByRoom.get(roomId)?.keys() ?? []) {
    cancelPendingRemoval(roomId, userId);
  }
  usersByRoom.delete(roomId);
  cleanupPomodoroSession(roomId);
}

export function getRoomUserName(
  roomId: string,
  userId: string,
): string | undefined {
  return usersByRoom.get(roomId)?.get(userId)?.name;
}

function markUserDisconnected(io: Server, socket: Socket): void {
  for (const [roomId, users] of usersByRoom) {
    let changed = false;
    for (const [userId, user] of users) {
      if (user.socketId !== socket.id || user.disconnected) continue;
      user.disconnected = true;
      changed = true;

      cancelPendingRemoval(roomId, userId);
      const timer = setTimeout(() => {
        pendingRemovals.delete(removalKey(roomId, userId));
        const current = usersByRoom.get(roomId)?.get(userId);
        // Si volvió (nuevo socket) ya no está marcado como desconectado.
        if (!current?.disconnected) return;
        usersByRoom.get(roomId)?.delete(userId);
        void handleRoomAfterLeave(io, roomId).catch((error) => {
          console.error('[rooms] Error tras remoción por desconexión:', error);
        });
      }, DISCONNECT_GRACE_MS);
      timer.unref();
      pendingRemovals.set(removalKey(roomId, userId), timer);
    }
    if (changed) {
      sendUsersUpdate(io, roomId);
    }
  }
}

async function handleRoomAfterLeave(io: Server, roomId: string): Promise<void> {
  const users = usersByRoom.get(roomId);
  if (!users || users.size === 0) {
    // La sala ya no se borra al quedar vacía (spec 001, Fase C): las de cuenta
    // son persistentes y las de invitado caducan tras 7 días sin actividad.
    usersByRoom.delete(roomId);
    cleanupPomodoroSession(roomId);
    console.log(`[rooms] Sala ${roomId} vacía; se conserva`);
    return;
  }

  // Determinar si el host que acaba de salir era el dueño actual.
  const room = await RoomModel.findOne({ roomId }).lean();
  if (!room) return;

  // En salas persistentes el dueño es la cuenta que la creó: no se transfiere.
  if (room.persistent) {
    sendUsersUpdate(io, roomId);
    return;
  }

  const hostStillPresent = Array.from(users.values()).some(
    (u) => u.id === room.hostId,
  );
  if (hostStillPresent) {
    sendUsersUpdate(io, roomId);
    return;
  }

  // El dueño se fue y quedan usuarios: transferir el cargo al primero en orden
  // de ingreso (el que "se queda").
  const newHost = Array.from(users.values())[0];
  if (!newHost) {
    sendUsersUpdate(io, roomId);
    return;
  }

  await RoomModel.updateOne({ roomId }, { hostId: newHost.id });
  io.to(roomId).emit('host_transferred', {
    roomId,
    newHostId: newHost.id,
    newHostName: newHost.name,
  });
  sendUsersUpdate(io, roomId);
  console.log(
    `[rooms] Dueño transferido en ${roomId} a ${newHost.name} (${newHost.id})`,
  );
}

export function registerRoomHandler(io: Server, socket: Socket): void {
  socket.on('join_room', async (payload: JoinRoomPayload) => {
    const { roomId } = payload ?? {};
    // El id siempre sale del token verificado, nunca del payload (spec 001).
    const user = payload?.user
      ? { ...payload.user, id: socket.data.userId as string }
      : undefined;

    if (!roomId || !user?.id || !user?.name || user.name.trim().length > MAX_USER_NAME_LENGTH) {
      if (typeof roomId === 'string') finishJoin(socket, roomId, false);
      return;
    }

    // Validar que la sala siga existiendo: evita "revivir" salas fantasma
    // ya borradas cuando se restaura una sesión vieja.
    let roomExists = true;
    try {
      const room = await RoomModel.findOne({ roomId }).lean();
      roomExists = room !== null;
    } catch (error) {
      console.error('[rooms] Error al validar la sala:', error);
    }

    if (!roomExists) {
      console.log(
        `[rooms] Se intentó unirse a la sala inexistente ${roomId}`,
      );
      socket.emit('room_not_found', { roomId });
      finishJoin(socket, roomId, false);
      return;
    }

    await socket.join(roomId);
    finishJoin(socket, roomId, true);

    const roomUsers = usersByRoom.get(roomId) ?? new Map<string, RoomUser>();
    cancelPendingRemoval(roomId, user.id);
    // Prioridad: la que eligió a mano si sigue libre, la que ya tenía (F5,
    // reconexión) y si no una libre al azar entre las que nadie más usa.
    const taken = takenSeeds(roomId, user.id);
    const chosen = isValidAvatarSeed(user.avatarSeed) && !taken.has(user.avatarSeed)
      ? user.avatarSeed
      : undefined;
    const avatarSeed =
      chosen ??
      roomUsers.get(user.id)?.avatarSeed ??
      pickAvatarSeed(taken, user.id);
    roomUsers.set(user.id, {
      id: user.id,
      name: user.name,
      avatarSeed,
      socketId: socket.id,
    });
    usersByRoom.set(roomId, roomUsers);

    void addMember(roomId, user.id).catch((error) => {
      console.error('[rooms] Error guardando miembro:', error);
    });

    console.log(`[rooms] ${user.name} se unió a la sala ${roomId}`);
    sendUsersUpdate(io, roomId);
  });

  socket.on('set_avatar', (payload: SetAvatarPayload) => {
    const { roomId, avatarSeed } = payload ?? {};
    const userId = socket.data.userId as string;

    if (!roomId || !isValidAvatarSeed(avatarSeed)) {
      return;
    }

    const user = usersByRoom.get(roomId)?.get(userId);
    if (!user) {
      return;
    }

    // Alguien más pudo cogerla entre el render del selector y este evento: si
    // está ocupada se re-emite la lista para que el cliente se resincronice.
    if (takenSeeds(roomId, userId).has(avatarSeed)) {
      sendUsersUpdate(io, roomId);
      return;
    }

    if (user.avatarSeed !== avatarSeed) {
      user.avatarSeed = avatarSeed;
    }
    sendUsersUpdate(io, roomId);
  });

  // Cambiar el nombre visible dentro de la sala (spec 004/005). Mismas reglas
  // que al entrar: 1 a MAX_USER_NAME_LENGTH caracteres.
  socket.on('set_name', (payload: { roomId?: string; name?: unknown }) => {
    const roomId = payload?.roomId;
    const name = typeof payload?.name === 'string' ? payload.name.trim() : '';
    if (!roomId || name === '' || name.length > MAX_USER_NAME_LENGTH) return;

    const user = usersByRoom.get(roomId)?.get(socket.data.userId as string);
    if (!user || user.name === name) return;
    user.name = name;
    sendUsersUpdate(io, roomId);
  });

  socket.on('leave_room', (payload: LeaveRoomPayload) => {
    const { roomId } = payload ?? {};
    const userId = socket.data.userId as string;

    if (!roomId) {
      return;
    }

    void socket.leave(roomId);
    cancelPendingRemoval(roomId, userId);
    usersByRoom.get(roomId)?.delete(userId);

    void handleRoomAfterLeave(io, roomId).catch((error) => {
      console.error('[rooms] Error al procesar salida:', error);
    });
  });

  socket.on('disconnect', () => {
    markUserDisconnected(io, socket);
    console.log('[rooms] Cliente desconectado; se conserva su lugar en la sala');
  });

  socket.on('kick_user', async (payload: KickUserPayload) => {
    const { roomId, userId } = payload ?? {};
    const hostId = socket.data.userId as string;

    if (!roomId || !userId || hostId === userId) {
      return;
    }

    try {
      const room = await RoomModel.findOne({ roomId });
      if (!room || room.hostId !== hostId) {
        return;
      }

      const roomUsers = usersByRoom.get(roomId);
      const targetUser = roomUsers?.get(userId);

      if (!targetUser) {
        return;
      }

      cancelPendingRemoval(roomId, userId);
      roomUsers?.delete(userId);

      io.to(targetUser.socketId).emit('kicked', { roomId });
      io.to(roomId).emit('user_kicked', { userId, userName: targetUser.name });

      void handleRoomAfterLeave(io, roomId).catch((error) => {
        console.error('[rooms] Error tras expulsión:', error);
      });

      console.log(`[rooms] ${targetUser.name} fue expulsado de la sala ${roomId}`);
    } catch (error) {
      console.error('[rooms] Error al expulsar usuario:', error);
    }
  });
}