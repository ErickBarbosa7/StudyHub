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
const String _kUserJsonPref = 'auth_user';

/// Usuario de la sesión actual (invitado o cuenta).
@immutable
class AuthUser {
  const AuthUser({required this.id, required this.kind, this.email, this.displayName});

  factory AuthUser.fromJson(Map<String, dynamic> json) => AuthUser(
        id: json['id'] as String,
        kind: json['kind'] as String? ?? 'guest',
        email: json['email'] as String?,
        displayName: json['displayName'] as String?,
      );

  final String id;

  /// `guest` o `account`.
  final String kind;
  final String? email;
  final String? displayName;

  bool get isAccount => kind == 'account';

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        if (email != null) 'email': email,
        if (displayName != null) 'displayName': displayName,
      };
}

/// Resultado de iniciar sesión: si el invitado anterior tenía salas, el
/// servidor ofrece pasarlas a la cuenta ([mergeToken]).
@immutable
class LoginResult {
  const LoginResult({this.guestRooms = 0, this.mergeToken});

  final int guestRooms;
  final String? mergeToken;
}

/// Error de autenticación con mensaje listo para mostrar.
class AuthException implements Exception {
  const AuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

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

  /// Usuario actual; la UI lo escucha para mostrar "Iniciar sesión" o la cuenta.
  final ValueNotifier<AuthUser?> user = ValueNotifier<AuthUser?>(null);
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
    final userJson = prefs.getString(_kUserJsonPref);
    if (userJson != null) {
      user.value = AuthUser.fromJson(jsonDecode(userJson) as Map<String, dynamic>);
    } else if (_userId != null) {
      user.value = AuthUser(id: _userId!, kind: 'guest');
    }
    _loaded = true;
  }

  /// Carga la sesión guardada sin tocar la red (para pintar la UI al arrancar).
  Future<void> load() => _loadFromPrefs();

  /// Crea cuenta. Si ahora es invitado, el servidor convierte ese mismo usuario.
  Future<void> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    await _loadFromPrefs();
    await _requestSession(
      '/api/auth/register',
      {'email': email, 'password': password, 'displayName': displayName},
      bearer: _accessToken,
    );
  }

  Future<LoginResult> login({required String email, required String password}) =>
      _loginAt('/api/auth/login', {'email': email, 'password': password});

  /// Entra o crea cuenta con el ID token de Google (spec 008).
  Future<LoginResult> loginWithGoogle(String idToken) =>
      _loginAt('/api/auth/google', {'idToken': idToken});

  Future<LoginResult> _loginAt(String path, Map<String, Object?> body) async {
    await _loadFromPrefs();
    // Se envía el token de invitado para que el servidor ofrezca fusionar salas.
    String? guestToken;
    if (user.value?.isAccount != true) {
      try {
        guestToken = await getValidAccessToken();
      } catch (_) {}
    }
    final json = await _requestSession(path, body, bearer: guestToken);
    return LoginResult(
      guestRooms: (json['guestRooms'] as num?)?.toInt() ?? 0,
      mergeToken: json['mergeToken'] as String?,
    );
  }

  /// Pasa a la cuenta las salas del invitado anterior. Devuelve cuántas.
  Future<int> mergeGuest(String mergeToken) async {
    final response = await http
        .post(
          Uri.parse('$kApiBaseUrl/api/auth/merge-guest'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${await getValidAccessToken()}',
          },
          body: jsonEncode({'mergeToken': mergeToken}),
        )
        .timeout(_requestTimeout);
    if (response.statusCode != 200) {
      throw const AuthException('No se pudieron pasar las salas a tu cuenta.');
    }
    return ((jsonDecode(response.body) as Map<String, dynamic>)['merged'] as num).toInt();
  }

  /// Cierra la sesión de la cuenta y vuelve a ser invitado (identidad nueva).
  Future<void> logout() async {
    await _loadFromPrefs();
    final refresh = _refreshToken;
    if (refresh != null) {
      try {
        await http
            .post(
              Uri.parse('$kApiBaseUrl/api/auth/logout'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'refreshToken': refresh}),
            )
            .timeout(_requestTimeout);
      } catch (e) {
        debugPrint('[auth] Logout sin respuesta del servidor: $e');
      }
    }
    _accessToken = null;
    _refreshToken = null;
    await _requestSession('/api/auth/guest', const {});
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

  Future<Map<String, dynamic>> _requestSession(
    String path,
    Map<String, Object?> body, {
    String? bearer,
  }) async {
    final http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('$kApiBaseUrl$path'),
            headers: {
              'Content-Type': 'application/json',
              if (bearer != null) 'Authorization': 'Bearer $bearer',
            },
            body: jsonEncode(body),
          )
          .timeout(_requestTimeout);
    } catch (_) {
      throw const AuthException('No se pudo conectar con el servidor.');
    }

    if (response.statusCode != 200 && response.statusCode != 201) {
      String? message;
      try {
        message = (jsonDecode(response.body) as Map<String, dynamic>)['error'] as String?;
      } catch (_) {}
      if (response.statusCode == 401 && path == '/api/auth/refresh') {
        throw const _UnauthorizedException();
      }
      throw AuthException(message ?? 'Error (${response.statusCode}). Inténtalo de nuevo.');
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final newUser = AuthUser.fromJson(json['user'] as Map<String, dynamic>);
    _accessToken = json['accessToken'] as String;
    _refreshToken = json['refreshToken'] as String;
    _userId = newUser.id;
    user.value = newUser;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kAccessTokenPref, _accessToken!);
    await prefs.setString(_kRefreshTokenPref, _refreshToken!);
    await prefs.setString(_kUserIdPref, _userId!);
    await prefs.setString(_kUserJsonPref, jsonEncode(newUser.toJson()));
    return json;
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
