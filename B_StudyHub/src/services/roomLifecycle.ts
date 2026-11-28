import { MessageModel } from '../models/Message.js';
import {
  guestRoomExpiry,
  MAX_ROOMS_PER_ACCOUNT,
  RoomModel,
} from '../models/Room.js';

const TOUCH_THROTTLE_MS = 60 * 60 * 1000;
const SWEEP_INTERVAL_MS = 60 * 60 * 1000;
const lastTouch = new Map<string, number>();

/**
 * Registra actividad en una sala de invitado: aplaza su caducidad 7 días.
 * Como mucho una escritura por sala y hora.
 */
export async function touchRoom(roomId: string): Promise<void> {
  const now = Date.now();
  if (now - (lastTouch.get(roomId) ?? 0) < TOUCH_THROTTLE_MS) return;
  lastTouch.set(roomId, now);
  await RoomModel.updateOne(
    { roomId, persistent: false },
    { expireAt: guestRoomExpiry(now) },
  );
}

/** Añade al usuario a los miembros guardados de la sala (para "Mis salas"). */
export async function addMember(roomId: string, userId: string): Promise<void> {
  await RoomModel.updateOne(
    { roomId, 'members.userId': { $ne: userId } },
    { $push: { members: { userId, joinedAt: new Date() } } },
  );
}

/** Borra la sala y su chat. */
export async function deleteRoomData(roomId: string): Promise<void> {
  lastTouch.delete(roomId);
  await RoomModel.deleteOne({ roomId });
  await MessageModel.deleteMany({ roomId });
}

/**
 * Hace persistentes las salas de invitado de [userId] (al registrarse o al
 * fusionar), respetando el máximo por cuenta. Devuelve cuántas se guardaron.
 */
export async function persistOwnedRooms(userId: string): Promise<number> {
  const already = await RoomModel.countDocuments({ hostId: userId, persistent: true });
  const slots = Math.max(0, MAX_ROOMS_PER_ACCOUNT - already);
  if (slots === 0) return 0;

  const candidates = await RoomModel.find(
    { hostId: userId, persistent: false },
    { roomId: 1 },
  )
    .sort({ updatedAt: -1 })
    .limit(slots)
    .lean();
  if (candidates.length === 0) return 0;

  const result = await RoomModel.updateMany(
    { roomId: { $in: candidates.map((r) => r.roomId) } },
    { $set: { persistent: true }, $unset: { expireAt: 1 } },
  );
  return result.modifiedCount;
}

/** Borra las salas de invitado caducadas que no tengan a nadie conectado. */
export async function sweepExpiredRooms(
  isActive: (roomId: string) => boolean,
): Promise<void> {
  const expired = await RoomModel.find(
    { persistent: false, expireAt: { $lte: new Date() } },
    { roomId: 1 },
  ).lean();
  for (const { roomId } of expired) {
    if (isActive(roomId)) {
      await RoomModel.updateOne({ roomId }, { expireAt: guestRoomExpiry() });
      continue;
    }
    await deleteRoomData(roomId);
    console.log(`[rooms] Sala de invitado ${roomId} caducada y eliminada`);
  }
}

export function startRoomSweeper(isActive: (roomId: string) => boolean): void {
  const run = () =>
    void sweepExpiredRooms(isActive).catch((error) => {
      console.error('[rooms] Error limpiando salas caducadas:', error);
    });
  run();
  setInterval(run, SWEEP_INTERVAL_MS).unref();
}

/**
 * Migración idempotente: salas anteriores a la Fase C pasan a ser salas de
 * invitado con caducidad, y su dueño queda como miembro.
 */
export async function migrateRooms(): Promise<void> {
  const result = await RoomModel.updateMany(
    { persistent: { $exists: false } },
    [
      {
        $set: {
          persistent: false,
          expireAt: guestRoomExpiry(),
          members: [{ userId: '$hostId', joinedAt: '$createdAt' }],
        },
      },
    ],
    { updatePipeline: true },
  );
  if (result.modifiedCount > 0) {
    console.log(`[rooms] Migradas ${result.modifiedCount} salas a la Fase C`);
  }
}
