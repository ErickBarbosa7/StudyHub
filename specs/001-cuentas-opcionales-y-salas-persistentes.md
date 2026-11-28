# 001 — Cuentas opcionales y salas persistentes

- **Estado:** Implementado
- **Fecha:** 2026-11-28
- **Autor:** Erick Barbosa
- **Relacionado:** `context/plan_seguridad.md` (Fase 2: token por usuario)

## 1. Contexto y problema

Hoy StudyHub funciona sin cuentas: el cliente genera un `id` local (`User.generateLocal`, timestamp + aleatorio), lo guarda en `shared_preferences` y el servidor confía en él (`hostId`, `userId`, `senderId` vienen del payload). Las salas viven en Mongo (`Rooms`) pero los usuarios conectados solo en memoria (`usersByRoom`), con un periodo de gracia de 1 h.

Consecuencias:

- No hay forma de recuperar "mis salas" en otro dispositivo o tras borrar el navegador.
- Cualquiera puede suplantar un `userId` / `hostId` (vulnerabilidad #1 del plan de seguridad).
- Las salas no tienen dueño real ni miembros persistentes.

Se quiere **mantener el uso sin login** (entrar con nombre y código/QR) y **añadir cuentas opcionales** que permitan tener salas propias persistentes.

## 2. Objetivos

- Uso como invitado idéntico al actual: nombre + código/QR, sin registro.
- Registro / inicio de sesión opcional (email + contraseña en la primera versión).
- Un usuario con cuenta puede: crear salas persistentes, ver la lista de "mis salas", volver a entrar desde cualquier dispositivo.
- Un invitado puede convertir su sesión en cuenta sin perder la sala actual ("guardar mi progreso").
- Identidad emitida y validada por el servidor para invitados y cuentas (cierra la vulnerabilidad #1).

## 3. No objetivos

- Login social (Google, etc.): se deja preparado pero fuera de v1.
- Roles avanzados (moderadores, permisos por tarea).
- Recuperación de contraseña por email (v2; requiere proveedor SMTP).
- Salas privadas con invitación obligatoria (v2).

## 4. Diseño propuesto

### Idea central: "identidad siempre, cuenta opcional"

Todo cliente tiene una **identidad emitida por el servidor**:

| Tipo | Cómo se obtiene | Persistencia |
|------|-----------------|--------------|
| `guest` | Automático al abrir la app (`POST /api/auth/guest`) | Token en el dispositivo; caduca (p. ej. 30 días sin uso) |
| `account` | Registro / login | Documento `User` en Mongo; tokens renovables |

Ambos usan el mismo mecanismo de token (JWT de acceso corto + refresh token), así el resto del sistema (sockets, salas, tareas) solo conoce un `userId` verificado y no le importa si es invitado o cuenta. Esto implementa directamente la Fase 2 del plan de seguridad.

### 4.1 Backend (`B_StudyHub`)

Nuevas dependencias: `jsonwebtoken`, `argon2` (hash de contraseñas), `express-rate-limit` (login/registro), `zod` (validación de payloads).

Nuevos módulos:

- `src/models/User.ts`
- `src/models/RefreshToken.ts` (o campo en `User` con lista de hashes)
- `src/auth/tokens.ts` — firma/verificación JWT (`JWT_SECRET`, `JWT_REFRESH_SECRET` desde `.env`).
- `src/routes/authRoutes.ts` + `src/controllers/authController.ts`
- `src/middleware/requireAuth.ts` (HTTP) y `src/sockets/auth.ts` (`io.use(...)`).

Cambios:

- `createRoom`: deja de leer `hostId` del body; usa `req.auth.userId`. Si es `account`, la sala se marca `persistent: true`.
- Handlers de socket: usan `socket.data.userId` en vez del `userId`/`senderId` del payload.
- Salas de invitados: TTL en Mongo (índice `expireAt`, p. ej. 7 días sin actividad). Salas de cuentas: sin TTL.

### 4.2 Frontend (`F_StudyHub`)

- `AuthProvider` (Riverpod): estado `guest | account | loading`, guarda tokens. En web usar `shared_preferences` (aceptable para v1; en móvil `flutter_secure_storage`).
- `ApiService`: añade `Authorization: Bearer` y refresco automático en 401.
- `WebSocketService`: envía token en `auth` del handshake; reconecta con token renovado.
- UI:
  - Home sin cambios para invitados + botón discreto "Iniciar sesión / Crear cuenta".
  - Pantallas `login_screen.dart` y `register_screen.dart`.
  - Sección "Mis salas" en Home visible solo con cuenta.
  - Dentro de una sala como invitado: aviso "Crea una cuenta para guardar esta sala".

### 4.3 Modelo de datos

```ts
// User
{
  _id, kind: 'guest' | 'account',
  email?: string (único, lowercase, sparse),
  passwordHash?: string,
  displayName: string,
  avatarSeed?: string,
  createdAt, lastSeenAt
}

// Room (cambios)
{
  ...actual,
  ownerId: ObjectId<User>,      // reemplaza hostId string libre
  persistent: boolean,
  members: [{ userId, role: 'owner' | 'member', joinedAt }],
  expireAt?: Date               // solo salas no persistentes
}
```

Migración: salas existentes conservan `hostId` como campo legado; `ownerId` opcional hasta que el host se reconecte. Detalle en tarea de migración.

### 4.4 API / eventos de socket

| Método | Ruta | Descripción |
|--------|------|-------------|
| POST | `/api/auth/guest` | Crea identidad invitado → `{ accessToken, refreshToken, user }` |
| POST | `/api/auth/register` | Email + contraseña + nombre. Si viene con token de invitado, **convierte** ese mismo `User` a `account` (mismo `_id`, conserva salas) |
| POST | `/api/auth/login` | Devuelve tokens. Opcional: fusionar salas del invitado actual |
| POST | `/api/auth/refresh` | Rota refresh token |
| POST | `/api/auth/logout` | Revoca refresh token |
| GET | `/api/me` | Usuario actual |
| GET | `/api/me/rooms` | Salas donde es miembro (solo `account`) |
| POST | `/api/auth/merge-guest` | Tras login, transfiere salas del invitado a la cuenta si el usuario acepta |

Sockets: handshake `auth: { token }`. Sin token válido → conexión rechazada.

## 5. Alternativas consideradas

| Opción | Pros | Contras | Decisión |
|--------|------|---------|----------|
| JWT propio + argon2 en el backend actual | Sin dependencias externas, encaja con Mongo y con Fase 2 de seguridad, buen material académico | Hay que implementar refresh, rate limit y hashing con cuidado | **Elegida** |
| Firebase Auth / Supabase Auth | Login social y recuperación gratis, anonymous auth nativo | Otro proveedor, verificación de tokens externos en sockets, dependencia de servicio | Descartada para v1; reconsiderar si se pide login con Google |
| Mantener ids locales y añadir "cuenta" solo como perfil | Mínimo cambio | No cierra la suplantación; dos sistemas de identidad | Descartada |
| Magic link por email (sin contraseña) | Mejor UX, sin contraseñas | Requiere SMTP desde v1 | Pospuesta a v2 |

## 6. Seguridad y privacidad

- Contraseñas con argon2id; nunca se devuelven ni se registran en logs.
- Access token 15 min; refresh 30 días, rotado y guardado como hash.
- Rate limit en `/api/auth/*` (p. ej. 10 intentos / 15 min por IP).
- Mensajes de error de login genéricos ("credenciales inválidas").
- CORS cerrado antes de desplegar (Fase 1 del plan de seguridad es prerrequisito).
- Secretos solo en `.env` / variables de Render, nunca en el repo.

## 7. Criterios de aceptación

- [x] Un usuario nuevo entra a una sala con nombre + código sin ver ninguna pantalla de login.
- [x] Un invitado crea cuenta desde dentro de una sala y sigue en la misma sala con el mismo avatar y autoría de mensajes/tareas.
- [x] Con cuenta, al iniciar sesión en otro navegador aparece "Mis salas" con las salas creadas.
- [x] Un socket sin token, o con token inválido/expirado, es rechazado.
- [x] Enviar `send_message` con un `senderId` ajeno no permite suplantar: el servidor usa la identidad del token.
- [x] Solo el `owner` puede expulsar usuarios o borrar la sala.
- [x] Salas de invitado sin actividad desaparecen tras el TTL; salas de cuenta no.
- [x] Una cuenta con 10 salas propias no puede crear la 11.ª (`409`).
- [x] Un invitado con salas activas que inicia sesión ve un diálogo; solo si acepta, las salas pasan a su cuenta.
- [x] 11 intentos de login fallidos en 15 min desde la misma IP devuelven 429.

## 8. Plan de tareas

Fase A — Identidad (sin UI visible nueva)
- [x] Modelo `User`, `tokens.ts`, `POST /api/auth/guest`, `/refresh`.
- [x] Middleware de socket y de HTTP; handlers usan `socket.data.userId`.
- [x] Frontend: `AuthProvider` obtiene token invitado al arrancar; `ApiService` y `WebSocketService` lo envían.

Fase B — Cuentas
- [x] `register` (con conversión de invitado), `login`, `logout`, `/api/me`.
- [x] Rate limit + validación con zod.
- [x] Pantallas login/registro y botón en Home.
- [x] `merge-guest` + diálogo de fusión tras login.

Fase C — Salas persistentes
- [x] Cambios en `Room` (`ownerId`, `members`, `persistent`, `expireAt`) + script de migración.
- [x] Límite de 10 salas por cuenta.
- [x] `GET /api/me/rooms` y sección "Mis salas".
- [x] Aviso "guarda esta sala" para invitados.

Fase D — Cierre
- [x] Verificar criterios de aceptación.
- [x] Actualizar README y `context/plan_seguridad.md`.

## 9. Preguntas abiertas

Resueltas:

- Invitado puede crear salas: **sí, temporales** (con `expireAt`).
- Login con Google: **fuera de v1**. El diseño lo deja preparado: añadir `googleId?: string` (único, sparse) en `User` y `POST /api/auth/google`, que verifica el ID token con `google-auth-library` y emite los mismos JWT propios. Frontend con `google_sign_in`. Requiere cliente OAuth en Google Cloud Console con orígenes autorizados (Netlify + `localhost`). Se hará en un spec aparte.
- TTL de salas de invitado: **7 días sin actividad**.
- Límite: **10 salas por cuenta** (como dueño). Al crear la 11.ª, `409` con mensaje claro.
- Invitado con salas activas que inicia sesión: **se le pregunta** con un diálogo ("¿Pasar estas salas a tu cuenta?"). Si acepta, `POST /api/auth/merge-guest` transfiere propiedad y membresías respetando el límite de 10; si rechaza, las salas siguen siendo temporales.

## 10. Registro de cambios

- 2026-11-28: creación.
- 2026-11-28: resueltas preguntas sobre salas de invitado y login con Google.
- 2026-11-28: TTL 7 días, límite 10 salas, fusión con confirmación. Spec aprobado.
- 2026-11-28: Fase A implementada. El refresh token es opaco (aleatorio, guardado como hash SHA-256 en `RefreshTokens` con TTL), no un JWT, así no hace falta `JWT_REFRESH_SECRET`. En el frontend la identidad vive en `AuthService` (singleton en `lib/data/services/auth_service.dart`), no en un provider de Riverpod; el provider llegará con la UI de cuentas en la Fase B. `send_message` ahora exige que el emisor esté en la sala.
- 2026-11-28: Fase B implementada. Desvíos: contraseñas con `scrypt` de `node:crypto` (N=2^15) en lugar de argon2id, para evitar una dependencia nativa en Render; nivel de seguridad equivalente para este uso. Login/registro en un diálogo (`account_dialog.dart`) en vez de pantallas, con `AccountButton` en Home y en la pantalla de crear/unirse. `merge-guest` exige un `mergeToken` firmado (10 min) que el login emite solo si llega con token de invitado con salas; así nadie puede reclamar salas ajenas. Iniciar sesión cambia de identidad y reabre el socket; por eso solo se ofrece fuera de la sala. Registrarse desde dentro de la sala (aviso "guarda esta sala") queda en la Fase C. `POST /api/auth/guest` y `/register` también tienen límite (30 / 15 min por IP).
- 2026-11-28: Fase C implementada. Desvíos:
  - Se conserva el campo `hostId` como dueño en lugar de `ownerId` (renombrarlo obligaba a migrar datos y cambiar la app sin ganancia). Los miembros guardan solo `userId` y `joinedAt`; el rol se deduce de `hostId`.
  - Caducidad de salas de invitado con un barrido cada hora (`services/roomLifecycle.ts`) en lugar de índice TTL de Mongo, para borrar también el chat y no borrar salas con gente conectada. La actividad (cualquier evento de socket con `roomId`) aplaza la caducidad 7 días, como mucho una escritura por sala y hora.
  - Las salas ya **no se borran al quedar vacías**. En salas persistentes el dueño no se transfiere al salir; en las de invitado se mantiene la transferencia.
  - Nuevo `DELETE /api/rooms/:roomId` (solo dueño) que expulsa a quien esté dentro con el evento `room_deleted`.
  - Registrarse hace persistentes las salas propias del invitado (máx. 10, las más recientes). `merge-guest` también, y las que excedan el límite pasan a la cuenta pero siguen temporales.
  - Migración idempotente al arrancar (`migrateRooms`): las salas existentes pasan a temporales con 7 días de margen.
  - Aviso en la sala: chip "Guardar sala" (dueño invitado; abre registro sin opción de login) o "Temporal" (resto).
- 2026-11-28: probado por el usuario; spec cerrado.
