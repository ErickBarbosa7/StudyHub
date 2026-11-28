# 002 — Integración con Spotify (música actual)

- **Estado:** Implementado
- **Fecha:** 2026-11-28
- **Autor:** Erick Barbosa
- **Relacionado:** `specs/001-cuentas-opcionales-y-salas-persistentes.md`

## 1. Contexto y problema

Idea: durante el Pomodoro, mostrar en StudyHub la canción que el usuario está escuchando en Spotify, permitir controles básicos (pausa / siguiente) y que al pulsar el widget se abra directamente la app de Spotify.

Este spec evalúa la viabilidad antes de decidir si se implementa.

## 2. Objetivos

- Ver canción actual (título, artista, carátula) en la sala.
- Botón que abra la app de Spotify (o la web si no está instalada).
- Opcional: play/pausa, siguiente, anterior.

## 3. No objetivos

- Reproducir música dentro de StudyHub.
- Música sincronizada para toda la sala ("escuchar juntos").
- Otros servicios (Apple Music, YouTube Music).

## 4. Análisis de viabilidad

### 4.1 Tres niveles posibles

| Nivel | Qué hace | Requisitos | Complejidad |
|-------|----------|------------|-------------|
| **0. Solo acceso directo** | Botón "Abrir Spotify" que abre la app | `url_launcher` con `spotify:` y fallback `https://open.spotify.com` | Muy baja |
| **1. Ver canción actual** | Muestra título/artista/carátula | OAuth con Spotify (PKCE), scope `user-read-currently-playing`, polling a `GET /v1/me/player/currently-playing` | Media |
| **2. Controlar reproducción** | Pausa, siguiente, anterior | Scope `user-modify-playback-state`; **requiere Spotify Premium** | Media |

### 4.2 Restricciones importantes

- **Modo desarrollo de Spotify:** una app nueva en el Developer Dashboard solo permite usuarios añadidos manualmente a una lista (cupo pequeño). Pasar a uso público exige solicitar "extended quota", que Spotify hoy limita a organizaciones establecidas. Para un proyecto académico es viable con los usuarios del equipo/profesor, no para público abierto.
- **Premium:** los endpoints de control fallan con 403 para cuentas gratuitas. Ver la canción actual sí funciona con cuentas gratis.
- **Flutter web (Netlify):** el navegador no puede leer lo que suena en otras apps; todo pasa por la Web API con OAuth. El redirect URI debe registrarse (dominio de Netlify + `localhost` para desarrollo).
- **Abrir la app desde web:** `spotify:track:<id>` funciona si la app de escritorio/móvil está instalada; si no, usar `https://open.spotify.com/track/<id>`, que en móvil suele redirigir a la app.
- **Tokens:** el refresh token de Spotify no debe vivir en el cliente si se puede evitar; con cuentas (spec 001) se guarda cifrado en el backend. Sin cuentas, solo flujo PKCE en el cliente con token de corta duración.

### 4.3 Diseño tentativo (si se aprueba)

- Widget `SpotifyNowPlaying` en `room_workspace.dart`, junto al Pomodoro. Estado: desconectado → botón "Conectar Spotify"; conectado → carátula + título + controles.
- Al tocar la carátula/título: `launchUrl(Uri.parse('spotify:track:$id'))`, fallback a URL `open.spotify.com`.
- Polling cada 10–15 s solo mientras la sala está visible (evitar rate limit 429).
- Backend (opcional, nivel 1+ con cuentas): `/api/spotify/login`, `/api/spotify/callback`, `/api/spotify/now-playing` como proxy, guardando refresh token cifrado en `User`.
- La información es **personal**: no se comparte con la sala salvo que en el futuro se añada opción explícita.

## 5. Alternativas consideradas

| Opción | Pros | Contras | Decisión |
|--------|------|---------|----------|
| Nivel 0 solamente | Trivial, sin OAuth ni cuotas | No muestra la canción | Candidata para v1 rápida |
| Niveles 0+1 vía PKCE en cliente | No depende de cuentas | Token en el navegador, re-login frecuente | Posible |
| Niveles 0+1+2 vía backend con cuentas | Seguro, persistente | Depende de spec 001; Premium para controles | Recomendada si se avanza |
| Spotify Web Playback SDK | Reproduce dentro del navegador | Premium obligatorio, fuera de alcance | Descartada |

