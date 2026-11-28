import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studyhub/core/theme.dart';
import 'package:studyhub/logic/theme_provider.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('sin preferencia guardada sigue al sistema', () async {
    expect(await loadSavedPalette(), AppPalette.auto);
    expect(themeModeFor(AppPalette.auto), ThemeMode.system);
  });

  test('elegir paleta la guarda y fija el modo', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(themeProvider.notifier);

    await notifier.setPalette(AppPalette.wine);
    expect(container.read(themeProvider), AppPalette.wine);
    expect(await loadSavedPalette(), AppPalette.wine);
    expect(themeModeFor(AppPalette.wine), ThemeMode.dark);

    await notifier.toggle(isDark: true);
    expect(container.read(themeProvider), AppPalette.white);
  });

  test('migra la preferencia antigua de claro/oscuro', () async {
    SharedPreferences.setMockInitialValues({'theme_mode': 'dark'});
    expect(await loadSavedPalette(), AppPalette.black);
    SharedPreferences.setMockInitialValues({'theme_mode': 'light'});
    expect(await loadSavedPalette(), AppPalette.white);
  });

  test('arranca con la paleta guardada sin pasar por claro', () async {
    SharedPreferences.setMockInitialValues({'theme_palette': 'black'});
    final saved = await loadSavedPalette();
    final container = ProviderContainer(
      overrides: [initialPaletteProvider.overrideWithValue(saved)],
    );
    addTearDown(container.dispose);
    expect(container.read(themeProvider), AppPalette.black);
  });
}
