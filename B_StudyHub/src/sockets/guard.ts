import type { Server, Socket } from 'socket.io';

/**
 * Guardia de eventos de socket (spec 007, fase 2). Se aplica a todos los
 * eventos antes de los handlers:
 *
 * 1. **Membresía:** un evento con `roomId` solo pasa si este socket ya está
 *    en esa sala. Si el `join_room` sigue en curso (consulta a la base de
 *    datos), se espera a que termine; así no se pierden los eventos que el
 *    cliente envía justo después de entrar.
 * 2. **Frecuencia:** límite general por socket y uno más estricto para el chat.
 *    Lo que lo supere se descarta y se avisa una vez con `rate_limited`.
 */

/** Eventos permitidos sin estar en la sala. */
const OPEN_EVENTS = new Set(['join_room', 'leave_room']);

const JOIN_WAIT_MS = 5000;

interface Window {
  max: number;
  ms: number;
}
const GENERAL: Window = { max: 60, ms: 10_000 };
const PER_EVENT: Record<string, Window> = {
  send_message: { max: 10, ms: 10_000 },
  toggle_reaction: { max: 20, ms: 10_000 },
  add_task: { max: 20, ms: 10_000 },
};

interface GuardState {
  joining: Map<string, Promise<boolean>>;
  resolvers: Map<string, (ok: boolean) => void>;
  hits: Map<string, number[]>;
  warnedAt: number;
}

function state(socket: Socket): GuardState {
  socket.data.guard ??= {
    joining: new Map(),
    resolvers: new Map(),
    hits: new Map(),
    warnedAt: 0,
  } satisfies GuardState;
  return socket.data.guard as GuardState;
}

/** Lo llama `roomHandler` al terminar un `join_room` (con o sin éxito). */
export function finishJoin(socket: Socket, roomId: string, ok: boolean): void {
  const s = state(socket);
  s.resolvers.get(roomId)?.(ok);
  s.resolvers.delete(roomId);
  s.joining.delete(roomId);
}

function allow(s: GuardState, key: string, w: Window, now: number): boolean {
  const recent = (s.hits.get(key) ?? []).filter((t) => now - t < w.ms);
  if (recent.length >= w.max) {
    s.hits.set(key, recent);
    return false;
  }
  recent.push(now);
  s.hits.set(key, recent);
  return true;
}

export function registerSocketGuard(_io: Server, socket: Socket): void {
  socket.use(([event, payload], next) => {
    const s = state(socket);
    const now = Date.now();

    const perEvent = PER_EVENT[event];
    if (!allow(s, '*', GENERAL, now) || (perEvent && !allow(s, event, perEvent, now))) {
      if (now - s.warnedAt > 5000) {
        s.warnedAt = now;
        socket.emit('rate_limited', { event });
      }
      return; // descartado
    }

    const roomId = (payload as { roomId?: unknown } | undefined)?.roomId;

    if (event === 'join_room') {
      if (typeof roomId === 'string' && roomId !== '' && !s.joining.has(roomId)) {
        let resolve!: (ok: boolean) => void;
        const pending = new Promise<boolean>((r) => (resolve = r));
        s.joining.set(roomId, pending);
        s.resolvers.set(roomId, resolve);
        // Si el handler nunca responde, no dejar esperando para siempre.
        setTimeout(() => finishJoin(socket, roomId, socket.rooms.has(roomId)), JOIN_WAIT_MS).unref?.();
      }
      next();
      return;
    }

    if (OPEN_EVENTS.has(event) || typeof roomId !== 'string') {
      next();
      return;
    }
    if (socket.rooms.has(roomId)) {
      next();
      return;
    }
    const pending = s.joining.get(roomId);
    if (!pending) return; // no es miembro: descartado
    void pending.then((ok) => {
      if (ok && socket.rooms.has(roomId)) next();
    });
  });
}
