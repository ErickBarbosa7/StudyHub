/**
 * Orígenes permitidos (spec 007, fase 1). `CORS_ORIGIN` acepta una lista
 * separada por comas. Sin la variable, o con `*`, se permite producción y
 * cualquier puerto de localhost / 127.0.0.1 (desarrollo).
 */
const DEFAULT_ORIGINS = ['https://studyhub-live.netlify.app'];
const LOCAL_ORIGIN = /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/;

function configuredOrigins(): string[] {
  const raw = (process.env.CORS_ORIGIN ?? '').trim();
  if (raw === '' || raw === '*') return DEFAULT_ORIGINS;
  return raw.split(',').map((o) => o.trim().replace(/\/$/, '')).filter(Boolean);
}

export function isAllowedOrigin(origin: string | undefined): boolean {
  // Sin Origin: peticiones de servidor a servidor, curl o health checks.
  if (!origin) return true;
  return configuredOrigins().includes(origin) || LOCAL_ORIGIN.test(origin);
}

/** Callback con la forma que esperan `cors` y Socket.io. */
export function corsOrigin(
  origin: string | undefined,
  callback: (err: Error | null, allow?: boolean) => void,
): void {
  callback(null, isAllowedOrigin(origin));
}
