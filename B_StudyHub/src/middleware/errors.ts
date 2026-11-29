import type { NextFunction, Request, Response } from 'express';

/** 404 en JSON para rutas desconocidas (en lugar del HTML de Express). */
export function notFound(_req: Request, res: Response): void {
  res.status(404).json({ error: 'No encontrado' });
}

/**
 * Último middleware (spec 007, fase 1): responde siempre JSON y nunca expone
 * la pila ni mensajes internos. El detalle queda solo en el log del servidor.
 */
export function errorHandler(err: unknown, _req: Request, res: Response, _next: NextFunction): void {
  const e = err as { type?: string; status?: number; statusCode?: number };
  if (e.type === 'entity.parse.failed') {
    res.status(400).json({ error: 'JSON no válido' });
    return;
  }
  if (e.type === 'entity.too.large') {
    res.status(413).json({ error: 'La petición es demasiado grande' });
    return;
  }
  const status = e.status ?? e.statusCode;
  if (typeof status === 'number' && status >= 400 && status < 500) {
    res.status(status).json({ error: 'Petición no válida' });
    return;
  }
  console.error('[server] Error no controlado:', err);
  if (!res.headersSent) res.status(500).json({ error: 'Error interno del servidor' });
}
