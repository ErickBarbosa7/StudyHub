/**
 * Vista previa de enlaces de YouTube y Spotify (spec 003, Fase C).
 *
 * Seguridad: solo se resuelven URLs de una lista blanca de hosts y las
 * peticiones salientes van a endpoints fijos de esos proveedores, nunca a una
 * URL arbitraria del usuario (sin SSRF). Timeout y tamaño máximo por petición.
 */

export type LinkProvider = 'youtube' | 'spotify';

export interface LinkPreview {
  provider: LinkProvider;
  url: string;
  title: string;
  author?: string | undefined;
  thumbnailUrl?: string | undefined;
}

const REQUEST_TIMEOUT_MS = 3000;
const MAX_BODY_BYTES = 64 * 1024;
const CACHE_TTL_MS = 60 * 60 * 1000;
const CACHE_MAX_ENTRIES = 500;

const YOUTUBE_HOSTS = new Set([
  'youtube.com',
  'www.youtube.com',
  'm.youtube.com',
  'music.youtube.com',
  'youtu.be',
]);
const SPOTIFY_HOSTS = new Set(['open.spotify.com']);

const THUMBNAIL_HOST = /^(i\.ytimg\.com|i\.scdn\.co|image-cdn-[a-z0-9-]+\.spotifycdn\.com)$/;

const LINK_PATTERN = /https?:\/\/[^\s<>"']+/i;
const TRAILING_PUNCTUATION = /[.,;:!?)\]}]+$/;

/** Primer enlace soportado del texto (solo se previsualiza el primero). */
export function findPreviewableLink(
  text: string,
): { url: URL; provider: LinkProvider } | null {
  const match = LINK_PATTERN.exec(text);
  if (!match) return null;
  let url: URL;
  try {
    url = new URL(match[0].replace(TRAILING_PUNCTUATION, ''));
  } catch {
    return null;
  }
  if (url.protocol !== 'https:' && url.protocol !== 'http:') return null;
  const host = url.hostname.toLowerCase();
  if (YOUTUBE_HOSTS.has(host)) return { url, provider: 'youtube' };
  if (SPOTIFY_HOSTS.has(host) && /^\/(intl-[a-z-]+\/)?(track|album|playlist|episode|show|artist)\//.test(url.pathname)) {
    return { url, provider: 'spotify' };
  }
  return null;
}

/** Id de video de YouTube, para la portada de respaldo. */
function youtubeVideoId(url: URL): string | null {
  if (url.hostname === 'youtu.be') return url.pathname.slice(1).split('/')[0] || null;
  const v = url.searchParams.get('v');
  if (v) return v;
  const shorts = /^\/(shorts|embed|live)\/([\w-]+)/.exec(url.pathname);
  return shorts?.[2] ?? null;
}

async function fetchLimited(url: string): Promise<string | null> {
  const response = await fetch(url, {
    signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
    redirect: 'error',
    headers: { 'User-Agent': 'StudyHubLinkPreview/1.0', Accept: 'application/json,text/html' },
  });
  if (!response.ok || !response.body) return null;

  const reader = response.body.getReader();
  const chunks: Uint8Array[] = [];
  let size = 0;
  while (size < MAX_BODY_BYTES) {
    const { done, value } = await reader.read();
    if (done) break;
    chunks.push(value);
    size += value.byteLength;
  }
  await reader.cancel().catch(() => undefined);
  return Buffer.concat(chunks).subarray(0, MAX_BODY_BYTES).toString('utf8');
}

async function fetchJson(url: string): Promise<Record<string, unknown> | null> {
  const body = await fetchLimited(url);
  if (!body) return null;
  try {
    const parsed: unknown = JSON.parse(body);
    return parsed && typeof parsed === 'object' ? (parsed as Record<string, unknown>) : null;
  } catch {
    return null;
  }
}

function str(value: unknown, max = 200): string | undefined {
  return typeof value === 'string' && value.trim() !== '' ? value.trim().slice(0, max) : undefined;
}

function safeThumbnail(value: unknown): string | undefined {
  const raw = str(value, 500);
  if (!raw) return undefined;
  try {
    const url = new URL(raw);
    return url.protocol === 'https:' && THUMBNAIL_HOST.test(url.hostname) ? url.toString() : undefined;
  } catch {
    return undefined;
  }
}

function decodeEntities(text: string): string {
  return text
    .replace(/&amp;/g, '&')
    .replace(/&quot;/g, '"')
    .replace(/&#x27;|&#39;/g, "'")
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>');
}

/** Artista de Spotify: oEmbed no lo trae; se lee de las meta de la página. */
async function spotifyArtist(url: URL): Promise<string | undefined> {
  const html = await fetchLimited(`https://open.spotify.com${url.pathname}`).catch(() => null);
  if (!html) return undefined;
  const musician = /<meta name="music:musician_description" content="([^"]+)"/.exec(html)?.[1];
  if (musician) return str(decodeEntities(musician));
  // Álbumes: "Artista · Álbum · 2020 · 10 canciones".
  const description = /<meta property="og:description" content="([^"]+)"/.exec(html)?.[1];
  if (!description || !/\/album\//.test(url.pathname)) return undefined;
  return str(decodeEntities(description.split(' · ')[0] ?? ''));
}

async function resolve(url: URL, provider: LinkProvider): Promise<LinkPreview | null> {
  const href = url.toString();
  if (provider === 'youtube') {
    const json = await fetchJson(
      `https://www.youtube.com/oembed?format=json&url=${encodeURIComponent(href)}`,
    ).catch(() => null);
    const id = youtubeVideoId(url);
    const fallbackThumb = id ? `https://i.ytimg.com/vi/${encodeURIComponent(id)}/hqdefault.jpg` : undefined;
    const title = str(json?.title);
    if (!title) {
      // Sin oEmbed (video privado, red caída): portada armada a mano si hay id.
      return fallbackThumb ? { provider, url: href, title: 'YouTube', thumbnailUrl: fallbackThumb } : null;
    }
    return {
      provider,
      url: href,
      title,
      author: str(json?.author_name),
      thumbnailUrl: safeThumbnail(json?.thumbnail_url) ?? fallbackThumb,
    };
  }

  const [json, artist] = await Promise.all([
    fetchJson(`https://open.spotify.com/oembed?url=${encodeURIComponent(href)}`).catch(() => null),
    spotifyArtist(url),
  ]);
  const title = str(json?.title);
  if (!title) return null;
  return {
    provider,
    url: href,
    title,
    author: artist,
    thumbnailUrl: safeThumbnail(json?.thumbnail_url),
  };
}

const cache = new Map<string, { at: number; value: LinkPreview | null }>();

/** Vista previa del enlace (con caché). `null` si no hay o falla. */
export async function getLinkPreview(
  url: URL,
  provider: LinkProvider,
): Promise<LinkPreview | null> {
  const key = url.toString();
  const hit = cache.get(key);
  if (hit && Date.now() - hit.at < CACHE_TTL_MS) return hit.value;

  let value: LinkPreview | null = null;
  try {
    value = await resolve(url, provider);
  } catch {
    value = null;
  }

  if (cache.size >= CACHE_MAX_ENTRIES) {
    const oldest = cache.keys().next().value;
    if (oldest !== undefined) cache.delete(oldest);
  }
  cache.set(key, { at: Date.now(), value });
  return value;
}