## 6. Seguridad y privacidad

- Pedir solo los scopes mínimos.
- `client_secret` nunca en el frontend (PKCE no lo necesita; el backend sí si actúa de proxy).
- Permitir "Desconectar Spotify" que borre tokens.

## 7. Criterios de aceptación (nivel 0)

- [ ] Botón visible en la sala, junto al Pomodoro.
- [ ] Con Spotify instalado, el botón abre la app.
- [ ] Sin Spotify instalado, el botón abre `open.spotify.com`.
- [ ] El botón no interrumpe el Pomodoro ni saca al usuario de la sala (se abre externamente).

## 8. Plan de tareas

Alcance decidido: **solo nivel 0** (acceso directo). Niveles 1 y 2 quedan para un spec futuro.

- [x] Añadir dependencia `url_launcher` en `F_StudyHub/pubspec.yaml`.
- [x] Widget `SpotifyButton` (`lib/ui/widgets/spotify_button.dart`), icono `music` con tooltip "Abrir Spotify", en la esquina superior izquierda del dial del Pomodoro (simétrico al botón de sonido).
- [x] Al pulsar: intentar `spotify:` con `launchUrl`; si falla, abrir `https://open.spotify.com` en pestaña/app externa.
- [x] Probar en Chrome escritorio (Android pendiente con la app nativa: solo nivel 0).

## 9. Preguntas abiertas

- ¿Los usuarios de prueba caben en el cupo de modo desarrollo de Spotify?
- ¿Esperar a cuentas (spec 001) o hacer PKCE en cliente?
- ¿Mostrar la canción a los demás miembros de la sala en el futuro?

## 10. Registro de cambios

- 2026-11-28: creación como exploración.
- 2026-11-28: alcance reducido a nivel 0; pasa a Borrador.
- 2026-11-28: aprobado.
- 2026-11-28: el botón va dentro de `pomodoro_timer.dart` (esquina del dial) en lugar de `room_workspace.dart`, para aparecer en los tres layouts sin duplicar código; solo icono + tooltip por espacio.
- 2026-11-28: ampliación v2 (encabezado + canción actual con PKCE). Vuelve a Borrador.
- 2026-11-28: v2 aprobada con controles; implementada.
- 2026-11-28: probado por el usuario con Premium; cerrado.

## 11. Ampliación v2 — Encabezado y canción actual (nivel 1)

**Estado de la ampliación:** Aprobado e implementado, probado con cuenta real (2026-11-28). El nivel 0 ya está implementado; esta sección amplía el alcance.

### Decisiones tomadas

- El widget de Spotify sale del Pomodoro y pasa al **centro del encabezado de la sala** (`room_header.dart`). Avatares, tema y ayuda se quedan a la derecha.
- Conexión **en la app con OAuth PKCE** (sin backend). No depende de las cuentas del spec 001.
- El usuario (Erick) crea la app en el Spotify Developer Dashboard y aporta el Client ID.

### Diseño

Estados del widget central:

| Estado | Se ve | Al tocar |
|--------|-------|----------|
| Sin conectar | Icono Spotify + "Conectar Spotify" | Inicia OAuth |
| Conectado, nada sonando | Icono + "Nada sonando" | Abre Spotify (nivel 0) |
| Conectado, sonando | Carátula pequeña + título — artista (texto con elipsis) | Abre la canción en Spotify (`spotify:track:<id>`, respaldo `open.spotify.com/track/<id>`) |

- En pantallas estrechas (móvil) solo carátula o icono; título en tooltip.
- Menú pequeño (clic derecho / mantener presionado o flecha): "Desconectar Spotify".

Flujo OAuth (Authorization Code + PKCE, todo en el cliente):

