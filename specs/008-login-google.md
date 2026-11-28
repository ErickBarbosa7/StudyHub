# 008 — Inicio de sesión con Google

- **Estado:** En progreso
- **Fecha:** 2026-11-28
- **Autor:** Erick Barbosa
- **Relacionado:** specs/001-cuentas-opcionales-y-salas-persistentes.md

## 1. Contexto y problema
Hoy las cuentas usan email y contraseña (spec 001). Se quiere añadir "Continuar con Google".

## 2. Objetivos
- Login y registro con Google en web.
- Vincular la cuenta de Google con un usuario existente que tenga el mismo email verificado.
- Mantener la fusión de invitado a cuenta.

## 3. No objetivos
- Otros proveedores (Apple, GitHub).
- Acceso a datos de Google (Drive, Calendar).

## 4. Diseño propuesto

### Pasos de configuración (Google Cloud)
1. Entrar en console.cloud.google.com y crear un proyecto "StudyHub".
2. Ir a APIs y servicios › Pantalla de consentimiento OAuth. Elegir tipo Externo, poner el nombre de la app, el email de soporte y los scopes `openid`, `email` y `profile`. Agregar usuarios de prueba mientras esté en modo testing.
3. Ir a Credenciales › Crear ID de cliente OAuth › Aplicación web.
   - Orígenes JS autorizados: `https://<sitio>.netlify.app` y `http://localhost:<puerto>`.
4. Copiar el **Client ID**. El Client Secret no hace falta para el flujo con ID token.
5. Variables: `GOOGLE_CLIENT_ID` en Render. En Flutter se pasa por `--dart-define=GOOGLE_CLIENT_ID=...` o por `web/index.html` con `<meta name="google-signin-client_id">`.

### 4.1 Backend
- Dependencia `google-auth-library`.
- `POST /api/auth/google { idToken, mergeToken? }`:
  1. `verifyIdToken({ idToken, audience: GOOGLE_CLIENT_ID })`.
  2. Exigir `email_verified`.
  3. Buscar el usuario por `googleSub`. Si no existe, buscar por email y vincularlo. Si tampoco existe, crearlo.
  4. Emitir el JWT propio, igual que `/login`.
- Aplicar rate limit (reusar `loginLimiter`).

### 4.2 Frontend
- Paquete `google_sign_in` (≥ 7, con soporte web vía GIS). En web el botón se renderiza con `renderButton`.
- Obtener el `idToken`, enviarlo al backend y guardar la sesión como en el login normal.

### 4.3 Modelo de datos
- `User.googleSub?: string` (índice único sparse).
- `passwordHash` pasa a ser opcional para las cuentas solo de Google.

## 6. Seguridad y privacidad
- El ID token siempre se verifica en el servidor (firma, `aud`, `iss`, `exp`). Nunca se confía en el email que mande el cliente.
- Solo se vincula por email si `email_verified` es true.
- Revisar `context/plan_seguridad.md`.

## 7. Criterios de aceptación
- [ ] Al pulsar "Continuar con Google" con una cuenta nueva, se crea el usuario y el usuario entra.
- [ ] Un email ya registrado con contraseña se vincula y conserva sus salas.
- [ ] Un `idToken` alterado o con otro `aud` devuelve 401.
- [ ] Un invitado que entra con Google conserva sus salas (merge).

## 8. Plan de tareas
- [x] Configurar Google Cloud (pasos de arriba).
- [x] Modelo y endpoint backend (`src/auth/google.ts`, `googleLogin`). Probado a mano: token inválido o body vacío devuelve 401. El repo no tiene suite de tests.
- [x] Botón y flujo en Flutter (`google_sign_in_button*.dart`, `AuthService.loginWithGoogle`).
- [ ] Variables en Render y Netlify.
- [ ] Verificar los criterios en producción.

## 9. Preguntas abiertas
- ~~¿Una cuenta solo de Google puede definir una contraseña después?~~ Resuelto: no, por ahora.

## 10. Registro de cambios
- 2026-11-28: creación.
- 2026-11-28: el botón usa `renderButton` de `google_sign_in_web` (GIS exige el botón oficial en web; no se puede usar un botón propio). El Client ID va como valor por defecto en `netlify_build.sh`, igual que Spotify.
- 2026-11-28: aprobado por el usuario; Client ID web creado; origen de producción `https://studyhub-live.netlify.app`.
