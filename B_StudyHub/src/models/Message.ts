import { model, Schema, type InferSchemaType } from 'mongoose';

const ReactionSubSchema = new Schema(
  {
    emoji: { type: String, required: true },
    userIds: { type: [String], default: [] },
  },
  { _id: false },
);

// Copia de la cita al responder (spec 003): se ve aunque el original no esté
// cargado en el historial del cliente.
const ReplyToSubSchema = new Schema(
  {
    messageId: { type: String, required: true },
    senderName: { type: String, required: true },
    text: { type: String, required: true },
  },
  { _id: false },
);

export const REPLY_SNIPPET_LENGTH = 120;

// Vista previa del primer enlace de YouTube/Spotify (spec 003). Se rellena
// después de guardar el mensaje.
const LinkPreviewSubSchema = new Schema(
  {
    provider: { type: String, enum: ['youtube', 'spotify'], required: true },
    url: { type: String, required: true },
    title: { type: String, required: true },
    author: { type: String },
    thumbnailUrl: { type: String },
  },
  { _id: false },
);

export const MessageSchema = new Schema(
  {
    roomId: { type: String, required: true },
    senderId: { type: String, required: true },
    senderName: { type: String, required: true },
    text: { type: String, required: true },
    timestamp: { type: Date, required: true, default: Date.now },
    reactions: { type: [ReactionSubSchema], default: [] },
    replyTo: { type: ReplyToSubSchema, required: false },
    linkPreview: { type: LinkPreviewSubSchema, required: false },
  },
  {
    timestamps: true,
    collection: 'Messages',
    versionKey: false,
  },
);

// El historial se pide por sala y ordenado por fecha: este índice compuesto
// evita ordenar en memoria (el índice simple de roomId no cubre el orden).
MessageSchema.index({ roomId: 1, timestamp: -1 });

export type Message = InferSchemaType<typeof MessageSchema> & {
  _id: unknown;
};

export const MessageModel = model('Message', MessageSchema);