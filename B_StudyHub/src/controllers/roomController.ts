import type { Request, Response } from 'express';
import type { Server } from 'socket.io';
import {
  generateRoomCode,
  guestRoomExpiry,
  MAX_ROOMS_PER_ACCOUNT,
  RoomModel,
  type Room,
} from '../models/Room.js';
import { UserModel } from '../models/User.js';
import { deleteRoomData } from '../services/roomLifecycle.js';
import { closeRoom } from '../sockets/roomHandler.js';
import { setRoomBreaks } from '../sockets/pomodoroHandler.js';

const MAX_CODE_ATTEMPTS = 5;
const MAX_ROOM_NAME_LENGTH = 20;

async function findUniqueRoomCode(): Promise<string> {
  for (let attempt = 0; attempt < MAX_CODE_ATTEMPTS; attempt += 1) {
    const code = generateRoomCode();
    const exists = await RoomModel.exists({ roomId: code });
    if (!exists) {
      return code;
    }
  }
  throw new Error('No se pudo generar un código único de sala');
}

export async function createRoom(
  req: Request,
  res: Response,
): Promise<void> {
  const { name } = (req.body ?? {}) as { name?: unknown };
  // El dueño es quien presenta el token (requireAuth), no un id del body.
  const hostId = req.auth!.userId;

  if (
    typeof name !== 'string' ||
    name.trim() === '' ||
    name.trim().length > MAX_ROOM_NAME_LENGTH
  ) {
    res.status(400).json({
      error: `El nombre de la sala debe tener entre 1 y ${MAX_ROOM_NAME_LENGTH} caracteres`,
    });
    return;
  }

  // Cuenta: sala persistente, con límite. Invitado: sala temporal (7 días).
  const persistent = req.auth!.kind === 'account';
  if (persistent) {
    const owned = await RoomModel.countDocuments({ hostId, persistent: true });
    if (owned >= MAX_ROOMS_PER_ACCOUNT) {
      res.status(409).json({
        error: `Ya tienes ${MAX_ROOMS_PER_ACCOUNT} salas. Borra una en "Mis salas" para crear otra.`,
      });
      return;
    }
  }

  const room: Room = await RoomModel.create({
    roomId: await findUniqueRoomCode(),
    name: name.trim(),
    hostId,
    persistent,
    ...(persistent ? {} : { expireAt: guestRoomExpiry() }),
    members: [{ userId: hostId, joinedAt: new Date() }],
  });

  res.status(201).json(toRoomJson(room));
}

export async function getRoomByCode(
  req: Request,
  res: Response,
): Promise<void> {
  const { roomId } = req.params;

  if (typeof roomId !== 'string' || !/^[A-Za-z0-9]{1,12}$/.test(roomId.trim())) {
    res.status(400).json({ error: 'Código de sala no válido' });
    return;
  }

  const room = await RoomModel.findOne({ roomId: roomId.trim() });

  if (!room) {
    res.status(404).json({ error: 'No se encontró la sala' });
    return;
  }

  res.status(200).json(toRoomJson(room));
}

function toRoomJson(room: Room) {
  return {
    roomId: room.roomId,
    name: room.name,
    hostId: room.hostId,
    persistent: room.persistent,
    shortBreakMinutes: room.shortBreakMinutes ?? 5,
    longBreakMinutes: room.longBreakMinutes ?? 15,
    ...(room.expireAt ? { expireAt: room.expireAt.toISOString() } : {}),
  };
}

/**
 * PATCH /api/rooms/:roomId — solo el dueño. Por ahora cambia el nombre
 * (spec 004/005); avisa a la sala con `room_updated`.
 */
export async function updateRoom(req: Request, res: Response): Promise<void> {
  const { roomId } = req.params;
  const { name, shortBreakMinutes, longBreakMinutes } = (req.body ?? {}) as {
    name?: unknown;
    shortBreakMinutes?: unknown;
    longBreakMinutes?: unknown;
  };
  if (
    name !== undefined &&
    (typeof name !== 'string' || name.trim() === '' || name.trim().length > MAX_ROOM_NAME_LENGTH)
  ) {
    res.status(400).json({
      error: `El nombre de la sala debe tener entre 1 y ${MAX_ROOM_NAME_LENGTH} caracteres`,
    });
    return;
  }
  const validMinutes = (v: unknown, max: number) =>
    v === undefined || (Number.isInteger(v) && (v as number) >= 1 && (v as number) <= max);
  if (!validMinutes(shortBreakMinutes, 60) || !validMinutes(longBreakMinutes, 90)) {
    res.status(400).json({ error: 'Descanso corto: 1–60 min. Descanso largo: 1–90 min.' });
    return;
  }
  const room = typeof roomId === 'string' ? await RoomModel.findOne({ roomId }) : null;
  if (!room) {
    res.status(404).json({ error: 'No se encontró la sala' });
    return;
  }
  if (room.hostId !== req.auth!.userId) {
    res.status(403).json({ error: 'Solo el dueño puede cambiar la sala' });
    return;
  }

  if (typeof name === 'string') room.name = name.trim();
  if (typeof shortBreakMinutes === 'number') room.shortBreakMinutes = shortBreakMinutes;
  if (typeof longBreakMinutes === 'number') room.longBreakMinutes = longBreakMinutes;
  await room.save();

  const io = req.app.get('io') as Server;
  setRoomBreaks(io, room.roomId, room.shortBreakMinutes ?? 5, room.longBreakMinutes ?? 15);
  const json = toRoomJson(room);
  io.to(room.roomId).emit('room_updated', json);
  res.json(json);
}

/** DELETE /api/rooms/:roomId — solo el dueño. Saca a quien esté dentro. */
export async function deleteRoom(req: Request, res: Response): Promise<void> {
  const { roomId } = req.params;
  const room = typeof roomId === 'string' ? await RoomModel.findOne({ roomId }) : null;
  if (!room) {
    res.status(404).json({ error: 'No se encontró la sala' });
    return;
  }
  if (room.hostId !== req.auth!.userId) {
    res.status(403).json({ error: 'Solo el dueño puede borrar la sala' });
    return;
  }

  closeRoom(req.app.get('io') as Server, room.roomId);
  await deleteRoomData(room.roomId);
  res.status(204).end();
}

/** GET /api/me/rooms — salas propias y en las que participa la cuenta. */
export async function listMyRooms(req: Request, res: Response): Promise<void> {
  const userId = req.auth!.userId;
  const rooms = await RoomModel.find({
    $or: [{ hostId: userId }, { 'members.userId': userId }],
  })
    .sort({ updatedAt: -1 })
    .limit(50)
    .lean();

  // Nombre del dueño para las salas ajenas.
  const ownerIds = [...new Set(rooms.map((r) => r.hostId).filter((id) => id !== userId))];
  const owners = await UserModel.find(
    { _id: { $in: ownerIds.filter((id) => /^[a-f0-9]{24}$/.test(id)) } },
    { displayName: 1 },
  ).lean();
  const ownerName = new Map(owners.map((o) => [o._id.toString(), o.displayName ?? undefined]));

  res.json({
    maxOwned: MAX_ROOMS_PER_ACCOUNT,
    rooms: rooms.map((room) => ({
      ...toRoomJson(room as Room),
      isOwner: room.hostId === userId,
      ownerName: room.hostId === userId ? undefined : ownerName.get(room.hostId),
      memberCount: room.members?.length ?? 0,
      updatedAt: (room as { updatedAt?: Date }).updatedAt?.toISOString(),
    })),
  });
}