# 004 — Módulo de configuración (sonidos, perfil y sala)

- **Estado:** En progreso
- **Fecha:** 2026-11-28
- **Autor:** Erick Barbosa
- **Relacionado:** `specs/001-cuentas-opcionales-y-salas-persistentes.md` (cuentas), `F_StudyHub/lib/data/services/sound_service.dart`

## 1. Contexto y problema

Hoy la única preferencia es activar o silenciar el sonido (`pomodoro_sound_enabled`). Hay 3 sonidos fijos en `assets/audio/`:

- `focus_end.mp3` (32 KB)
- `break_end.mp3` (19 KB)
- `task_notification.mp3` (25 KB)

Se quiere:

- Elegir entre varios sonidos, empezando por el del fin del Pomodoro.
- Tener un lugar único para las preferencias del usuario y de la sala.

## 2. Objetivos

- Pantalla/hoja de **Configuración** accesible desde la sala y desde el inicio.
- Elegir sonido por evento (fin de estudio, fin de descanso, tarea nueva) con **vista previa** y **volumen**.
- Preferencias personales: nombre en la sala, avatar, tema.
- Configuración de la sala (solo dueño): nombre de la sala y duraciones por defecto.
- Con cuenta, las preferencias se guardan en el servidor y siguen al usuario; sin cuenta, quedan en el dispositivo.

## 3. No objetivos

- Subir sonidos propios (archivos del usuario): más adelante, si se pide.
- Buscar sonidos en un catálogo externo en vivo.
- Idiomas (la app es solo en español por ahora).

## 4. Decisión clave: ¿de dónde salen los sonidos?

| Opción | Pros | Contras |
|--------|------|---------|
| **A. Archivos dentro de la app (`assets/audio/`)** | Suena al instante, sin red, sin depender de terceros. Ya es como funciona hoy. En web, Flutter solo descarga cada archivo la primera vez que se reproduce, así que más sonidos no hacen más lenta la carga inicial. | Agregar un sonido requiere publicar otra versión. Cada sonido suma ~20–40 KB. |
| B. Archivos servidos por nuestro backend o un CDN (descarga bajo demanda + caché) | Se pueden añadir sonidos sin publicar la app | Más código (descarga, caché, sin red), y el primer uso puede llegar tarde justo cuando termina el Pomodoro |
| C. API externa de sonidos (Freesound, etc.) | Catálogo enorme | Requiere API key y red, licencias variables por sonido, latencia, riesgo de que el servicio cambie o caiga. Mala experiencia para una alarma |

**Recomendación: A.** Catálogo pequeño y curado (6–8 sonidos por tipo) empaquetado en la app, en **`.ogg` / `.mp3` cortos (≤ 3 s, ≤ 40 KB)**. Con licencia **CC0 o equivalente** (p. ej. Kenney, Pixabay Sound Effects, Freesound filtrado por CC0). Si el catálogo crece mucho, se pasa a B sin cambiar la UI: el catálogo ya se modela como lista de `{ id, nombre, archivo }`.

Por qué no conviene llamar a una API cada vez: la alarma debe sonar **exactamente** al llegar a 0. Una petición de red en ese momento puede tardar o fallar, y en web el navegador puede bloquear audio que no estaba precargado.

## 5. Diseño propuesto

### 5.1 Qué contiene Configuración

**Sonidos**
- Activar/silenciar (ya existe).
- Volumen general (0–100 %).
- Sonido para: fin de estudio, fin de descanso, tarea nueva, mensaje nuevo (opcional, desactivado por defecto).
- Botón ▶ para escuchar cada opción.

**Perfil**
- Nombre con el que apareces en la sala (hoy se escribe al entrar; aquí queda guardado y se puede cambiar dentro de la sala).
- Avatar (ya existe el selector; se enlaza desde aquí).
- Tema claro/oscuro/sistema (ya existe; se agrupa aquí).

**Pomodoro (personal)**
- Notificación del navegador al terminar una fase (pide permiso), útil si la pestaña está en segundo plano.

**Sala (solo dueño)**
- Renombrar la sala.
- Duración por defecto de estudio, descanso corto y largo (hoy los descansos son fijos 5/15 min).
- Otras ideas para decidir: permitir que solo el dueño controle el Pomodoro; permitir que solo el dueño borre tareas.

### 5.2 Frontend (`F_StudyHub`)

- `lib/data/models/settings_model.dart`: `UserSettings` (sonidos, volumen, notificaciones) y `RoomSettings`.
- `lib/core/sound_catalog.dart`: catálogo `{ id, nombre, asset }` por evento, leído de `AssetManifest` (ver 5.4).
- `lib/logic/settings_provider.dart`: lee/guarda en `shared_preferences`. Con cuenta, sincroniza con el servidor (el servidor gana al iniciar sesión).
- `SoundService` lee el sonido elegido y el volumen en lugar de las constantes actuales.
- UI: `lib/ui/settings/settings_sheet.dart`, con secciones. Se abre con un icono de engranaje en el encabezado de la sala (junto a tema y ayuda) y en el inicio.

### 5.4 Carpetas de sonidos

