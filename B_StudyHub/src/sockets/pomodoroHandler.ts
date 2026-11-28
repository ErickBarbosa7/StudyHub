import type { Server, Socket } from 'socket.io';
import { RoomModel } from '../models/Room.js';

export type PomodoroStatus = 'RUNNING' | 'PAUSED';
export type PomodoroMode = 'FOCUS' | 'SHORT_BREAK' | 'LONG_BREAK';
export type PomodoroAction = 'START' | 'PAUSE' | 'RESET' | 'SKIP' | 'SET_MODE';

interface PomodoroSession {
  roomId: string;
  timeRemaining: number;
  totalSeconds: number;
  status: PomodoroStatus;
  mode: PomodoroMode;
  // Duración elegida para estudiar; se conserva para volver tras un descanso.
  focusSeconds: number;
  // Rondas de estudio completadas; cada FOCUS_ROUNDS_BEFORE_LONG toca descanso largo.
  completedFocus: number;
  // Fases terminadas de forma natural. Viaja en cada tick para que un cliente
  // que perdió el evento `pomodoro_finished` (app en segundo plano, reconexión)
  // igual pueda anunciar el fin de la fase.
  phaseSeq: number;
  lastFinishedMode: PomodoroMode | null;
  lastFinishedAt: number | null;
  timeout: NodeJS.Timeout | null;
}

interface PomodoroActionPayload {
  roomId: string;
  action: PomodoroAction;
  duration?: number;
  mode?: PomodoroMode;
}

interface JoinRoomPayload {
  roomId?: string;
}

export const DEFAULT_POMODORO_SECONDS = 25 * 60;
export const SHORT_BREAK_SECONDS = 5 * 60;
export const LONG_BREAK_SECONDS = 15 * 60;
export const FOCUS_ROUNDS_BEFORE_LONG = 4;

const MIN_DURATION_SECONDS = 1;
const MAX_DURATION_SECONDS = 180 * 60;

const TICK_INTERVAL_MS = 1000;

const VALID_MODES: readonly PomodoroMode[] = ['FOCUS', 'SHORT_BREAK', 'LONG_BREAK'];

const sessions = new Map<string, PomodoroSession>();

function sanitizeDuration(duration: unknown): number | null {
  if (typeof duration !== 'number' || !Number.isFinite(duration)) return null;
  if (duration < MIN_DURATION_SECONDS) return MIN_DURATION_SECONDS;
  if (duration > MAX_DURATION_SECONDS) return MAX_DURATION_SECONDS;
  return Math.round(duration);
}

function isValidMode(mode: unknown): mode is PomodoroMode {
  return typeof mode === 'string' && VALID_MODES.includes(mode as PomodoroMode);
}

function getSession(roomId: string): PomodoroSession {
  let session = sessions.get(roomId);
  if (!session) {
    session = {
      roomId,
      timeRemaining: DEFAULT_POMODORO_SECONDS,
      totalSeconds: DEFAULT_POMODORO_SECONDS,
      status: 'PAUSED',
      mode: 'FOCUS',
      focusSeconds: DEFAULT_POMODORO_SECONDS,
      completedFocus: 0,
      phaseSeq: 0,
      lastFinishedMode: null,
      lastFinishedAt: null,
      timeout: null,
    };
    sessions.set(roomId, session);
  }
  return session;
}

function clearSessionTimer(roomId: string): void {
  const session = sessions.get(roomId);
  if (session?.timeout) {
    clearInterval(session.timeout);
    session.timeout = null;
  }
}

// Descansos configurados por el dueño de cada sala (spec 004). Sin entrada:
// los valores por defecto.
const roomBreaks = new Map<string, { shortSeconds: number; longSeconds: number }>();

/**
 * Fija los descansos de una sala. Si el reloj está en pausa en ese descanso,
 * se ajusta ya para que el cambio se vea sin esperar a la siguiente fase.
 */
export function setRoomBreaks(
  io: Server,
  roomId: string,
  shortMinutes: number,
  longMinutes: number,
): void {
  roomBreaks.set(roomId, { shortSeconds: shortMinutes * 60, longSeconds: longMinutes * 60 });
  const session = sessions.get(roomId);
  if (session && session.status === 'PAUSED' && session.mode !== 'FOCUS') {
    const seconds = secondsForMode(session, session.mode);
    if (session.timeRemaining === session.totalSeconds) session.timeRemaining = seconds;
    else session.timeRemaining = Math.min(session.timeRemaining, seconds);
    session.totalSeconds = seconds;
    emitTick(io, roomId);
  }
}

function secondsForMode(session: PomodoroSession, mode: PomodoroMode): number {
  const breaks = roomBreaks.get(session.roomId);
  switch (mode) {
    case 'SHORT_BREAK':
      return breaks?.shortSeconds ?? SHORT_BREAK_SECONDS;
    case 'LONG_BREAK':
      return breaks?.longSeconds ?? LONG_BREAK_SECONDS;
    default:
      return session.focusSeconds;
  }
}

function applyMode(session: PomodoroSession, mode: PomodoroMode): void {
  session.mode = mode;
  session.totalSeconds = secondsForMode(session, mode);
  session.timeRemaining = session.totalSeconds;
}

// Estudio -> descanso (largo cada N rondas); descanso -> estudio.
function nextPhase(session: PomodoroSession): void {
  if (session.mode === 'FOCUS') {
    session.completedFocus += 1;
    const isLong = session.completedFocus % FOCUS_ROUNDS_BEFORE_LONG === 0;
    applyMode(session, isLong ? 'LONG_BREAK' : 'SHORT_BREAK');
  } else {
    applyMode(session, 'FOCUS');
  }
}

