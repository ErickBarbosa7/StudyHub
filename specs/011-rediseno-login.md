# 011 — Rediseño del diálogo de iniciar sesión / crear cuenta

- **Estado:** En progreso
- **Fecha:** 2026-11-28
- **Autor:** Erick Barbosa
- **Relacionado:** specs/001, specs/005, specs/008, `F_StudyHub/lib/ui/widgets/account_dialog.dart`

## 1. Contexto y problema
En el diálogo actual, "Crear cuenta" está escondido en un enlace de texto al final, el botón de Google aparece después del formulario y la jerarquía visual es plana (solo un título y campos).

## 2. Objetivos
- Hacer visibles las dos opciones: **pestañas "Iniciar sesión | Crear cuenta"** arriba.
- Google **debajo** del botón principal, tras un separador "o" (cambio del 2026-11-28).
- Encabezado con el logo SH y un texto corto por modo.
- Los errores se muestran en un recuadro con icono y no como texto suelto.
- Funciona igual en móvil, tablet y escritorio, en modo claro y oscuro y con las paletas de spec 005.

## 3. No objetivos
- Cambiar la lógica de auth, la fusión de salas o el backend.
- Recuperar la contraseña (se hará en otro spec).

## 4. Diseño propuesto
```
┌──────────────────────────────────┐
│ [SH]  Bienvenido a StudyHub    ✕ │
│ Guarda tus salas y entra desde   │
│ cualquier dispositivo.           │
│ ┌──────────────┬───────────────┐ │
│ │Iniciar sesión│ Crear cuenta  │ │  ← pestañas
│ └──────────────┴───────────────┘ │
│ [ G  Continuar con Google      ] │
│ ───────── o con tu email ─────── │
│ (Nombre)        solo en crear    │
│ Email                            │
│ Contraseña                  👁   │
│   Mínimo 8 caracteres  (crear)   │
│ [ ⚠ error ]                      │
│ [        Entrar / Crear        ] │
│ Al continuar aceptas Términos y  │
│ Aviso de privacidad.             │
│ Puedes seguir sin cuenta.        │
└──────────────────────────────────┘
```
- Pestañas con `SegmentedButton` o un control propio con los colores del tema. Si `allowLogin` es false, se ocultan las pestañas y solo queda "Crear cuenta".
- Al cambiar de pestaña se conservan el email y la contraseña escritos y se borra el error.
- Texto de ayuda permanente bajo la contraseña en modo crear.
- Transición suave de altura (`AnimatedSize`) al mostrar u ocultar el campo nombre, respetando `reduce motion`.

## 6. Seguridad y privacidad
Sin cambios. El aviso legal se mantiene.

## 7. Criterios de aceptación
- [x] Al abrir el diálogo se ven las pestañas "Iniciar sesión" y "Crear cuenta". Al pulsar una cambia el formulario sin cerrarlo.
- [ ] El botón de Google aparece debajo del botón principal (solo en web y si hay Client ID).
- [ ] Con `allowLogin: false` no aparece la pestaña "Iniciar sesión".
- [ ] El email escrito se conserva al cambiar de pestaña.
- [x] Sin overflow a 360 px ni a 1280 px, en los dos modos (`test/account_dialog_layout_test.dart`). Modo oscuro: falta revisarlo a ojo.

## 8. Plan de tareas
- [x] Encabezado con logo y pestañas.
- [x] Reordenar: Google, separador, formulario.
- [x] Recuadro de error y texto de ayuda.
- [x] `AnimatedSize` y prueba en móvil y escritorio.

## 9. Preguntas abiertas
- Ninguna.

## 10. Registro de cambios
- 2026-11-28: creación.
- 2026-11-28: aprobado por el usuario ("lo que sea mejor para el diseño").
- 2026-11-28: se quita el logo del encabezado del diálogo (pedido del usuario). En la pantalla principal, el botón "Iniciar sesión" pasa a ser dos: "Iniciar sesión" (texto) y "Crear cuenta" (relleno), que abre directo la pestaña de registro. En pantallas estrechas se mantiene un solo icono.
- 2026-11-28: a petición del usuario, Google vuelve abajo del botón principal con separador "o". Se mantienen las pestañas.
