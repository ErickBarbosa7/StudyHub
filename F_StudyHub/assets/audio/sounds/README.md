# Sonidos elegibles (spec 004)

Cada carpeta corresponde a un evento. La app muestra en Configuración **todos los archivos de audio** que haya en la carpeta del evento; no hace falta tocar código para añadir uno, solo volver a compilar.

| Carpeta | Cuándo suena |
|---------|--------------|
| `focus_end/` | Termina una fase de estudio (el Pomodoro llega a 0) |
| `break_end/` | Termina un descanso |
| `task_new/` | Alguien añade una tarea |
| `chat_message/` | Llega un mensaje nuevo al chat |

## Formato

- `.mp3` u `.ogg`; corto (idealmente ≤ 3 s) y ligero (≤ 40 KB).
- Nombre del archivo en minúsculas, sin espacios ni acentos, con guiones bajos: `campana_suave.mp3`. En la app se muestra como **"Campana suave"**.
- Normaliza el volumen para que todos suenen parecido.

## Licencias

Usa solo sonidos con licencia que permita usarlos en la app (CC0 o licencia del sitio que lo permita, p. ej. Pixabay o Kenney). Anota cada archivo en [`LICENSES.md`](LICENSES.md).

Los sonidos actuales (`assets/audio/focus_end.mp3`, `break_end.mp3`, `task_notification.mp3`) siguen siendo los predeterminados; no hace falta copiarlos aquí.

Este README y `LICENSES.md` no se empaquetan en la app (en `pubspec.yaml` solo se declaran las subcarpetas).
