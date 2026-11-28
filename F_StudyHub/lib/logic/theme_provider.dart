import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart' show Provider;
import 'package:flutter_riverpod/legacy.dart'
    show StateNotifier, StateNotifierProvider;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme.dart';

const String _kPrefPalette = 'theme_palette';
// Preferencia anterior (solo claro/oscuro): se migra al leer.
const String _kPrefThemeMode = 'theme_mode';

/// Paleta guardada, leída ANTES de `runApp` para que el primer frame ya salga
/// con los colores correctos (sin destello claro). `main` lo sobrescribe en el
/// `ProviderScope`.
final initialPaletteProvider = Provider<AppPalette>((ref) => AppPalette.auto);

/// Lee la paleta guardada. Sin preferencia se sigue al sistema.
Future<AppPalette> loadSavedPalette() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_kPrefPalette);
    for (final palette in AppPalette.values) {
      if (palette.name == saved) return palette;
    }
    // Migración: quien había elegido claro u oscuro conserva su elección.
    switch (prefs.getString(_kPrefThemeMode)) {
      case 'light':
        return AppPalette.white;
      case 'dark':
        return AppPalette.black;
    }
  } catch (e) {
    debugPrint('[Theme] Error cargando preferencias: $e');
  }
  return AppPalette.auto;
}

class ThemeNotifier extends StateNotifier<AppPalette> {
  ThemeNotifier(super.initial);

  Future<void> setPalette(AppPalette palette) async {
    state = palette;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kPrefPalette, palette.name);
    } catch (e) {
      debugPrint('[Theme] Error guardando preferencia: $e');
    }
  }

  /// Alterna entre blanca y negra según el brillo que se está viendo
  /// ([isDark] es el brillo efectivo de la pantalla, no el guardado).
  Future<void> toggle({required bool isDark}) =>
      setPalette(isDark ? AppPalette.white : AppPalette.black);
}

/// Paleta elegida (spec 005): automática, blanca, negra o vino.
final themeProvider = StateNotifierProvider<ThemeNotifier, AppPalette>((ref) {
  return ThemeNotifier(ref.read(initialPaletteProvider));
});

/// Modo de Material derivado de la paleta.
ThemeMode themeModeFor(AppPalette palette) => switch (palette) {
  AppPalette.auto => ThemeMode.system,
  AppPalette.white => ThemeMode.light,
  AppPalette.black || AppPalette.wine => ThemeMode.dark,
};
