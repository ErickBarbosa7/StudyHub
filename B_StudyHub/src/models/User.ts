import { model, Schema, type InferSchemaType } from 'mongoose';

// Identidad emitida por el servidor (spec 001). Un invitado no tiene email ni
// contraseña; al registrarse, el mismo documento pasa a `account` (mismo _id).
export const UserSchema = new Schema(
  {
    kind: { type: String, enum: ['guest', 'account'], required: true },
    email: { type: String, lowercase: true, trim: true },
    passwordHash: { type: String },
    // `sub` de Google (spec 008). Las cuentas solo de Google no tienen contraseña.
    googleSub: { type: String },
    displayName: { type: String, trim: true },
    lastSeenAt: { type: Date, required: true, default: Date.now },
  },
  {
    timestamps: true,
    collection: 'Users',
  },
);

// Único solo entre documentos que tienen email (los invitados no lo tienen).
UserSchema.index(
  { email: 1 },
  { unique: true, partialFilterExpression: { email: { $type: 'string' } } },
);

UserSchema.index(
  { googleSub: 1 },
  { unique: true, partialFilterExpression: { googleSub: { $type: 'string' } } },
);

export type User = InferSchemaType<typeof UserSchema>;

export const UserModel = model('User', UserSchema);
