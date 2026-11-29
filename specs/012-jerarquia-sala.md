# 012 — Jerarquía visual de la sala

- **Estado:** En progreso
- **Fecha:** 2026-11-28
- **Autor:** Erick Barbosa
- **Relacionado:** specs/004, specs/005, `F_StudyHub/lib/ui/room/*`, `pomodoro_timer`

## 1. Contexto y problema
La distribución general es buena (reloj a la izquierda en tablet; Foco, Tareas y Chat en móvil). **No se rehace.** Según las capturas de tablet y móvil, el problema es de jerarquía: hay controles duplicados y demasiados controles con el mismo peso alrededor del reloj.

Hallazgos:
1. **Ayuda duplicada.** Aparece un `?` en el header y otro en la tarjeta Pomodoro. En móvil, el `?` ocupa una fila propia y le quita altura al reloj.
2. **Chat duplicado.** En tablet y móvil hay un botón de chat en el header y además una pestaña o entrada de Chat en la navegación. Son dos formas de hacer lo mismo.
3. **Dos filas de controles sobre el reloj**: modo (Enfoque, Descanso corto, Descanso largo) y duración (25, 5, 15 min, Otro). Pesan tanto como el reloj, aunque la duración se cambia pocas veces.
4. **Icono de sonido** flotando junto al aro, sin relación visual con nada.
5. **Spotify en el header de tablet**: solo aparece una carátula pequeña en el centro, sin título; no se entiende qué es. En móvil el mini reproductor sí funciona bien.
6. **Móvil**: el header no tiene botón de QR (en tablet sí).

## 2. Objetivos
- Que el reloj y el botón Iniciar sean lo dominante. Tareas y chat quedan como secundarios, y código, QR, personas, ayuda y Spotify como accesorios.
- Cada acción en un solo lugar.
- Ganar altura útil en móvil.

## 3. No objetivos
- Cambiar los layouts base (3 columnas en laptop, 2 en tablet y pestañas en móvil).
- Cambiar la lógica del timer, el chat o Spotify.

## 4. Diseño propuesto
1. **Un solo `?`**, en el header. Abre "¿Cómo funciona?" con el tutorial; la ayuda específica del Pomodoro pasa a ser una sección de ese mismo diálogo. Se quita el `?` de la tarjeta Pomodoro. En móvil desaparece la fila suelta del `?`.
2. **Chat**: en tablet y móvil se quita el botón de chat del header; se entra por la pestaña o la navegación. "Ocultar chat" se mueve a Configuración › Chat y al menú de la pestaña. En laptop se mantiene el plegado actual, que no tiene pestaña.
3. **Duración compacta**: se quita la fila 25/5/15/Otro. La duración se muestra como un chip "25 min ▾" bajo el estado ("En pausa"). Al tocarlo se abre un selector con 25, 5, 15 y Otro. Mientras el timer corre, el chip se deshabilita.
4. **Sonido** pasa a la fila de controles, junto a reiniciar y saltar, con el mismo estilo que ellos.
5. **Spotify en tablet**: se quita del header y se usa el mismo mini reproductor de móvil, al pie de la tarjeta del reloj. En laptop se queda en el header como pastilla con título y artista, si cabe.
6. **Header móvil**: nombre y código a la izquierda; a la derecha personas, QR y un menú `⋯` (ayuda, configuración). Así caben como máximo 3 botones.
7. **Pesos visuales**: Iniciar es el único botón relleno. Saltar pasa a contorno, igual que reiniciar, para no competir con Iniciar.

```
Tablet                                   Móvil
┌ ← Proyectos  VCC5P5 ⧉ ▦     👥 ? ⚙ ┐   ┌ ← Proyectos      👥1 ▦ ⋯ ┐
│┌ Pomodoro ─────┐ ┌ Tareas | Chat ─┐│   │ VCC5P5 ⧉                   │
││[Enf|Corto|Lar]│ │ + Nueva tarea  ││   │ [Enfoque|Corto|Largo]      │
││   ( 25:00 )   │ │                ││   │        ( 25:00 )           │
││   En pausa    │ │                ││   │        En pausa            │
││  [25 min ▾]   │ │                ││   │       [25 min ▾]           │
││ ● ● ● ●  1/4  │ │                ││   │      ● ● ● ●  1/4          │
││ ↺ [▶ Iniciar] ⏭ 🔊             ││   │ ↺ [ ▶ Iniciar ] ⏭ 🔊        │
││ ♪ 666 · Yan…  ▶ ⏭│ │            ││   │ ♪ 666 · Yan Block   ▶ ⏭   │
│└───────────────┘ └────────────────┘│   │ Foco   Tareas   Chat       │
```

## 6. Seguridad y privacidad
Sin impacto.

## 7. Criterios de aceptación
- [x] En tablet y móvil solo hay un acceso a la ayuda y ningún botón de chat en el header mientras el chat está visible (`chat_rail_test`).
- [ ] En móvil el reloj gana al menos 40 px de alto disponible respecto a hoy, a 390×844.
- [x] Sobre el reloj queda una sola fila de controles (el modo) (`pomodoro_layout_test`).
- [x] La duración se cambia desde el chip y se deshabilita con el timer corriendo.
- [ ] En tablet Spotify aparece al pie de la tarjeta del reloj, con título y artista.
- [x] Iniciar es el único botón relleno de la tarjeta del reloj.
- [x] Sin overflow: suite `room_workspace_test` (320–1440 px) y `pomodoro_layout_test`; 195 tests pasan.

## 8. Plan de tareas
- [x] Unificar la ayuda (header y diálogo).
- [x] Quitar el chat del header en tablet y móvil; mover "Ocultar chat".
- [x] Chip de duración y selector.
- [x] Sonido en la fila de controles; estilo de Saltar.
- [x] Spotify en tablet al pie del reloj.
- [x] Header móvil con menú `⋯` y QR.
- [x] Tests de layout a 360, 768 y 1280 px.

## 9. Preguntas abiertas
- ~~¿Se quita también el botón de chat del header en laptop?~~ Resuelto: en laptop ya no existe (`if (!wide)`); el riel queda igual.

## 10. Registro de cambios
- 2026-11-28: creación a partir de las capturas de tablet y móvil.
- 2026-11-28: aprobado por el usuario.
- 2026-11-28: desviaciones durante la implementación:
  - El botón de chat del header no desaparece del todo: aparece solo con el chat oculto, para poder volver a mostrarlo (en tablet como botón; en móvil como opción "Mostrar chat" del menú `⋯`, con punto si hay mensajes sin leer). Sin esto no habría forma de recuperar el chat.
  - "¿Qué es un Pomodoro?" no se integra en el tutorial: queda en Configuración › Ayuda y en el menú `⋯` de móvil.
  - El criterio de "+40 px de alto en móvil" no se midió con exactitud: se quitaron la fila de duración y la del `?`, que juntas suman más de 40 px.
