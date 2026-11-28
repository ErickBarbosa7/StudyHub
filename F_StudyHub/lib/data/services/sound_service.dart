import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart'
    show StateNotifier, StateNotifierProvider;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/sound_catalog.dart';

const String _kPrefSoundEnabled = 'pomodoro_sound_enabled';
const String _kPrefVolume = 'sound_volume';
const String _kPrefChatSound = 'sound_chat_enabled';
String _prefFor(SoundEvent event) => 'sound_choice_${event.folder}';

class SoundState {
  const SoundState({
    this.isEnabled = true,
    this.volume = 1.0,
    this.chatEnabled = true,
    this.choices = const {},
  });

  final bool isEnabled;

  /// Volumen general, de 0 a 1 (spec 004).
  final double volume;

  /// Sonido al llegar un mensaje de otra persona.
  final bool chatEnabled;

  /// Sonido elegido por evento (ruta de `AssetSource`). Sin entrada: el
  /// predeterminado.
  final Map<SoundEvent, String> choices;

  String assetFor(SoundEvent event) => choices[event] ?? event.defaultAsset;

  SoundState copyWith({
    bool? isEnabled,
    double? volume,
    bool? chatEnabled,
    Map<SoundEvent, String>? choices,
  }) {
    return SoundState(
      isEnabled: isEnabled ?? this.isEnabled,
      volume: volume ?? this.volume,
      chatEnabled: chatEnabled ?? this.chatEnabled,
      choices: choices ?? this.choices,
    );
  }
}

class SoundNotifier extends StateNotifier<SoundState> {
  SoundNotifier() : super(const SoundState()) {
    _init();
    _configureAudioContext();
  }

  // Un reproductor por tipo de sonido: un aviso de tarea no corta la campana
  // del Pomodoro (antes compartían uno y se pisaban).
  // Perezosos: no se crean hasta el primer sonido.
  late final AudioPlayer _alarmPlayer = AudioPlayer();
  late final AudioPlayer _cuePlayer = AudioPlayer();
  bool _playersCreated = false;

  bool _unlocked = false;
  Future<void>? _unlocking;

