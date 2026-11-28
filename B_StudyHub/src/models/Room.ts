import crypto from 'node:crypto';
import { model, Schema, type InferSchemaType } from 'mongoose';

export const TaskSubSchema = new Schema(
  {
    taskId: { type: String, required: true },
    title: { type: String, required: true },
    stateRef: {
      type: Schema.Types.ObjectId,
      ref: 'CatalogTaskState',
      required: true,
    },
    createdAt: { type: Date, required: true, default: Date.now },
    creatorName: { type: String, required: false },
  },
  { _id: false },
);

const MemberSubSchema = new Schema(
  {
    userId: { type: String, required: true },
    joinedAt: { type: Date, required: true, default: Date.now },
  },
  { _id: false },
);

/** Días sin actividad tras los que se borra una sala de invitado. */
export const GUEST_ROOM_TTL_MS = 7 * 24 * 60 * 60 * 1000;

/** Máximo de salas propias por cuenta. */
export const MAX_ROOMS_PER_ACCOUNT = 10;

export function guestRoomExpiry(from = Date.now()): Date {
  return new Date(from + GUEST_ROOM_TTL_MS);
}

export type TaskSubDoc = InferSchemaType<typeof TaskSubSchema>;

export const RoomSchema = new Schema(
  {
    roomId: { type: String, required: true, unique: true },
    name: { type: String, required: true },
    // Dueño de la sala (userId del token). Se conserva el nombre `hostId` por
    // compatibilidad con la app y los datos existentes (spec 001, Fase C).
    hostId: { type: String, required: true },
    tasks: { type: [TaskSubSchema], default: [] },
    // Salas de cuenta: persistentes. Salas de invitado: caducan en `expireAt`.
    persistent: { type: Boolean, required: true, default: false },
    expireAt: { type: Date },
    members: { type: [MemberSubSchema], default: [] },
    // Descansos en minutos, configurables por el dueño (spec 004).
    shortBreakMinutes: { type: Number, default: 5, min: 1, max: 60 },
    longBreakMinutes: { type: Number, default: 15, min: 1, max: 90 },
  },
  {
    timestamps: true,
    collection: 'Rooms',
  },
);

export const ROOM_CODE_LENGTH = 6;

const ROOM_CODE_ALPHABET =
  'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

export function generateRoomCode(length = ROOM_CODE_LENGTH): string {
  const bytes = crypto.randomBytes(length);
  let code = '';
  for (let i = 0; i < length; i += 1) {
    code += ROOM_CODE_ALPHABET[bytes[i]! % ROOM_CODE_ALPHABET.length];
  }
  return code;
}

export type Room = InferSchemaType<typeof RoomSchema>;

RoomSchema.index({ hostId: 1 });
RoomSchema.index({ 'members.userId': 1 });
RoomSchema.index({ expireAt: 1 });

export const RoomModel = model('Room', RoomSchema);