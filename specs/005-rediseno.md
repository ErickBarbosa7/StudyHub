# 005 — Rediseño de la sala

- **Estado:** En progreso
- **Fecha:** 2026-11-28
- **Autor:** Erick Barbosa
- **Relacionado:** `specs/002-integracion-spotify.md`, `specs/004-configuracion.md`, `context/Redesign.md`

## 1. Contexto y problema

Con Spotify, cuentas y Configuración, el encabezado de la sala acumuló botones sin un orden claro: Spotify no quedaba centrado, el perfil no estaba al extremo y el tema y la configuración competían por espacio. Además, en los diálogos nuevos el botón "Cancelar" aparecía encima del botón principal, y la configuración se podía abrir fuera de la sala, donde no aplica.

## 2. Objetivos (Fase A, aprobada por Erick en la conversación del 2026-11-28)

- Configuración **solo dentro de la sala**.
- Encabezado en tres zonas: sala a la izquierda, **Spotify en el centro real**, ayuda + **perfil al extremo derecho con Configuración**.
- Diálogos de confirmación con "Cancelar" y la acción principal **lado a lado**.

## 3. No objetivos

- Rediseñar Pomodoro, tareas o chat (fases siguientes, a definir).
- Cambiar paletas o tipografía.

## 4. Diseño

### 4.1 Encabezado (laptop y tablet)

| Zona | Contenido |
|------|-----------|
| Izquierda | Salir · nombre de la sala · código · QR · aviso de sala temporal |
| Centro | Spotify |
| Derecha | (tablet: mostrar/ocultar chat) · Ayuda · avatares de la sala · **Configuración** |

- Izquierda y derecha tienen el mismo ancho, así Spotify queda en el centro exacto. El centro ocupa el 28 % del ancho (máx. 360 px).
- Solo con 1150 px o más de ancho útil. Con menos, no caben tres zonas iguales y Spotify ocupa el hueco libre entre los dos lados.
- La zona izquierda se compacta sola: la etiqueta "Código" y el texto del aviso temporal solo aparecen si sobra espacio.
- El botón de tema sale del encabezado: ya está dentro de Configuración.
- Celular: sin cambios (Configuración sigue en la hoja de miembros).

### 4.2 Configuración

- Se quita el engranaje del inicio y de la pantalla de crear/unirse.

### 4.3 Diálogos

- Nuevo `showConfirmDialog` (`lib/ui/widgets/confirm_dialog.dart`) con el estilo de los diálogos existentes (expulsar, salir): dos `TextButton` en la misma fila.
- Causa del fallo: el `ElevatedButton` del tema tiene `minimumSize: Size.fromHeight(56)` (ancho infinito) y el `AlertDialog` apilaba las acciones.
- Lo usan: borrar sala (Mis salas), vaciar chat, sala temporal y pasar salas a la cuenta.
- El aviso de "¿Salir de la sala?" decía que la sala desaparece si sale el último; ya no es así desde el spec 001 y se corrigió el texto.

## 5. Criterios de aceptación

- [x] Configuración no aparece fuera de la sala.
- [x] En laptop, Spotify queda en el centro horizontal del encabezado.
- [x] Perfil (avatares) y Configuración al extremo derecho.
- [x] "Cancelar" y "Borrar" (y el resto de confirmaciones nuevas) en la misma fila.
- [x] Sin desbordes en 320, 720, 834, 1100 y 1440 px (tests de `room_workspace_test` y `chat_rail_test`).

## 6. Plan de tareas

Fase A
- [x] `showConfirmDialog` y reemplazo en los 4 diálogos.
- [x] Encabezado en tres zonas con fallback para anchos menores.
- [x] Quitar Configuración fuera de la sala y el botón de tema del encabezado.

