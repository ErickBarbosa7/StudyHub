const String kApiBaseUrl = String.fromEnvironment('API_URL', defaultValue: 'http://localhost:4000');
/// Client ID de la app de Spotify (no es secreto; PKCE no usa client secret).
const String kSpotifyClientId = String.fromEnvironment(
  'SPOTIFY_CLIENT_ID',
  defaultValue: 'ca0f271ff5ed45e5a18fcff96aa22aab',
);
/// Client ID web de Google (spec 008). No es secreto; vacío = sin botón de Google.
const String kGoogleClientId = String.fromEnvironment('GOOGLE_CLIENT_ID');
const String kSocketUrl = String.fromEnvironment('SOCKET_URL', defaultValue: 'http://localhost:4000');

/// Páginas legales publicadas en Netlify (`web/privacy.html`, `web/terms.html`).
const String kPrivacyUrl = 'https://studyhub-live.netlify.app/privacy.html';
const String kTermsUrl = 'https://studyhub-live.netlify.app/terms.html';
