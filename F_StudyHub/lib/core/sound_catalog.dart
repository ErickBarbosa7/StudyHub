import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show FutureProvider;

/// Eventos que suenan (spec 004). Cada uno tiene su carpeta en
/// `assets/audio/sounds/<folder>/` y un sonido predeterminado.
enum SoundEvent {
  focusEnd('focus_end', 'Fin de enfoque', 'audio/focus_end.mp3'),
  breakEnd('break_end', 'Fin de descanso', 'audio/break_end.mp3'),
  taskNew('task_new', 'Tarea nueva', 'audio/task_notification.mp3'),
  chatMessage('chat_message', 'Mensaje nuevo', 'audio/task_notification.mp3');

  const SoundEvent(this.folder, this.label, this.defaultAsset);

  final String folder;
  final String label;

  /// Ruta para `AssetSource` (relativa a `assets/`).
  final String defaultAsset;
}

/// Un sonido elegible.
class SoundOption {
  const SoundOption({required this.asset, required this.name});

  /// Ruta para `AssetSource` (relativa a `assets/`).
  final String asset;
  final String name;
}

const Set<String> _kAudioExtensions = {'.mp3', '.ogg', '.wav', '.m4a'};

/// `campana_suave.mp3` -> "Campana suave".
String soundNameFromFile(String path) {
  final file = path.split('/').last;
  final dot = file.lastIndexOf('.');
  final base = (dot > 0 ? file.substring(0, dot) : file)
      .replaceAll(RegExp(r'[_\-]+'), ' ')
      .trim();
  if (base.isEmpty) return file;
  return base[0].toUpperCase() + base.substring(1);
}

/// Arma el catálogo a partir de la lista de assets: el predeterminado primero
/// y después los archivos de audio de la carpeta del evento, por nombre.
Map<SoundEvent, List<SoundOption>> buildSoundCatalog(Iterable<String> assets) {
  return {
    for (final event in SoundEvent.values)
      event: [
        SoundOption(asset: event.defaultAsset, name: 'Predeterminado'),
        ...(assets
                .where((a) => a.startsWith('assets/audio/sounds/${event.folder}/'))
                .where((a) => _kAudioExtensions.any(a.toLowerCase().endsWith))
                .toList()
              ..sort())
            .map((a) => SoundOption(
                  asset: a.substring('assets/'.length),
                  name: soundNameFromFile(a),
                )),
      ],
  };
}

/// Catálogo leído del `AssetManifest`: añadir un sonido es copiar el archivo
/// en su carpeta y recompilar (ver `assets/audio/sounds/README.md`).
final soundCatalogProvider = FutureProvider<Map<SoundEvent, List<SoundOption>>>((ref) async {
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  return buildSoundCatalog(manifest.listAssets());
});
