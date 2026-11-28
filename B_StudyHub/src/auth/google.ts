import { OAuth2Client } from 'google-auth-library';

let client: OAuth2Client | null = null;

/** Identidad de Google ya verificada (firma, `aud`, `iss` y `exp`). */
export interface GoogleIdentity {
  sub: string;
  email: string;
  name?: string | undefined;
}

/**
 * Verifica un ID token de Google Identity Services (spec 008). Devuelve `null`
 * si no es válido, si no es para nuestro Client ID o si el email no está
 * verificado.
 */
export async function verifyGoogleIdToken(idToken: string): Promise<GoogleIdentity | null> {
  const clientId = process.env.GOOGLE_CLIENT_ID;
  if (!clientId) throw new Error('GOOGLE_CLIENT_ID no está configurado');
  client ??= new OAuth2Client(clientId);
  try {
    const ticket = await client.verifyIdToken({ idToken, audience: clientId });
    const payload = ticket.getPayload();
    if (!payload?.sub || !payload.email || payload.email_verified !== true) return null;
    return { sub: payload.sub, email: payload.email.toLowerCase(), name: payload.name };
  } catch {
    return null;
  }
}
