const String kApiBaseUrl = String.fromEnvironment('API_URL', defaultValue: 'http://localhost:4000');
/// Client ID de la app de Spotify (no es secreto; PKCE no usa client secret).
const String kSpotifyClientId = String.fromEnvironment(
  'SPOTIFY_CLIENT_ID',
  defaultValue: 'ca0f271ff5ed45e5a18fcff96aa22aab',
);
const String kSocketUrl = String.fromEnvironment('SOCKET_URL', defaultValue: 'http://localhost:4000');
