# 006 — Integración con Apple Music

- **Estado:** Descartado
- **Fecha:** 2026-11-28
- **Autor:** Erick Barbosa
- **Relacionado:** specs/002-integracion-spotify.md

## 1. Contexto y problema

La sala ya muestra lo que suena en Spotify (spec 002, OAuth PKCE sin backend). Se quiere lo mismo con Apple Music. Apple Music **no** funciona igual que Spotify:

- Necesita una cuenta de Apple Developer Program de pago (99 USD/año).
- Usa **MusicKit JS** (web). Para iniciarlo hace falta un *developer token*: un JWT ES256 firmado con una clave privada `.p8` de Apple. Esa clave **no puede estar en el cliente**, así que el backend tiene que emitir el token.
- El usuario autoriza en la ventana de Apple y obtiene un *Music User Token*.
- **No hay API de "lo que suena ahora" en otro dispositivo.** MusicKit solo controla y reporta la reproducción que ocurre **dentro de la propia página** (el reproductor de MusicKit). No puede leer lo que suena en la app Música del iPhone o de la Mac.

## 2. Objetivos

- Conectar una cuenta de Apple Music desde Configuración, igual que Spotify.
- Reproducir música de Apple Music dentro de StudyHub (web) y mostrar el mini reproductor.
- Solo un proveedor activo a la vez (Spotify o Apple Music).

## 3. No objetivos

- Leer lo que suena en la app Música nativa (Apple no lo permite).
- Soporte nativo para iOS/Android (solo web por ahora).
- Sincronizar la música entre los miembros de la sala.

## 4. Diseño propuesto

### 4.1 Backend
- `GET /api/music/apple/developer-token`: firma un JWT ES256 (`iss`=Team ID, `kid`=Key ID, `exp` ≤ 12 h) con la clave `.p8` de la variable de entorno `APPLE_MUSIC_PRIVATE_KEY`. Cachear el token hasta poco antes de que expire. Aplicar rate limit.
- Variables nuevas: `APPLE_TEAM_ID`, `APPLE_MUSIC_KEY_ID`, `APPLE_MUSIC_PRIVATE_KEY`.

### 4.2 Frontend
- Cargar `https://js-cdn.music.apple.com/musickit/v3/musickit.js` solo cuando se usa (import diferido, solo web).
- Crear una interfaz `MusicProvider` (conectar, desconectar, nowPlaying, play/pause/next) e implementarla con `SpotifyService` y con el nuevo `AppleMusicService`.
- Configuración › Música: elegir proveedor. Para Apple Music, buscar y elegir una playlist propia o de la biblioteca.
- El mini reproductor usa la interfaz común.

### 4.3 Modelo de datos
- El Music User Token se guarda solo en el cliente (`shared_preferences`), igual que los tokens de Spotify.

## 5. Alternativas consideradas

| Opción | Pros | Contras | Decisión |
|---|---|---|---|
| MusicKit JS + token del backend | Es la única vía oficial | Cuenta de pago y la música suena dentro de la página | Elegida |
| Firmar el token en el cliente | Sin backend | Expone la clave `.p8` | Descartada |
| Leer la app Música nativa | Igual que Spotify | No existe API para eso | Imposible |

## 6. Seguridad y privacidad
- La clave `.p8` vive solo en variables de entorno del backend y nunca se sube al repo.
- El developer token es público por diseño, pero caduca pronto y se limita por rate limit.
- Revisar `context/plan_seguridad.md`.

## 7. Criterios de aceptación
- [ ] `GET /api/music/apple/developer-token` devuelve un JWT válido para MusicKit y responde 429 al pasar el límite.
- [ ] Con Apple Music conectado, al reproducir una playlist el mini reproductor muestra título, artista y carátula.
- [ ] Al conectar Apple Music se desconecta Spotify, y al revés.
- [ ] El bundle inicial no carga `musickit.js` hasta que el usuario elige Apple Music.

## 8. Plan de tareas
- [ ] Alta en Apple Developer: crear el Media ID y la clave MusicKit `.p8`.
- [ ] Endpoint del developer token y variables en Render.
- [ ] Interfaz `MusicProvider` y adaptar Spotify a ella.
- [ ] `AppleMusicService` (interop JS).
- [ ] UI en Configuración y mini reproductor.
- [ ] Probar en Safari y Chrome.

## 9. Preguntas abiertas
- ¿Se paga la cuenta de Apple Developer? Sin ella no se puede hacer este spec.
- ¿Se acepta que la música suene dentro de StudyHub y no en la app Música?

## 10. Registro de cambios
- 2026-11-28: creación.
- 2026-11-28: descartado; no se pagará Apple Developer Program.
