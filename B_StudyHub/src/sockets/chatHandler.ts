import { isValidObjectId } from 'mongoose';
import type { Server, Socket } from 'socket.io';
import { MessageModel, REPLY_SNIPPET_LENGTH } from '../models/Message.js';
import {
  findPreviewableLink,
  getLinkPreview,
  type LinkPreview,
} from '../services/linkPreview.js';
import { getRoomUserName } from './roomHandler.js';
import { RoomModel } from '../models/Room.js';

interface SendMessagePayload {
  roomId: string;
  /** Ignorado: el servidor usa la identidad del token. */
  senderId?: string;
  text: string;
  /** Mensaje al que se responde (opcional). Se valida que sea de la misma sala. */
  replyToId?: string;
}

interface JoinRoomPayload {
  roomId?: string;
}

interface ToggleReactionPayload {
  roomId: string;
  messageId: string;
  /** Ignorado: se usa la identidad del token. */
  userId?: string;
  emoji: string;
}

interface TypingPayload {
  roomId: string;
  /** Ignorado: se usa la identidad del token. */
  userId?: string;
  isTyping: boolean;
}

export interface ChatReaction {
  emoji: string;
  userIds: string[];
}

export interface ChatMessage {
  id: string;
  roomId: string;
  senderId: string;
  senderName: string;
  text: string;
  timestamp: string;
  reactions: ChatReaction[];
  replyTo?: { messageId: string; senderName: string; text: string };
  linkPreview?: LinkPreview;
}

export const ALLOWED_REACTIONS: readonly string[] = ['🚀', '🔥', '🍅'];

const HISTORY_LIMIT = 100;
const MAX_MESSAGE_LENGTH = 1000;

async function sendHistory(socket: Socket, roomId: string) {
  // Los HISTORY_LIMIT más recientes (antes se devolvían los más antiguos), y se
  // invierten para entregarlos en orden cronológico.
  const messages = await MessageModel.find({ roomId })
    .sort({ timestamp: -1 })
    .limit(HISTORY_LIMIT)
    .lean();
  socket.emit(
    'chat_history',
    messages.reverse().map((message) => mapToChatMessage(message)),
  );
}

function mapToChatMessage(
  message: {
    _id: unknown;
    roomId: string;
    senderId: string;
    senderName: string;
    text: string;
    timestamp: Date;
    reactions?: { emoji: string; userIds: string[] }[];
    replyTo?: { messageId: string; senderName: string; text: string } | null;
    linkPreview?: {
      provider: string;
      url: string;
      title: string;
      author?: string | null;
      thumbnailUrl?: string | null;
    } | null;
  },
): ChatMessage {
  return {
    id: String(message._id),
    roomId: message.roomId,
    senderId: message.senderId,
    senderName: message.senderName,
    text: message.text,
    timestamp: message.timestamp.toISOString(),
    reactions: mapReactions(message.reactions),
    ...(message.replyTo
      ? {
          replyTo: {
            messageId: message.replyTo.messageId,
            senderName: message.replyTo.senderName,
            text: message.replyTo.text,
          },
        }
      : {}),
    ...(message.linkPreview ? { linkPreview: toLinkPreview(message.linkPreview) } : {}),
  };
}

function mapReactions(
  reactions: { emoji: string; userIds: string[] }[] | undefined,
): ChatReaction[] {
  return (reactions ?? []).map((reaction) => ({
    emoji: reaction.emoji,
    userIds: [...reaction.userIds],
  }));
}

// Borra del mensaje los emojis que se quedaron sin nadie. Sin ellos, el cliente
// recibiría entradas con la lista de usuarios vacía.
async function purgeEmptyReactions(base: {
  _id: string;
  roomId: string;
}): Promise<void> {
  await MessageModel.updateOne(base, {
    $pull: { reactions: { userIds: { $size: 0 } } },
  });
}

// Alterna la reacción de un usuario con operaciones atómicas de Mongo (dos
// personas distintas pulsando a la vez no se pisan). Un usuario solo puede
// tener UN emoji por mensaje: al elegir otro, el anterior se sustituye.
// Devuelve null si el mensaje no existe en esa sala.
async function toggleReaction(
  roomId: string,
  messageId: string,
  userId: string,
  emoji: string,
): Promise<ChatReaction[] | null> {
  const base = { _id: messageId, roomId };

  // 1. Si ya tenía ESTE emoji, se quita y ya está.
  const removed = await MessageModel.updateOne(
    { ...base, reactions: { $elemMatch: { emoji, userIds: userId } } },
    { $pull: { 'reactions.$.userIds': userId } },
  );

  if (removed.modifiedCount > 0) {
    await purgeEmptyReactions(base);
  } else {
    // 2. Antes de añadir, se le saca de los OTROS emojis del mensaje: por eso
    //    elegir uno nuevo mueve el anterior en lugar de acumularlos. El '$'
    //    posicional de $pull solo toca el primer elemento, así que se repite
    //    hasta que no queden (nunca hay más entradas que emojis permitidos).
    for (let i = 0; i < ALLOWED_REACTIONS.length; i++) {
      const cleared = await MessageModel.updateOne(
        {
          ...base,
          reactions: {
            $elemMatch: { emoji: { $ne: emoji }, userIds: userId },
          },
        },
        { $pull: { 'reactions.$.userIds': userId } },
      );
      if (cleared.modifiedCount === 0) break;
    }
    await purgeEmptyReactions(base);

    // 3. Se añade al emoji destino, reutilizando su entrada si ya existe.
    const added = await MessageModel.updateOne(
      { ...base, 'reactions.emoji': emoji },
      { $addToSet: { 'reactions.$.userIds': userId } },
    );
    if (added.matchedCount === 0) {
      await MessageModel.updateOne(
        { ...base, 'reactions.emoji': { $ne: emoji } },
        { $push: { reactions: { emoji, userIds: [userId] } } },
      );
    }
  }

  const message = await MessageModel.findOne(base, { reactions: 1 }).lean();
  return message ? mapReactions(message.reactions) : null;
}

