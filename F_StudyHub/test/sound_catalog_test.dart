import 'package:flutter_test/flutter_test.dart';
import 'package:studyhub/core/sound_catalog.dart';

void main() {
  test('nombre visible desde el archivo', () {
    expect(soundNameFromFile('assets/audio/sounds/focus_end/campana_suave.mp3'), 'Campana suave');
    expect(soundNameFromFile('lluvia-fuerte.ogg'), 'Lluvia fuerte');
  });

  test('catálogo: predeterminado primero, solo audio de la carpeta del evento', () {
    final catalog = buildSoundCatalog([
      'assets/audio/focus_end.mp3',
      'assets/audio/sounds/focus_end/.gitkeep',
      'assets/audio/sounds/focus_end/zen.mp3',
      'assets/audio/sounds/focus_end/arcade.ogg',
      'assets/audio/sounds/break_end/pajaros.mp3',
      'assets/audio/sounds/focus_end/notas.txt',
    ]);

    final focus = catalog[SoundEvent.focusEnd]!;
    expect(focus.map((o) => o.name), ['Predeterminado', 'Arcade', 'Zen']);
    expect(focus.first.asset, 'audio/focus_end.mp3');
    expect(focus[1].asset, 'audio/sounds/focus_end/arcade.ogg');

    expect(catalog[SoundEvent.breakEnd]!.map((o) => o.name), ['Predeterminado', 'Pajaros']);
    expect(catalog[SoundEvent.chatMessage]!.length, 1);
  });
}
