import http from 'node:http';
import { config as loadEnv } from 'dotenv';
import express from 'express';
import cors from 'cors';
import helmet from 'helmet';
import { Server } from 'socket.io';
import { connectDB } from './config/database.js';
import { corsOrigin } from './config/cors.js';
import { errorHandler, notFound } from './middleware/errors.js';
import { registerSocketHandlers } from './sockets/index.js';
import { roomRoutes } from './routes/roomRoutes.js';
import { authRoutes, meRoutes } from './routes/authRoutes.js';
import { assertAuthConfig } from './auth/tokens.js';
import { migrateRooms, startRoomSweeper } from './services/roomLifecycle.js';
import { isRoomActive } from './sockets/roomHandler.js';
import { seedCatalogTaskStates } from './models/CatalogTaskState.js';

loadEnv();

const app = express();
const httpServer = http.createServer(app);

const io = new Server(httpServer, {
  cors: { origin: corsOrigin },
  // Spec 007 F2: ningún evento legítimo pasa de unos pocos KB (chat ≤ 1000 caracteres).
  maxHttpBufferSize: 16 * 1024,
  pingInterval: 10000,
  pingTimeout: 5000,
});

// Render pone un proxy delante: la IP real (para rate limit) viene en X-Forwarded-For.
app.set('trust proxy', 1);
app.disable('x-powered-by');
// API JSON: cabeceras seguras de helmet (nosniff, HSTS, CSP mínima, etc.).
app.use(helmet());
app.use(cors({ origin: corsOrigin }));
app.use(express.json({ limit: '10kb' }));
// Los controladores REST que avisan por socket (p. ej. borrar sala) lo leen de aquí.
app.set('io', io);

app.use('/api/auth', authRoutes);
app.use('/api/me', meRoutes);
app.use('/api/rooms', roomRoutes);

app.get('/health', (_req, res) => {
  res.json({ status: 'ok' });
});

app.use(notFound);
app.use(errorHandler);

async function start(): Promise<void> {
  try {
    assertAuthConfig();
    await connectDB();
    await seedCatalogTaskStates();
    await migrateRooms();
    startRoomSweeper(isRoomActive);
    registerSocketHandlers(io);
    const port = Number(process.env.PORT ?? 4000);
    httpServer.listen(port, () => {
      console.log(`[server] StudyHub escuchando en http://localhost:${port}`);
    });
  } catch (error) {
    console.error('[server] Error al iniciar:', error);
    process.exit(1);
  }
}

start();
