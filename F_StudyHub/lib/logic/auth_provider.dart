import 'dart:async';

import 'package:flutter_riverpod/legacy.dart'
    show StateNotifier, StateNotifierProvider;

import '../data/services/auth_service.dart';
import '../data/services/websocket_service.dart';
import 'socket_provider.dart';

/// Usuario de la sesión (invitado o cuenta) para la UI (spec 001, Fase B).
class AuthNotifier extends StateNotifier<AuthUser?> {
  AuthNotifier(this._service, this._socket) : super(_service.user.value) {
    _service.user.addListener(_sync);
    unawaited(_service.load());
  }

  final AuthService _service;
  final WebSocketService _socket;

  void _sync() {
    if (mounted) state = _service.user.value;
  }

  Future<void> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    // Convierte al invitado actual: mismo id, el socket sigue siendo válido.
    await _service.register(email: email, password: password, displayName: displayName);
  }

  Future<LoginResult> login({required String email, required String password}) async {
    final result = await _service.login(email: email, password: password);
    _reconnectAsNewIdentity();
    return result;
  }

  Future<LoginResult> loginWithGoogle(String idToken) async {
    final result = await _service.loginWithGoogle(idToken);
    _reconnectAsNewIdentity();
    return result;
  }

  Future<int> mergeGuest(String mergeToken) => _service.mergeGuest(mergeToken);

  Future<void> logout() async {
    await _service.logout();
    _reconnectAsNewIdentity();
  }

  /// El servidor fija la identidad del socket al conectar: con otra identidad
  /// hay que abrir un socket nuevo con el token nuevo.
  void _reconnectAsNewIdentity() => _socket.reconnectHard();

  @override
  void dispose() {
    _service.user.removeListener(_sync);
    super.dispose();
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthUser?>(
  (ref) => AuthNotifier(AuthService.instance, ref.watch(socketServiceProvider)),
);
