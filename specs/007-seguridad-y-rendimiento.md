# 007 — Seguridad y rendimiento (por fases)

- **Estado:** Borrador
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
- [ ] F1: una petición desde un origen no permitido recibe un error CORS; un body inválido devuelve 400 con mensaje y no 500.
- [ ] F2: un socket sin token válido no puede unirse a una sala; un usuario de otra sala no puede emitir eventos en ella.
- [ ] F3: el access token caduca en ≤ 15 min y el refresh lo renueva sin pedir login.
- [ ] F4: las consultas del chat usan índice (`explain` muestra IXSCAN).
- [ ] F5: la puntuación Lighthouse Performance sube y queda registrada en el spec.

## 8. Plan de tareas
- [ ] Fase 1
- [ ] Fase 2
- [ ] Fase 3
- [ ] Fase 4
- [ ] Fase 5

## 9. Preguntas abiertas
- ¿Refresh token en cookie `httpOnly` (requiere CORS con credenciales) o en almacenamiento local?
- ¿Se paga un plan de Render sin *sleep*?

## 10. Registro de cambios
- 2026-11-28: creación.