  Future<void> _configureAudioContext() async {
    if (kIsWeb) return;
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android) {
        final audioContext = AudioContext(
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playback,
            options: const {AVAudioSessionOptions.mixWithOthers},
          ),
          android: const AudioContextAndroid(
            isSpeakerphoneOn: false,
            stayAwake: false,
            contentType: AndroidContentType.music,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.none,
          ),
        );
        await AudioPlayer.global.setAudioContext(audioContext);
      }
    } catch (e) {
      debugPrint('[SoundNotifier] Error configurando AudioContext: $e');
    }
  }

  Future<void> _init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = SoundState(
        isEnabled: prefs.getBool(_kPrefSoundEnabled) ?? true,
        volume: (prefs.getDouble(_kPrefVolume) ?? 1.0).clamp(0.0, 1.0),
        chatEnabled: prefs.getBool(_kPrefChatSound) ?? true,
        choices: {
          for (final event in SoundEvent.values)
            if (prefs.getString(_prefFor(event)) case final asset?) event: asset,
        },
      );
    } catch (e) {
      debugPrint('[SoundNotifier] Error cargando preferencias de sonido: $e');
    }
  }

  /// Los navegadores (sobre todo Safari e iOS) solo dejan sonar el audio si
  /// antes hubo un gesto del usuario. Se llama en cada toque de la app (ver
  /// InactivityDetector): así también suena para quien nunca pulsó "Iniciar"
  /// porque otra persona de la sala arrancó el reloj. Es barato cuando ya
  /// está desbloqueado, y si falla se reintenta en el siguiente toque.
  Future<void> unlock() {
    if (_unlocked) return Future.value();
    return _unlocking ??= _doUnlock().whenComplete(() => _unlocking = null);
  }

  Future<void> _doUnlock() async {
    try {
      await _configureAudioContext();
      _playersCreated = true;
      for (final (player, asset) in [
        (_alarmPlayer, state.assetFor(SoundEvent.focusEnd)),
        (_cuePlayer, state.assetFor(SoundEvent.taskNew)),
      ]) {
        await player.setReleaseMode(ReleaseMode.stop);
        await player.setVolume(0);
        await player.play(AssetSource(asset));
        await Future<void>.delayed(const Duration(milliseconds: 80));
        await player.stop();
        await player.setVolume(1.0);
      }
      _unlocked = true;
    } catch (e) {
      debugPrint('[SoundNotifier] Error desbloqueando audio: $e');
    }
  }

  Future<void> toggleSound() async {
    final nextState = !state.isEnabled;
    state = state.copyWith(isEnabled: nextState);
    await _save((prefs) => prefs.setBool(_kPrefSoundEnabled, nextState));
    // Al activarlo suena un aviso corto, para confirmar que se oye.
    if (nextState) {
      await unlock();
      await _play(_cuePlayer, state.assetFor(SoundEvent.taskNew));
    }
  }

  Future<void> setVolume(double volume) async {
    final value = volume.clamp(0.0, 1.0);
    state = state.copyWith(volume: value);
    await _save((prefs) => prefs.setDouble(_kPrefVolume, value));
  }

  Future<void> setChatEnabled(bool enabled) async {
    state = state.copyWith(chatEnabled: enabled);
    await _save((prefs) => prefs.setBool(_kPrefChatSound, enabled));
  }

  /// Elige el sonido de [event]. Con el predeterminado se borra la preferencia.
  Future<void> choose(SoundEvent event, String asset) async {
    final choices = {...state.choices};
    if (asset == event.defaultAsset) {
      choices.remove(event);
    } else {
      choices[event] = asset;
    }
    state = state.copyWith(choices: choices);
    await _save((prefs) => asset == event.defaultAsset
        ? prefs.remove(_prefFor(event))
        : prefs.setString(_prefFor(event), asset));
  }

  /// Vista previa en Configuración: suena aunque el sonido esté silenciado.
  Future<void> preview(String asset) async {
    await unlock();
    await _play(_cuePlayer, asset);
  }

  /// Fin de una fase del Pomodoro: sonido elegido para estudio o descanso.
  Future<void> playPomodoroFinishedSound({bool focusFinished = true}) async {
    if (!state.isEnabled) return;
    await _play(
      _alarmPlayer,
      state.assetFor(focusFinished ? SoundEvent.focusEnd : SoundEvent.breakEnd),
    );
  }

  Future<void> playTaskNotificationSound() async {
    if (!state.isEnabled) return;
    await _play(_cuePlayer, state.assetFor(SoundEvent.taskNew));
  }

  /// Mensaje nuevo de otra persona en el chat.
  Future<void> playChatMessageSound() async {
    if (!state.isEnabled || !state.chatEnabled) return;
    await _play(_cuePlayer, state.assetFor(SoundEvent.chatMessage));
  }

  Future<void> _save(Future<Object?> Function(SharedPreferences) write) async {
    try {
      await write(await SharedPreferences.getInstance());
    } catch (e) {
      debugPrint('[SoundNotifier] Error guardando preferencia de sonido: $e');
    }
  }

  Future<void> _play(AudioPlayer player, String asset) async {
    _playersCreated = true;
    final volume = state.volume;
    try {
      await player.stop();
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setVolume(volume);
      await player.play(AssetSource(asset), volume: volume);
    } catch (e) {
      debugPrint('[SoundNotifier] Error al reproducir $asset: $e');
      // Un reintento tras volver a desbloquear (p. ej. si el navegador
      // había suspendido el audio).
      try {
        _unlocked = false;
        await unlock();
        await player.play(AssetSource(asset), volume: volume);
      } catch (e2) {
        debugPrint('[SoundNotifier] Reintento fallido para $asset: $e2');
      }
    }
  }

  @override
  void dispose() {
    if (_playersCreated) {
      _alarmPlayer.dispose();
      _cuePlayer.dispose();
    }
    super.dispose();
  }
}

// StateNotifierProvider ya llama a dispose() del notificador al cerrarse.
final soundProvider = StateNotifierProvider<SoundNotifier, SoundState>(
  (ref) => SoundNotifier(),
);