function toLinkPreview(raw: {
  provider: string;
  url: string;
  title: string;
  author?: string | null;
  thumbnailUrl?: string | null;
}): LinkPreview {
  return {
    provider: raw.provider === 'spotify' ? 'spotify' : 'youtube',
    url: raw.url,
    title: raw.title,
    ...(raw.author ? { author: raw.author } : {}),
    ...(raw.thumbnailUrl ? { thumbnailUrl: raw.thumbnailUrl } : {}),
  };
}

async function attachPreview(
  io: Server,
  roomId: string,
  messageId: string,
  url: URL,
  provider: LinkPreview['provider'],
): Promise<void> {
  try {
    const preview = await getLinkPreview(url, provider);
    if (!preview) return;
    const updated = await MessageModel.updateOne({ _id: messageId, roomId }, { linkPreview: preview });
    if (updated.matchedCount === 0) return;
    io.to(roomId).emit('message_preview', { roomId, messageId, linkPreview: preview });
  } catch (error) {
    console.error('[chat] Error generando vista previa:', error);
  }
}

export function registerChatHandler(io: Server, socket: Socket): void {
  socket.on('send_message', async (payload: SendMessagePayload) => {
    const { roomId, text, replyToId } = payload ?? {};
    const senderId = socket.data.userId as string;

    if (
      !roomId ||
      typeof text !== 'string' ||
      text.trim() === '' ||
      text.trim().length > MAX_MESSAGE_LENGTH
    ) {
      return;
    }

    // Solo quien está en la sala puede escribir en ella.
    const senderName = getRoomUserName(roomId, senderId);
    if (senderName === undefined) return;

    try {
      // Un replyToId inexistente o de otra sala se ignora: mensaje normal.
      let replyTo: { messageId: string; senderName: string; text: string } | undefined;
      if (typeof replyToId === 'string' && isValidObjectId(replyToId)) {
        const original = await MessageModel.findOne(
          { _id: replyToId, roomId },
          { senderName: 1, text: 1 },
        ).lean();
        if (original) {
          replyTo = {
            messageId: replyToId,
            senderName: original.senderName,
            text: original.text.slice(0, REPLY_SNIPPET_LENGTH),
          };
        }
      }

      const message = await MessageModel.create({
        roomId,
        senderId,
        senderName,
        text: text.trim(),
        timestamp: new Date(),
        ...(replyTo ? { replyTo } : {}),
      });
      io.to(roomId).emit('new_message', mapToChatMessage(message));

      // La vista previa no frena el envío: llega después con message_preview.
      const link = findPreviewableLink(message.text);
      if (link) {
        void attachPreview(io, roomId, String(message._id), link.url, link.provider);
      }
    } catch (error) {
      console.error('[chat] Error al guardar el mensaje:', error);
    }
  });

  socket.on('toggle_reaction', async (payload: ToggleReactionPayload) => {
    const { roomId, messageId, emoji } = payload ?? {};
    const userId = socket.data.userId as string;

    if (
      !roomId ||
      !messageId ||
      !isValidObjectId(messageId) ||
      !ALLOWED_REACTIONS.includes(emoji) ||
      getRoomUserName(roomId, userId) === undefined
    ) {
      return;
    }

    try {
      const reactions = await toggleReaction(roomId, messageId, userId, emoji);
      if (!reactions) return;
      io.to(roomId).emit('message_reactions', {
        roomId,
        messageId,
        reactions,
      });
    } catch (error) {
      console.error('[chat] Error al reaccionar al mensaje:', error);
    }
  });

  // Efímero: no se guarda. Va a todos menos a quien escribe.
  socket.on('typing', (payload: TypingPayload) => {
    const { roomId, isTyping } = payload ?? {};
    const userId = socket.data.userId as string;
    if (!roomId || typeof isTyping !== 'boolean') return;

    const userName = getRoomUserName(roomId, userId);
    if (userName === undefined) return;

    socket.to(roomId).emit('user_typing', {
      roomId,
      userId,
      userName,
      isTyping,
    });
  });

  socket.on('join_room', (payload: JoinRoomPayload) => {
    const { roomId } = payload;
    if (!roomId) return;
    void sendHistory(socket, roomId).catch((error) => {
      console.error('[chat] Error al cargar historial:', error);
    });
  });

  // Vaciar el chat para todos: solo el dueño de la sala (spec 003).
  socket.on('clear_chat', async (payload: JoinRoomPayload) => {
    const roomId = payload?.roomId;
    if (!roomId) return;
    try {
      const room = await RoomModel.findOne({ roomId }, { hostId: 1 }).lean();
      if (!room || room.hostId !== socket.data.userId) return;
      await MessageModel.deleteMany({ roomId });
      io.to(roomId).emit('chat_cleared', { roomId });
      console.log(`[chat] Chat de la sala ${roomId} vaciado por su dueño`);
    } catch (error) {
      console.error('[chat] Error al vaciar el chat:', error);
    }
  });

  socket.on('get_chat_history', (payload: JoinRoomPayload) => {
    const { roomId } = payload;
    if (!roomId) return;
    void sendHistory(socket, roomId).catch((error) => {
      console.error('[chat] Error al cargar historial:', error);
    });
  });
}