function tickPayload(roomId: string, session: PomodoroSession) {
  return {
    roomId,
    timeRemaining: session.timeRemaining,
    totalSeconds: session.totalSeconds,
    status: session.status,
    mode: session.mode,
    completedFocus: session.completedFocus,
    phaseSeq: session.phaseSeq,
    finishedMode: session.lastFinishedMode,
    finishedAgoMs:
      session.lastFinishedAt === null ? null : Date.now() - session.lastFinishedAt,
  };
}

function emitTick(io: Server, roomId: string): void {
  const session = sessions.get(roomId);
  if (!session) return;
  io.to(roomId).emit('timer_tick', tickPayload(roomId, session));
}

function startTimer(io: Server, roomId: string, duration?: number): void {
  const session = getSession(roomId);

  // Los descansos tienen duración fija: solo el modo estudio acepta duración.
  const sanitized = session.mode === 'FOCUS' ? sanitizeDuration(duration) : null;
  if (sanitized !== null) {
    session.focusSeconds = sanitized;
    if (sanitized !== session.totalSeconds) {
      session.timeRemaining = sanitized;
    }
    session.totalSeconds = sanitized;
  }

  if (session.timeRemaining <= 0) {
    session.timeRemaining = session.totalSeconds;
  }

  clearSessionTimer(roomId);
  session.status = 'RUNNING';
  session.timeout = setInterval(() => {
    const current = sessions.get(roomId);
    if (!current) return;

    current.timeRemaining = Math.max(0, current.timeRemaining - 1);

    if (current.timeRemaining <= 0) {
      clearSessionTimer(roomId);
      current.status = 'PAUSED';
      current.phaseSeq += 1;
      current.lastFinishedMode = current.mode;
      current.lastFinishedAt = Date.now();
      io.to(roomId).emit('pomodoro_finished', {
        roomId,
        totalSeconds: current.totalSeconds,
        mode: current.mode,
        phaseSeq: current.phaseSeq,
      });
      // Deja preparada la siguiente fase, en pausa hasta que alguien inicie.
      nextPhase(current);
    }

    emitTick(io, roomId);
  }, TICK_INTERVAL_MS);

  emitTick(io, roomId);
}

function pauseTimer(io: Server, roomId: string): void {
  const session = getSession(roomId);
  clearSessionTimer(roomId);
  session.status = 'PAUSED';
  emitTick(io, roomId);
}

function resetTimer(io: Server, roomId: string, duration?: number): void {
  const session = getSession(roomId);
  clearSessionTimer(roomId);

  const sanitized = session.mode === 'FOCUS' ? sanitizeDuration(duration) : null;
  if (sanitized !== null) {
    session.focusSeconds = sanitized;
    session.totalSeconds = sanitized;
  }

  session.timeRemaining = session.totalSeconds;
  session.status = 'PAUSED';
  emitTick(io, roomId);
}

function skipPhase(io: Server, roomId: string): void {
  const session = getSession(roomId);
  const wasRunning = session.status === 'RUNNING';
  clearSessionTimer(roomId);
  nextPhase(session);

  if (wasRunning) {
    startTimer(io, roomId);
  } else {
    session.status = 'PAUSED';
    emitTick(io, roomId);
  }
}

function setMode(io: Server, roomId: string, mode: PomodoroMode): void {
  const session = getSession(roomId);
  clearSessionTimer(roomId);
  session.status = 'PAUSED';
  applyMode(session, mode);
  emitTick(io, roomId);
}

export function registerPomodoroHandler(io: Server, socket: Socket): void {
  socket.on(
    'pomodoro_action',
    (payload: PomodoroActionPayload) => {
      const { roomId, action, duration, mode } = payload;

      if (!roomId || !action) {
        return;
      }

      switch (action) {
        case 'START':
          console.log(`[pomodoro] START en sala ${roomId}`);
          startTimer(io, roomId, duration);
          break;
        case 'PAUSE':
          console.log(`[pomodoro] PAUSE en sala ${roomId}`);
          pauseTimer(io, roomId);
          break;
        case 'RESET':
          console.log(`[pomodoro] RESET en sala ${roomId}`);
          resetTimer(io, roomId, duration);
          break;
        case 'SKIP':
          console.log(`[pomodoro] SKIP en sala ${roomId}`);
          skipPhase(io, roomId);
          break;
        case 'SET_MODE':
          if (!isValidMode(mode)) return;
          console.log(`[pomodoro] SET_MODE ${mode} en sala ${roomId}`);
          setMode(io, roomId, mode);
          break;
        default:
          return;
      }
    },
  );

  socket.on('join_room', (payload: JoinRoomPayload) => {
    const { roomId } = payload;
    if (!roomId) return;

    void (async () => {
      // Primera vez que se ve la sala en este proceso: cargar sus descansos.
      if (!roomBreaks.has(roomId)) {
        const room = await RoomModel.findOne(
          { roomId },
          { shortBreakMinutes: 1, longBreakMinutes: 1 },
        ).lean().catch(() => null);
        if (room) setRoomBreaks(io, roomId, room.shortBreakMinutes ?? 5, room.longBreakMinutes ?? 15);
      }
      const session = getSession(roomId);
      socket.emit('timer_tick', tickPayload(roomId, session));
    })();
  });
}

export function cleanupPomodoroSession(roomId: string): void {
  clearSessionTimer(roomId);
  sessions.delete(roomId);
  roomBreaks.delete(roomId);
}
