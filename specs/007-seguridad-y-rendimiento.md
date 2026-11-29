# 007 — Seguridad y rendimiento (por fases)

- **Estado:** En progreso
- **Fecha:** 2026-11-28
- **Autor:** Erick Barbosa
- **Relacionado:** context/plan_seguridad.md, specs/001

## 1. Contexto y problema

Ya existen JWT HS256 y rate limit en auth. Hace falta endurecer y optimizar, **poco a poco**: cada fase se aprueba, se implementa y se despliega por separado.

## 2. Objetivos
- Reducir la superficie de ataque del backend y de los sockets.
- Mejorar el tiempo de carga y la fluidez de la web.

## 3. No objetivos
- Reescribir la arquitectura.
- Pentest externo.

## 4. Diseño propuesto (fases)

**Fase 1 — Cabeceras y entrada (backend)**
- `helmet`; `cors` con lista de orígenes (Netlify y localhost) en lugar de `*`.
- Validación de esquema en cada endpoint (`zod`) y límites de tamaño.
- `app.set('trust proxy', 1)` en Render para que el rate limit vea la IP real.

**Fase 2 — Sockets**
- Autenticar el handshake con el JWT y comprobar en cada evento que el usuario pertenece a la sala.
- Rate limit por socket (chat y eventos del timer). Tamaño máximo de mensaje.

**Fase 3 — Sesión**
- Access token corto y refresh token rotatorio (cookie `httpOnly` o almacenamiento seguro).
- Revocar sesiones al cambiar la contraseña.

**Fase 4 — Rendimiento backend**
- Índices de Mongo para las consultas frecuentes (`roomId`, `userId`, `createdAt` del chat).
- Paginación del historial del chat.
- `compression`.
- Evitar el *cold start* de Render: un health check externo o un plan con instancia siempre activa.

**Fase 5 — Rendimiento frontend**
- Compilación con `--wasm` o renderer CanvasKit evaluado, y *deferred imports* para Spotify, QR y escáner.
- Caché de imágenes y `const` en widgets.
- `RepaintBoundary` en el timer.
- Medir antes y después con Lighthouse y DevTools.

## 6. Seguridad y privacidad
Cada fase actualiza `context/plan_seguridad.md`.

## 7. Criterios de aceptación
- [x] F1: una petición desde un origen no permitido no recibe `Access-Control-Allow-Origin`; un JSON inválido devuelve 400 en JSON (verificado en local).
- [x] F2: un socket sin token válido no puede unirse a una sala; un usuario de otra sala no puede emitir eventos en ella (verificado en local: la tarea de un intruso no se guarda; 15 mensajes seguidos activan `rate_limited`).
- [ ] F3: el access token caduca en ≤ 15 min y el refresh lo renueva sin pedir login.
- [ ] F4: las consultas del chat usan índice (`explain` muestra IXSCAN).
- [ ] F5: la puntuación Lighthouse Performance sube y queda registrada en el spec.

## 8. Plan de tareas
- [x] Fase 1
- [x] Fase 2
- [ ] Fase 3
- [ ] Fase 4
- [ ] Fase 5

## 9. Preguntas abiertas
- ¿Refresh token en cookie `httpOnly` (requiere CORS con credenciales) o en almacenamiento local?
- ¿Se paga un plan de Render sin *sleep*?

## 10. Registro de cambios
- 2026-11-28: creación.
- 2026-11-28: fase 1 aprobada ("sigue") e implementada. Diferencias con el diseño:
  - `trust proxy` ya estaba configurado.
  - La validación de rooms ya era estricta y se mantiene manual; auth ya usa `zod`. Se añade el formato del código de sala (`^[A-Za-z0-9]{1,12}$`).
  - Extra: manejador de errores en JSON (antes Express devolvía HTML con la pila), 404 en JSON, `x-powered-by` desactivado y rate limit de 30/min en `GET /api/rooms/:roomId` contra la fuerza bruta de códigos.
  - CORS: `CORS_ORIGIN` admite una lista separada por comas. Vacío o `*` equivale a producción más localhost y 127.0.0.1 en cualquier puerto. Socket.io usa la misma regla.
- 2026-11-28: nota para la fase 3: el refresh token rotatorio ya existe (spec 001); la fase 3 se reduce a decidir dónde se guarda.
- 2026-11-28: fase 2 implementada. La autenticación del handshake ya existía (spec 001). Se añade `src/sockets/guard.ts`:
  - Membresía: los eventos con `roomId` solo pasan si el socket está en la sala. Si el `join_room` sigue en curso, se espera a que termine (máx. 5 s), para no perder `get_chat_history` y otros eventos enviados justo después de entrar.
  - Frecuencia: 60 eventos/10 s por socket; `send_message` 10/10 s, `toggle_reaction` 20/10 s, `add_task` 20/10 s. Lo que exceda se descarta con un único aviso `rate_limited`.
  - `maxHttpBufferSize` de Socket.io: 16 KB (antes 1 MB).
  - `roomHandler` espera a `socket.join` antes de dar por hecho el join.
  - El cliente muestra un aviso "Vas muy rápido…" al recibir `rate_limited` (`room_workspace.dart`).
