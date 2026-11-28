import { model, Schema, type InferSchemaType } from 'mongoose';

// Identidad emitida por el servidor (spec 001). En la Fase A solo existen
// invitados; la Fase B añade cuentas con email y contraseña.
export const UserSchema = new Schema(
  {
    kind: { type: String, enum: ['guest', 'account'], required: true },
    lastSeenAt: { type: Date, required: true, default: Date.now },
  },
  {
    timestamps: true,
    collection: 'Users',
  },
);

export type User = InferSchemaType<typeof UserSchema>;

export const UserModel = model('User', UserSchema);
