# 003 — Mejoras del chat: vista previa de enlaces, copiar y responder

- **Estado:** Implementado
- **Fecha:** 2026-11-28
- **Autor:** Erick Barbosa
- **Relacionado:** `specs/001-cuentas-opcionales-y-salas-persistentes.md` (identidad del emisor), `specs/002-integracion-spotify.md`

## 1. Contexto y problema

Hoy el chat (`F_StudyHub/lib/ui/widgets/chat_box.dart`, `B_StudyHub/src/sockets/chatHandler.ts`) solo muestra texto plano:

- Los enlaces no se distinguen ni se pueden abrir con un toque.
- No hay forma de copiar un mensaje: tocar la burbuja abre el selector de reacciones.
- No se puede responder a un mensaje concreto, así que en conversaciones con varias personas se pierde el contexto.

## 2. Objetivos

- **Vista previa de enlaces:** portada + título para YouTube y Spotify (canción, álbum, playlist, podcast).
- Enlaces clicables en cualquier mensaje.
- **Copiar mensaje:** clic derecho (escritorio) o mantener presionado (móvil) abre un menú con "Copiar".
- **Responder estilo WhatsApp:** el mensaje nuevo muestra una cita del original; tocar la cita lleva al mensaje original.

## 3. No objetivos

- Reproducir el video o la canción dentro del chat (solo portada; al tocar se abre fuera).
- Editar o borrar mensajes.
- Hilos (conversaciones anidadas): una respuesta es un mensaje normal con cita.
- Adjuntar imágenes o archivos.

## 4. Diseño propuesto

### 4.1 Interacción con la burbuja

| Gesto | Escritorio | Móvil |
|-------|-----------|-------|
| Toque / clic | Reaccionar (como hoy) | Reaccionar (como hoy) |
| Clic derecho | Menú contextual: Responder · Copiar · Reaccionar | — |
| Mantener presionado | — | Hoja inferior (bottom sheet): Responder · Copiar · Reaccionar |
| Deslizar a la derecha | — | Responder (atajo tipo WhatsApp) |
| Clic en enlace | Abre en pestaña nueva | Abre app/navegador |

- "Copiar" usa `Clipboard.setData` y muestra un snackbar "Mensaje copiado".
- Los enlaces se detectan en el cliente con una regex de `http(s)://` y se dibujan con `Text.rich` + `TapGestureRecognizer` que llama a `launchUrl` (ya existe `url_launcher` desde el spec 002).

### 4.2 Responder

- Al elegir "Responder", aparece sobre el campo de texto una barra con el nombre del autor y un fragmento del mensaje, con botón ✕ para cancelar.
- El mensaje enviado lleva `replyToId`.
- El **servidor** valida que `replyToId` exista y sea de la misma sala, y guarda una copia de la cita (`replyTo: { messageId, senderName, text }`, texto truncado a 120 caracteres). Así la cita se sigue viendo aunque el original ya no esté cargado en el historial.
- La burbuja dibuja la cita arriba (barra lateral de color + nombre + fragmento). Tocar la cita hace scroll al original si está cargado y lo resalta un momento; si no está cargado, no hace nada.

### 4.3 Vista previa de enlaces

**Se resuelve en el backend, no en la app**, por dos razones:

1. Flutter web (Netlify) no puede leer páginas de otros dominios por CORS.
2. Se calcula una sola vez por mensaje y la ven todos los miembros de la sala.

Flujo:

1. `send_message` guarda y emite el mensaje enseguida, sin esperar la vista previa (el chat no se frena).
2. Si el texto contiene un enlace soportado (se usa **el primero**), el servidor pide su oEmbed:
   - YouTube: `https://www.youtube.com/oembed?url=<url>&format=json`
   - Spotify: `https://open.spotify.com/oembed?url=<url>`
   Ninguno de los dos requiere API key.
3. Guarda `linkPreview` en el mensaje y emite `message_preview { roomId, messageId, linkPreview }`.
4. La app agrega la tarjeta bajo el texto: portada, título, autor/artista y el icono del proveedor. Al tocarla: `launchUrl` (en YouTube y Spotify abre la app si está instalada).

Solo YouTube y Spotify, por **lista blanca** de dominios. No se descargan páginas arbitrarias.

### 4.4 Modelo de datos

```ts
// Message (campos nuevos, opcionales)
replyTo?: {
  messageId: string,
  senderName: string,
  text: string            // copia truncada a 120 caracteres
},
linkPreview?: {
  provider: 'youtube' | 'spotify',
  url: string,
  title: string,
  author?: string,
  thumbnailUrl?: string
}
```

Los mensajes antiguos no tienen estos campos y se siguen viendo igual.

### 4.5 Eventos de socket

| Evento | Dirección | Cambio |
|--------|-----------|--------|
| `send_message` | cliente → servidor | acepta `replyToId?: string` |
| `new_message` | servidor → sala | incluye `replyTo?` y `linkPreview?` |
| `message_preview` | servidor → sala | **nuevo**: llega cuando la vista previa está lista |
| `get_chat_history` | — | el historial devuelve también los campos nuevos |

## 5. Alternativas consideradas

| Opción | Pros | Contras | Decisión |
|--------|------|---------|----------|
| oEmbed en backend con lista blanca (YouTube, Spotify) | Sin API keys, seguro, se calcula una vez | Solo 2 proveedores | **Elegida** |
| Previa genérica (leer `og:image` de cualquier web) en backend | Funciona con casi cualquier enlace | Riesgo SSRF (el servidor pediría URLs internas), páginas lentas o enormes | Pospuesta; spec aparte si se quiere |
| Resolver en la app | Sin carga en servidor | CORS lo impide en web; cada usuario repite la petición | Descartada |
| Portada de YouTube armada a mano (`img.youtube.com/vi/<id>/hqdefault.jpg`) | Sin petición extra | No da título | Se usa solo como respaldo si oEmbed falla |
| Cita guardada solo como `replyToId` | Menos datos | Si el original no está cargado no hay qué mostrar | Descartada |

