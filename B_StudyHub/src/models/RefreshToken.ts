import { model, Schema } from 'mongoose';

// Refresh tokens opacos. Solo se guarda el hash SHA-256, nunca el token en claro.
// Mongo borra el documento al llegar a `expiresAt` (índice TTL).
const RefreshTokenSchema = new Schema(
  {
    tokenHash: { type: String, required: true, unique: true },
    userId: { type: Schema.Types.ObjectId, ref: 'User', required: true },
    expiresAt: { type: Date, required: true },
  },
  {
    timestamps: true,
    collection: 'RefreshTokens',
  },
);

RefreshTokenSchema.index({ expiresAt: 1 }, { expireAfterSeconds: 0 });

export const RefreshTokenModel = model('RefreshToken', RefreshTokenSchema);
