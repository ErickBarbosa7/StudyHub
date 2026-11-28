import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/legacy.dart'
    show StateNotifier, StateNotifierProvider;

import '../data/services/spotify_service.dart';

const Duration _kPollInterval = Duration(seconds: 15);

@immutable
class SpotifyState {
  const SpotifyState({
    this.connected = false,
    this.loading = true,
    this.nowPlaying,
    this.error,
  });

  final bool connected;
  final bool loading;
  final NowPlaying? nowPlaying;
  final String? error;

  SpotifyState copyWith({
    bool? connected,
    bool? loading,
    NowPlaying? nowPlaying,
    bool clearNowPlaying = false,
    String? error,
    bool clearError = false,
  }) =>
      SpotifyState(
        connected: connected ?? this.connected,
        loading: loading ?? this.loading,
        nowPlaying: clearNowPlaying ? null : (nowPlaying ?? this.nowPlaying),
        error: clearError ? null : (error ?? this.error),
      );
}

/// Estado de Spotify del usuario local. Consulta la canción cada 15 s solo
/// mientras la app está visible (spec 002, v2).
class SpotifyNotifier extends StateNotifier<SpotifyState>
    with WidgetsBindingObserver {
  SpotifyNotifier(this._service) : super(const SpotifyState()) {
    WidgetsBinding.instance.addObserver(this);
    unawaited(_init());
  }

  /// Estado fijo, sin consultar Spotify ni hacer polling (tests).
  @visibleForTesting
  SpotifyNotifier.fixed(super.state) : _service = SpotifyService.instance {
    WidgetsBinding.instance.addObserver(this);
  }

  final SpotifyService _service;
  Timer? _timer;
  bool _visible = true;

  Future<void> _init() async {
    final connected = await _service.isConnected();
    if (!mounted) return;
    state = state.copyWith(connected: connected, loading: false);
    if (connected) _startPolling();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    _visible = lifecycle == AppLifecycleState.resumed;
    if (_visible && state.connected) {
      _startPolling();
    } else {
      _timer?.cancel();
    }
  }

  void _startPolling() {
    _timer?.cancel();
    unawaited(refresh());
    _timer = Timer.periodic(_kPollInterval, (_) {
      if (_visible) unawaited(refresh());
    });
  }

  Future<void> refresh() async {
    try {
      final playing = await _service.fetchNowPlaying();
      if (!mounted) return;
      state = state.copyWith(
        nowPlaying: playing,
        clearNowPlaying: playing == null,
        clearError: true,
      );
    } on SpotifyException catch (e) {
      _handleError(e);
    } catch (e) {
      debugPrint('[spotify] Error consultando la canción: $e');
    }
  }

  Future<void> connect() => _service.connect();

  Future<void> disconnect() async {
    _timer?.cancel();
    await _service.disconnect();
    if (!mounted) return;
    state = const SpotifyState(loading: false);
  }

  Future<void> togglePlay() async {
    final playing = state.nowPlaying;
    if (playing == null) return;
    // Optimista: el icono cambia al instante y la consulta lo confirma.
    state = state.copyWith(nowPlaying: playing.copyWith(isPlaying: !playing.isPlaying));
    await _runControl(playing.isPlaying ? _service.pause : _service.play);
  }

  Future<void> next() => _runControl(_service.next);
  Future<void> previous() => _runControl(_service.previous);

  Future<void> _runControl(Future<void> Function() action) async {
    try {
      await action();
      // Spotify tarda un poco en reflejar el cambio.
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await refresh();
    } on SpotifyException catch (e) {
      _handleError(e);
      await refresh();
    } catch (e) {
      debugPrint('[spotify] Error en control: $e');
    }
  }

  void _handleError(SpotifyException e) {
    if (!mounted) return;
    if (e.disconnect) {
      _timer?.cancel();
      state = SpotifyState(loading: false, error: e.message);
    } else {
      state = state.copyWith(error: e.message);
    }
  }

  void clearError() => state = state.copyWith(clearError: true);

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

final spotifyProvider =
    StateNotifierProvider<SpotifyNotifier, SpotifyState>(
  (ref) => SpotifyNotifier(SpotifyService.instance),
);