## 6. Seguridad y privacidad

- Lista blanca estricta de hosts (`youtube.com`, `www.youtube.com`, `m.youtube.com`, `youtu.be`, `music.youtube.com`, `open.spotify.com`). La URL que se pide es siempre la del oEmbed oficial, nunca la del usuario directamente → sin SSRF.
- Timeout de 3 s y respuesta máxima de 64 KB en la petición oEmbed.
- Caché en memoria por URL (p. ej. 1 h, máx. 500 entradas) para no repetir peticiones cuando todos pegan el mismo enlace.
- Solo se aceptan `thumbnailUrl` `https` de los dominios de imágenes del proveedor (`i.ytimg.com`, `i.scdn.co`, `image-cdn-*.spotifycdn.com`).
- `replyToId` se valida contra la misma sala: no se puede citar un mensaje de otra sala.
- Los enlaces se abren con `LaunchMode.externalApplication`; solo se convierten en enlace los `http(s)`.

## 7. Criterios de aceptación

- [x] Un enlace en un mensaje se ve subrayado y abre al tocarlo.
- [x] Un enlace de YouTube muestra portada y título del video en ≤ 3 s, para todos los miembros de la sala.
- [x] Un enlace de Spotify (canción, álbum o playlist) muestra portada, título y artista.
- [x] Tocar la tarjeta abre YouTube / Spotify (app si está instalada).
- [x] Un enlace a cualquier otro sitio es clicable pero sin tarjeta, y el mensaje se envía igual de rápido.
- [x] Si oEmbed falla o tarda, el mensaje se ve normal sin tarjeta y sin errores.
- [x] Clic derecho (escritorio) y mantener presionado (móvil) abren el menú; "Copiar" deja el texto en el portapapeles.
- [x] Tocar una burbuja sigue abriendo las reacciones como hoy.
- [x] Responder muestra la barra de cita en el campo de texto; ✕ la cancela.
- [x] El mensaje enviado muestra la cita; tocarla lleva al original y lo resalta.
- [x] Un `replyToId` de otra sala o inexistente se ignora (se envía como mensaje normal).
- [x] Al recargar la página (F5), las citas y vistas previas siguen apareciendo.

## 8. Plan de tareas

Fase A — Copiar y enlaces (solo frontend)
- [x] Detectar enlaces y dibujarlos clicables en `_MessageBubble`.
- [x] Menú contextual (clic derecho) y hoja inferior (mantener presionado) con Copiar.
- [x] Tests de widget del menú y de la detección de enlaces.

Fase B — Responder
- [x] Backend: `replyToId` en `send_message`, validación y `replyTo` en `Message`.
- [x] Frontend: estado "respondiendo a" en `chat_provider`, barra sobre el campo de texto.
- [x] Cita en la burbuja y scroll + resaltado al original.
- [x] Deslizar a la derecha para responder (móvil).

Fase C — Vista previa de enlaces
- [x] Backend: `src/services/linkPreview.ts` (lista blanca, oEmbed, timeout, caché).
- [x] Guardar `linkPreview` y emitir `message_preview`.
- [x] Frontend: modelo, evento y tarjeta de vista previa.
- [x] Probar en Flutter web que las portadas cargan (CORS de imágenes); si no, servirlas a través del backend.

Fase D — Cierre
- [x] Verificar criterios de aceptación en Chrome escritorio (Android pendiente de probar en dispositivo).

## 9. Preguntas abiertas

Resueltas (2026-11-28, se aceptan las propuestas):

- Vista previa genérica para cualquier web: fuera de este spec.
- Deslizar para responder en móvil: sí, incluido en Fase B.
- Copiar: mensaje completo (copiar solo el enlace queda fuera).
- Varios enlaces: solo vista previa del primero.

## 10. Registro de cambios

- 2026-11-28: creación.
- 2026-11-28: aprobado con las propuestas por defecto.
- 2026-11-28: Fases A–C implementadas. Notas:
  - Spotify oEmbed no devuelve el artista: se lee de las meta `music:musician_description` (o `og:description` en álbumes) de la propia página de `open.spotify.com`, que está en la lista blanca; se pide solo el path, sin query, con el mismo límite de 3 s / 64 KB.
  - Las peticiones salientes usan `redirect: 'error'` para que una redirección no lleve fuera de la lista blanca.
  - Las portadas (`i.ytimg.com`, `*.spotifycdn.com`) envían `Access-Control-Allow-Origin: *`, así que Flutter web las carga directo; no hizo falta servirlas desde el backend.
  - El menú del mensaje incluye "Reaccionar" además de Responder y Copiar.
  - Saltar a un original no dibujado (lista perezosa): primero se acerca por posición estimada y luego `ensureVisible`.
- 2026-11-28: ampliación pedida por el usuario: botón **Vaciar chat** (icono de papelera en la cabecera del chat), solo visible para el dueño de la sala y con confirmación. Evento `clear_chat { roomId }`; el servidor comprueba que `hostId` sea el usuario del token, borra los mensajes y emite `chat_cleared` a la sala, que deja el chat vacío para todos.
- 2026-11-28: probado por el usuario; spec cerrado.
