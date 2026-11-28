import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart' show StateNotifier, StateNotifierProvider;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/services/browser_notifications.dart';

/// Preferencias personales del dispositivo (spec 004/005). Los sonidos viven
/// en `SoundNotifier`; el tema en `ThemeNotifier`.
@immutable
class Preferences {
  const Preferences({
    this.textScale = 1.0,
    this.reduceMotion = false,
    this.browserNotifications = false,
    this.vibrate = true,
    this.timerInTabTitle = true,
    this.linkPreviews = true,
    this.shareTyping = true,
  });

  /// Tamaño del texto: 0.9, 1.0, 1.15 o 1.3.
  final double textScale;

  /// Desactiva animaciones de la app (accesibilidad).
  final bool reduceMotion;

  /// Aviso del navegador al terminar una fase (útil con la pestaña oculta).
  final bool browserNotifications;

  /// Vibrar al terminar una fase (móvil).
  final bool vibrate;

  /// Mostrar el tiempo restante en el título de la pestaña.
  final bool timerInTabTitle;

  /// Tarjetas de YouTube/Spotify en el chat.
  final bool linkPreviews;

  /// Avisar a los demás cuando escribes.
  final bool shareTyping;

  Preferences copyWith({
    double? textScale,
    bool? reduceMotion,
    bool? browserNotifications,
    bool? vibrate,
    bool? timerInTabTitle,
    bool? linkPreviews,
    bool? shareTyping,
  }) =>
      Preferences(
        textScale: textScale ?? this.textScale,
        reduceMotion: reduceMotion ?? this.reduceMotion,
        browserNotifications: browserNotifications ?? this.browserNotifications,
        vibrate: vibrate ?? this.vibrate,
        timerInTabTitle: timerInTabTitle ?? this.timerInTabTitle,
        linkPreviews: linkPreviews ?? this.linkPreviews,
        shareTyping: shareTyping ?? this.shareTyping,
      );
}

const List<double> kTextScales = [0.9, 1.0, 1.15, 1.3];

class PreferencesNotifier extends StateNotifier<Preferences> {
  PreferencesNotifier() : super(const Preferences()) {
    _load();
  }

  static const _kTextScale = 'pref_text_scale';
  static const _kReduceMotion = 'pref_reduce_motion';
  static const _kBrowserNotifications = 'pref_browser_notifications';
  static const _kVibrate = 'pref_vibrate';
  static const _kTabTitle = 'pref_timer_tab_title';
  static const _kLinkPreviews = 'pref_link_previews';
  static const _kShareTyping = 'pref_share_typing';

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final scale = p.getDouble(_kTextScale) ?? 1.0;
      if (!mounted) return;
      state = Preferences(
        textScale: kTextScales.contains(scale) ? scale : 1.0,
        reduceMotion: p.getBool(_kReduceMotion) ?? false,
        // Si el permiso se retiró desde el navegador, se apaga.
        browserNotifications:
            (p.getBool(_kBrowserNotifications) ?? false) && BrowserNotifications.isGranted,
        vibrate: p.getBool(_kVibrate) ?? true,
        timerInTabTitle: p.getBool(_kTabTitle) ?? true,
        linkPreviews: p.getBool(_kLinkPreviews) ?? true,
        shareTyping: p.getBool(_kShareTyping) ?? true,
      );
    } catch (e) {
      debugPrint('[prefs] Error cargando preferencias: $e');
    }
  }

  Future<void> _set(String key, Object value) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (value is bool) await p.setBool(key, value);
      if (value is double) await p.setDouble(key, value);
    } catch (e) {
      debugPrint('[prefs] Error guardando $key: $e');
    }
  }

  void setTextScale(double v) {
    state = state.copyWith(textScale: v);
    _set(_kTextScale, v);
  }

  void setReduceMotion(bool v) {
    state = state.copyWith(reduceMotion: v);
    _set(_kReduceMotion, v);
  }

  /// Al activar pide permiso al navegador. Devuelve false si se negó.
  Future<bool> setBrowserNotifications(bool v) async {
    if (v && !await BrowserNotifications.requestPermission()) return false;
    state = state.copyWith(browserNotifications: v);
    await _set(_kBrowserNotifications, v);
    return true;
  }

  void setVibrate(bool v) {
    state = state.copyWith(vibrate: v);
    _set(_kVibrate, v);
  }

  void setTimerInTabTitle(bool v) {
    state = state.copyWith(timerInTabTitle: v);
    _set(_kTabTitle, v);
  }

  void setLinkPreviews(bool v) {
    state = state.copyWith(linkPreviews: v);
    _set(_kLinkPreviews, v);
  }

  void setShareTyping(bool v) {
    state = state.copyWith(shareTyping: v);
    _set(_kShareTyping, v);
  }
}

final preferencesProvider = StateNotifierProvider<PreferencesNotifier, Preferences>(
  (ref) => PreferencesNotifier(),
);