Fase B — Menos saturación, móvil primero (pedida por Erick el 2026-11-28)
- [x] Tema (modo oscuro) **solo en Configuración**: se quita del inicio, de crear/unirse y de la hoja de miembros.
- [x] Avatar solo desde Configuración: tocar tu avatar en el chat o en la lista de miembros ya no abre el selector.
- [x] Configuración por secciones en tarjetas: **Tu perfil** (avatar, nombre, cuenta), **Spotify** (conectar / cerrar sesión), **Sala** (estado, renombrar, guardar), **Sonidos**, **Apariencia**.
- [x] Acciones como filas de lista (icono, texto, flecha; 48 px de alto) en lugar de botones a todo el ancho.
- [x] En pantallas angostas los selectores de sonido bajan a su propia línea.
- [x] Encabezado móvil: salir · nombre y código · (carátula de Spotify solo si suena algo) · chat · personas · Configuración. La hoja de miembros queda solo con invitación y personas.
- [x] Se quita "Sala de estudio" bajo el nombre: las salas sirven para cualquier tipo de organización.
- [x] El dueño puede **renombrar la sala** desde Configuración → Sala (`PATCH /api/rooms/:roomId`, evento `room_updated`).
- [x] Cambiar tu nombre dentro de la sala (evento `set_name`).

Fase C — Configuración por categorías y más opciones (2026-11-28)
- [x] Configuración navegable: móvil = lista (con tu perfil arriba) → página por categoría; escritorio (≥ 840 px) = diálogo de dos paneles (menú y página).
- [x] Categorías: Perfil y cuenta · Sala · Sonidos · Notificaciones · Chat · Spotify · Apariencia y accesibilidad · Ayuda.
- [x] Nuevas opciones: descansos corto/largo por sala (dueño; `PATCH /api/rooms/:roomId`), aviso del navegador al terminar una fase, vibración, tiempo en el título de la pestaña, vistas previas de enlaces on/off, mostrar "escribiendo" on/off, tamaño de texto (4 niveles), reducir animaciones, cerrar sesión de la cuenta (sale de la sala), ver tutorial.
- [x] Spotify en móvil: mini reproductor sobre la navegación inferior (solo si suena algo) y tarjeta grande en Configuración → Spotify.
- [x] Avisos en escritorio (≥ 1024 px): toast compacto arriba a la derecha, bajo el encabezado, con ✕ y cierre automático. Tablet y móvil conservan la barra inferior. Todos los `SnackBar` sueltos pasan por `showAppMessage`.
- [x] Textos generales: "Organízate y concéntrate en equipo", modo "Enfoque" en lugar de "Estudio", tutorial sin hablar solo de estudiar.

Fase D — Paletas (2026-11-28)
- [x] Paletas elegibles en Configuración → Apariencia, con vista previa: **Automática** (blanca o negra según el sistema), **Blanca**, **Negra** (negro neutro) y **Vino** (rojos oscuros, acento rosa; el error pasa a naranja para no confundirse con el acento).
- [x] La preferencia antigua claro/oscuro se migra (claro → Blanca, oscuro → Negra).
- [x] Contraste verificado con `test/palette_contrast_test.dart` (texto ≥ 7:1, secundario ≥ 4.5:1, botón ≥ 4.5:1, acentos ≥ 3:1). La Blanca se oscureció un poco (gris, acento, azul de descanso largo y ámbar de ayuda) porque no cumplía.
- [x] Revisión visual en las tres paletas: inicio, sala (Pomodoro, tareas, chat), Configuración y móvil.
- Reemplaza el selector de paletas de `dev` (#7: estudio, azul, enfoque).

Fases siguientes
- [ ] Definir con Erick qué más se rediseña (Pomodoro, tareas, chat, inicio). Pendiente también revisar los textos que hablan solo de "estudiar" (lema del inicio, tutorial).

## 7. Preguntas abiertas

- ¿Qué partes siguen en el rediseño?

## 8. Registro de cambios

- 2026-11-28: creación; Fase A implementada.
- 2026-11-28: Fase B implementada. Fuera de la sala ya no hay botón de tema: la app usa el último tema elegido (o el del sistema).