1. Generar `code_verifier` aleatorio, guardar en `shared_preferences`; `code_challenge = base64url(sha256(verifier))`.
2. Redirigir a `https://accounts.spotify.com/authorize` con `client_id`, `response_type=code`, `redirect_uri`, `code_challenge_method=S256`, `scope=user-read-currently-playing`, `state` aleatorio.
3. Spotify vuelve a `redirect_uri?code=...&state=...`. Al arrancar, la app detecta `code`, valida `state`, intercambia en `POST https://accounts.spotify.com/api/token` (PKCE no necesita secret) y limpia la URL. La sesión de sala se restaura sola (ya existe `restoreSavedSession`).
4. Guardar `access_token` (1 h) y `refresh_token`; renovar con `grant_type=refresh_token`.
5. Polling `GET https://api.spotify.com/v1/me/player/currently-playing` cada 15 s solo mientras la sala está visible; `204` = nada sonando; `429` = respetar `Retry-After`.

Configuración:

- `SPOTIFY_CLIENT_ID` por `--dart-define` (no es secreto).
- Redirect URIs a registrar en el dashboard:
  - `http://127.0.0.1:5000/` (Spotify ya **no acepta `localhost`**; en local hay que abrir la app en `127.0.0.1:5000`).
  - `https://<dominio-netlify>/`
- Usuarios de prueba: añadirlos en *User Management* del dashboard (modo desarrollo).

Nuevos archivos:

- `lib/data/services/spotify_service.dart` (PKCE, tokens, now playing).
- `lib/logic/spotify_provider.dart` (estado + polling).
- `lib/ui/room/spotify_now_playing.dart` (widget del encabezado). `spotify_button.dart` se elimina del Pomodoro.
- Dependencia nueva: `crypto` (SHA-256 para PKCE).

### Criterios de aceptación (v2)

- [ ] El widget está centrado en el encabezado; avatares, tema y ayuda a la derecha.
- [ ] El Pomodoro ya no tiene el icono de música.
- [ ] "Conectar Spotify" lleva al permiso de Spotify y al volver se está en la misma sala.
- [ ] Con música sonando se ve carátula + título + artista, actualizado en ≤ 15 s.
- [ ] Tocar la canción abre esa canción en Spotify.
- [ ] Sin música: "Nada sonando"; tocar abre Spotify.
- [ ] Recargar (F5) mantiene la conexión; tras 1 h el token se renueva solo.
- [ ] "Desconectar" borra los tokens y vuelve a "Conectar Spotify".
- [ ] Un usuario no añadido en el dashboard ve un mensaje claro, no un error técnico.
- [ ] La canción es privada: los demás miembros de la sala no la ven.

### Plan de tareas (v2)

- [x] Crear app en Spotify Dashboard y registrar redirect URIs (Erick).
- [x] `spotify_service.dart`: PKCE, intercambio, refresh, now playing.
- [x] Manejo del `code` al arrancar en `main.dart` / `HomeScreen`.
- [x] `spotify_provider.dart` con polling y pausa cuando la pestaña no está visible.
- [x] Widget en el centro de `room_header.dart` (ancho y estrecho).
- [x] Quitar `SpotifyButton` del Pomodoro.
- [x] Tests de widget de los tres estados.
- [x] `netlify_build.sh`: añadir `--dart-define=SPOTIFY_CLIENT_ID`.

### Preguntas resueltas (v2)

- Controles incluidos (anterior, reproducir/pausar, siguiente). Scopes: `user-read-currently-playing user-read-playback-state user-modify-playback-state`. Sin Premium, los controles muestran "Los controles necesitan Spotify Premium.".

### Notas de implementación (v2)

- Celular < 360 px de ancho: el widget no cabe en el encabezado y aparece en la hoja de miembros; en celulares más anchos, carátula compacta en el encabezado.
- El widget se adapta al espacio libre del encabezado: texto ("Conectar Spotify" / "Nada sonando") desde 190 px; carátula + título + controles desde 300 px; si no, solo carátula con el título en tooltip.
- App Android/iOS: solo nivel 0 ("Abrir Spotify"); el OAuth con redirección está implementado solo para web.
- Clic derecho / mantener presionado sobre el widget: "Desconectar Spotify".
- Client ID por defecto en `lib/core/constants.dart`; Netlify puede sobrescribirlo con la variable `SPOTIFY_CLIENT_ID`.
