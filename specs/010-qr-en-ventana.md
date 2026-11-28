# 010 — QR en ventana como Configuración

- **Estado:** Borrador
- **Fecha:** 2026-11-28
- **Autor:** Erick Barbosa
- **Relacionado:** specs/004, F_StudyHub/lib/ui/widgets/qr_display.dart

## 1. Contexto y problema
`QrDisplaySheet.show` abre el QR como *bottom sheet*. Configuración usa un `Dialog` centrado en escritorio y pantalla completa en móvil. Se quiere que el QR sea consistente con Configuración.

## 2. Objetivos
- Escritorio (≥ `_kTwoPaneMinWidth`): `Dialog` centrado, con bordes de 24 px y botón de cerrar.
- Móvil: comportamiento igual al de Configuración.

## 3. No objetivos
- Cambiar el contenido del QR ni el enlace de invitación.

## 4. Diseño propuesto
- `QrDisplaySheet.show` decide entre diálogo y ruta según el ancho, con el mismo breakpoint que `showSettingsSheet`. Extraer el breakpoint a una constante compartida.
- Ventana con título "Invitar a la sala", el QR grande, el código y los botones copiar enlace y cerrar.

## 7. Criterios de aceptación
- [ ] En escritorio, el botón QR del header y el de la hoja de invitación abren un diálogo centrado que se cierra con Esc, con la X o al pulsar fuera.
- [ ] En móvil el QR sigue siendo escaneable a pantalla completa.
- [ ] Ambos usan el mismo breakpoint que Configuración.

## 8. Plan de tareas
- [ ] Constante de breakpoint compartida.
- [ ] Reescribir `QrDisplaySheet.show`.
- [ ] Probar en escritorio y móvil.

## 9. Preguntas abiertas
- En móvil, ¿pantalla completa o mantener el *bottom sheet*?

## 10. Registro de cambios
- 2026-11-28: creación.
