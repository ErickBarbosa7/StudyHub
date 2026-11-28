import 'package:web/web.dart' as web;

/// Deja la URL en `/` para que `?code=...` de Spotify no quede a la vista
/// ni se reutilice al recargar.
void clearQueryFromUrl() {
  web.window.history.replaceState(null, '', web.window.location.pathname);
}
