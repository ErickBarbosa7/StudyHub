# 009 — Diseño de Spotify en tablet

- **Estado:** Borrador
- **Fecha:** 2026-11-28
- **Autor:** Erick Barbosa
- **Relacionado:** specs/002, specs/005, F_StudyHub/lib/ui/room/spotify_now_playing.dart

## 1. Contexto y problema
El mini reproductor de Spotify está pensado para escritorio y móvil. En tablet (aprox. 600–1024 px) se ve mal: proporciones, espacio y controles no encajan. **Completar con capturas del problema.**

## 2. Objetivos
- Layout específico para tablet, en vertical y en horizontal.
- Controles táctiles ≥ 48 px.

## 3. No objetivos
- Cambiar la lógica de Spotify.
- Cambiar el diseño de escritorio o móvil.

## 4. Diseño propuesto
- Breakpoint de tablet centralizado (reusar los de spec 005).
- Vertical: tarjeta horizontal a todo el ancho del panel (carátula 64 px, texto y controles).
- Horizontal: tarjeta compacta dentro de la columna lateral.
- El texto largo se trunca con elipsis o marquee.

## 7. Criterios de aceptación
- [ ] A 768×1024 y 1024×768 no hay overflow (sin franjas amarillas en debug).
- [ ] Los botones play/pausa/siguiente miden ≥ 48×48.
- [ ] Escritorio y móvil se ven igual que antes (comparar capturas).

## 8. Plan de tareas
- [ ] Capturas del estado actual.
- [ ] Layout de tablet en `spotify_now_playing.dart`.
- [ ] Verificar en vertical y horizontal.

## 9. Preguntas abiertas
- ¿Qué parte se ve mal exactamente? (adjuntar captura)

## 10. Registro de cambios
- 2026-11-28: creación.