```
F_StudyHub/assets/audio/sounds/
  README.md        ← formato, nombres y licencias (no se empaqueta)
  LICENSES.md      ← un renglón por archivo (no se empaqueta)
  focus_end/       ← fin de estudio
  break_end/       ← fin de descanso
  task_new/        ← tarea nueva
  chat_message/    ← mensaje nuevo
```

- Cada subcarpeta está declarada en `pubspec.yaml`. El catálogo se arma en tiempo de ejecución leyendo `AssetManifest` y filtrando `.mp3` / `.ogg` / `.wav` (las carpetas llevan un `.gitkeep` que se ignora). Así, añadir un sonido es solo copiar el archivo y recompilar.
- El nombre visible sale del archivo: `campana_suave.mp3` → "Campana suave".
- Los 3 sonidos actuales siguen siendo los predeterminados.

### 5.3 Backend (`B_StudyHub`)

- `User.settings` (subdocumento): `GET/PUT /api/me/settings` (solo cuentas), validado con zod.
- `Room.settings` (`focusMinutes`, `shortBreakMinutes`, `longBreakMinutes`): `PATCH /api/rooms/:roomId` (solo dueño), incluido el nombre.
- Evento `room_updated { roomId, name, settings }` a la sala cuando el dueño cambia algo.
- `pomodoroHandler` usa las duraciones de la sala en lugar de las fijas.
- Cambio de nombre dentro de la sala: evento `set_name { roomId, name }`, validado como en `join_room` (máx. 15) y reflejado en `room_users_update`.

## 6. Seguridad y privacidad

- Solo el dueño puede cambiar la configuración de la sala (comprobación por `hostId`, igual que `kick_user`).
- Validación de rangos: duraciones de 1 a 90 min, volumen de 0 a 1, ids de sonido solo del catálogo.
- Las preferencias no contienen datos sensibles.

## 7. Criterios de aceptación

- [ ] Desde la sala y el inicio se abre Configuración.
- [ ] Se puede elegir entre al menos 5 sonidos para el fin de estudio, escucharlos antes y el elegido suena al llegar a 0.
- [ ] El volumen se aplica a todos los sonidos.
- [ ] Sin cuenta, las preferencias se mantienen al recargar; con cuenta, también en otro navegador.
- [ ] El nombre se puede cambiar dentro de la sala y los demás lo ven actualizado.
- [ ] El dueño cambia nombre y duraciones de la sala; los demás lo ven sin recargar. Un no dueño no ve esas opciones y el servidor rechaza el cambio.
- [ ] Con la pestaña en segundo plano, la notificación del navegador avisa del fin de fase (si se dio permiso).

## 8. Plan de tareas

Fase A — Sonidos (solo frontend)
- [x] Crear carpetas por evento, declararlas en `pubspec.yaml` y documentar formato y licencias.
- [ ] Erick: añadir sonidos (5–8 por evento) y registrarlos en `assets/audio/sounds/LICENSES.md`.
- [x] `sound_catalog.dart`, `settings_provider.dart` (local), `SoundService` con sonido y volumen elegidos.
- [x] Hoja de Configuración con sección Sonidos y engranaje en sala e inicio.

Fase B — Perfil
- [x] Cambiar nombre dentro de la sala (`set_name`).
- [x] Agrupar avatar y tema en Configuración (ver spec 005, Fase B).
- [x] Notificaciones del navegador al terminar fase.

Fase C — Sala y sincronización
- [x] `Room.shortBreakMinutes/longBreakMinutes`, `PATCH /api/rooms/:roomId`, `room_updated`, duraciones en `pomodoroHandler` (estudio sigue eligiéndose en el reloj).
- [x] Sección "Sala" para el dueño.
- [ ] `User.settings` + `GET/PUT /api/me/settings` y sincronización con cuenta.

## 9. Preguntas abiertas

Resueltas (2026-11-28):

- Sonidos **dentro de la app** (opción A). Erick elige y descarga los archivos; la estructura de carpetas ya está creada (ver 5.4).
- Estudio, descanso corto y descanso largo **configurables por sala**.
- **Solo el dueño** configura la sala. El control del Pomodoro y el borrado de tareas siguen abiertos a todos (sin cambios).
- **Sí** hay sonido para mensajes nuevos del chat (se puede desactivar en Configuración).

## 10. Registro de cambios

- 2026-11-28: creación.
- 2026-11-28: aprobado. Decisiones de la sección 9; carpetas de sonidos creadas.
- 2026-11-28: Fase A implementada. Las preferencias de sonido viven en `SoundNotifier` (`sound_service.dart`: volumen, sonido por evento, sonido del chat) en lugar de un `settings_provider` aparte; el provider general llegará con perfil y sala. La hoja (`lib/ui/settings/settings_sheet.dart`) también agrupa el tema. Engranaje en el inicio, en la pantalla de crear/unirse y en el encabezado de la sala (en celular, dentro de la hoja de miembros). La vista previa suena aunque el sonido esté silenciado. Los reproductores de audio se crean al primer sonido.
- 2026-11-28: adelantado de la Fase C el renombrado de la sala (`PATCH /api/rooms/:roomId` con `name`, solo dueño, evento `room_updated`), pedido junto al rediseño. Las duraciones de la sala siguen pendientes.
