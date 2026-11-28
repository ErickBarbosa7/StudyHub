import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants.dart';

const Duration _requestTimeout = Duration(seconds: 8);
const String _kAccessTokenPref = 'auth_access_token';
const String _kRefreshTokenPref = 'auth_refresh_token';
const String _kUserIdPref = 'auth_user_id';

/// Margen antes de la expiración en el que el access token ya se renueva.
const Duration _refreshMargin = Duration(minutes: 1);

/// Identidad emitida por el servidor (spec 001, Fase A).
///
/// Al primer uso pide una identidad de invitado (`POST /api/auth/guest`) y la
/// guarda; después renueva el access token con el refresh token. Si el refresh
/// token deja de valer, crea un invitado nuevo.
class AuthService {
  AuthService._();

  static final AuthService instance = AuthService._();

  String? _accessToken;
  String? _refreshToken;
  String? _userId;
  bool _loaded = false;
  Future<void>? _inFlight;

  /// Id del usuario verificado por el servidor, o `null` si aún no hay sesión.
  String? get userId => _userId;

  /// Último access token conocido, sin renovar (uso síncrono, p. ej. sockets).
  String? get currentAccessToken => _accessToken;

  /// Devuelve un access token vigente, renovándolo o creando invitado si hace falta.
  Future<String> getValidAccessToken() async {
    await _loadFromPrefs();
    if (_accessToken != null && !_isExpiringSoon(_accessToken!)) {
      return _accessToken!;
    }
    // Evita varias peticiones simultáneas de renovación.
    _inFlight ??= _renew().whenComplete(() => _inFlight = null);
    await _inFlight;
    return _accessToken!;
  }

  /// Garantiza que haya identidad y devuelve el userId.
  Future<String> ensureUserId() async {
    await getValidAccessToken();
    return _userId!;
  }

  /// Fuerza una renovación (p. ej. tras un 401 o un `unauthorized` del socket).
  Future<String> forceRefresh() async {
    await _loadFromPrefs();
    _accessToken = null;
    _inFlight ??= _renew().whenComplete(() => _inFlight = null);
    await _inFlight;
    return _accessToken!;
  }

  Future<void> _loadFromPrefs() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    _accessToken = prefs.getString(_kAccessTokenPref);
    _refreshToken = prefs.getString(_kRefreshTokenPref);
    _userId = prefs.getString(_kUserIdPref);
    _loaded = true;
  }

  Future<void> _renew() async {
    if (_refreshToken != null) {
      try {
        await _requestSession('/api/auth/refresh', {'refreshToken': _refreshToken});
        return;
      } on _UnauthorizedException {
        debugPrint('[auth] Refresh token inválido; se crea un invitado nuevo');
      }
    }
    await _requestSession('/api/auth/guest', const {});
  }

  Future<void> _requestSession(String path, Map<String, Object?> body) async {
    final response = await http
        .post(
          Uri.parse('$kApiBaseUrl$path'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(_requestTimeout);

    if (response.statusCode == 401) throw const _UnauthorizedException();
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('No se pudo iniciar la sesión (${response.statusCode})');
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    _accessToken = json['accessToken'] as String;
    _refreshToken = json['refreshToken'] as String;
    _userId = (json['user'] as Map<String, dynamic>)['id'] as String;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kAccessTokenPref, _accessToken!);
    await prefs.setString(_kRefreshTokenPref, _refreshToken!);
    await prefs.setString(_kUserIdPref, _userId!);
  }

  /// Lee `exp` del JWT (sin verificar firma: solo para saber cuándo renovar).
  static bool _isExpiringSoon(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return true;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      ) as Map<String, dynamic>;
      final exp = payload['exp'];
      if (exp is! int) return true;
      final expiresAt = DateTime.fromMillisecondsSinceEpoch(exp * 1000);
      return DateTime.now().add(_refreshMargin).isAfter(expiresAt);
    } catch (_) {
      return true;
    }
  }
}

class _UnauthorizedException implements Exception {
  const _UnauthorizedException();
}
