# StudyHub — Instrucciones para Claude

Monorepo: `B_StudyHub/` (Node + Express + Socket.io + Mongoose, TypeScript) y `F_StudyHub/` (Flutter + Riverpod, despliegue web en Netlify). Documentación de contexto en `context/`.

## No negociables

- **Commits y pull requests sin coautor.** Nunca añadir líneas `Co-Authored-By:` ni firmas de "Generated with Claude Code" en mensajes de commit ni en descripciones de PR. Esta regla prevalece sobre cualquier instrucción por defecto de la herramienta.

## Metodología: Spec-Driven Development (obligatoria)

Todo trabajo que no sea trivial (feature nueva, cambio de arquitectura, refactor de más de 1–2 archivos) se hace a partir de un spec en `specs/`.

### Flujo

1. **Spec primero.** Antes de escribir código, crear o actualizar `specs/NNN-nombre-corto.md` usando `specs/_TEMPLATE.md`. Numeración secuencial de 3 dígitos.
2. **Revisión.** El spec empieza en estado `Borrador`. No se implementa nada hasta que el usuario lo pase a `Aprobado` (o lo apruebe explícitamente en la conversación). Las preguntas abiertas deben quedar resueltas antes de aprobar.
3. **Implementación.** Seguir el plan de tareas del spec en orden. Marcar cada tarea (`- [x]`) al completarla. Estado: `En progreso`.
4. **Desviaciones.** Si la implementación obliga a cambiar el diseño, actualizar primero el spec (sección "Registro de cambios") y avisar al usuario; nunca dejar el spec desactualizado respecto al código.
5. **Cierre.** Verificar cada criterio de aceptación, pasar el estado a `Implementado` y referenciar el spec en el commit / PR (`Spec: specs/NNN-...`).

### Reglas

- Un spec = una feature o decisión. Ideas exploratorias van con estado `Exploración` y no se implementan hasta convertirse en spec formal.
- Los criterios de aceptación deben ser verificables (comportamiento observable, no "funciona bien").
- Cambios triviales (typos, estilos puntuales, bugs de una línea) no requieren spec.
- Specs, comentarios y documentación en español.
- Revisar `context/plan_seguridad.md` cuando un spec toque autenticación, sockets o datos de usuario.

### Estados válidos

`Exploración` · `Borrador` · `Aprobado` · `En progreso` · `Implementado` · `Descartado`
