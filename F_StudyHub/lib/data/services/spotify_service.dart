import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants.dart';
import 'url_cleaner.dart';

const Duration _requestTimeout = Duration(seconds: 8);
const String _kAuthorizeUrl = 'https://accounts.spotify.com/authorize';
const String _kTokenUrl = 'https://accounts.spotify.com/api/token';
const String _kApiBase = 'https://api.spotify.com/v1';
const String _kScopes =
    'user-read-currently-playing user-read-playback-state user-modify-playback-state';

const String _kAccessPref = 'spotify_access_token';
const String _kRefreshPref = 'spotify_refresh_token';
const String _kExpiresPref = 'spotify_expires_at';
const String _kVerifierPref = 'spotify_pkce_verifier';
const String _kStatePref = 'spotify_pkce_state';

/// Lo que suena ahora en la cuenta de Spotify del usuario.
@immutable
class NowPlaying {
  const NowPlaying({
    required this.title,
    required this.artist,
    required this.isPlaying,
    this.imageUrl,
    this.appUri,
    this.webUrl,
  });

  final String title;
  final String artist;
  final bool isPlaying;
  final String? imageUrl;

  /// `spotify:track:<id>`: abre la app si está instalada.
  final String? appUri;

  /// `https://open.spotify.com/...`: respaldo si la app no está.
  final String? webUrl;

  NowPlaying copyWith({bool? isPlaying}) => NowPlaying(
        title: title,
        artist: artist,
        isPlaying: isPlaying ?? this.isPlaying,
        imageUrl: imageUrl,
        appUri: appUri,
        webUrl: webUrl,
      );

  static NowPlaying? fromJson(Map<String, dynamic> json) {
    final item = json['item'];
    if (item is! Map<String, dynamic>) return null;

    String artist = '';
    List<dynamic> images = const [];
    if (item['type'] == 'episode') {
      final show = item['show'];
      artist = show is Map ? (show['name'] as String? ?? '') : '';
      images = item['images'] as List<dynamic>? ?? const [];
    } else {
      final artists = item['artists'] as List<dynamic>? ?? const [];
      artist = artists
          .map((a) => (a as Map<String, dynamic>)['name'] as String? ?? '')
          .where((n) => n.isNotEmpty)
          .join(', ');
      final album = item['album'];
      images = album is Map ? (album['images'] as List<dynamic>? ?? const []) : const [];
    }

    // Spotify ordena las imágenes de mayor a menor: la última es la más ligera.
    final String? imageUrl = images.isEmpty
        ? null
        : (images.last as Map<String, dynamic>)['url'] as String?;
    final externalUrls = item['external_urls'];

    return NowPlaying(
      title: item['name'] as String? ?? '',
      artist: artist,
      isPlaying: json['is_playing'] == true,
      imageUrl: imageUrl,
      appUri: item['uri'] as String?,
      webUrl: externalUrls is Map ? externalUrls['spotify'] as String? : null,
    );
  }
}

/// Error de Spotify ya traducido para mostrar al usuario.
class SpotifyException implements Exception {
  const SpotifyException(this.message, {this.disconnect = false});

  final String message;

  /// true si los tokens dejaron de valer y hay que volver a conectar.
  final bool disconnect;

  @override
  String toString() => message;
}

/// Conexión con la Web API de Spotify mediante Authorization Code + PKCE,
/// sin backend (spec 002, v2). Solo disponible en web.
class SpotifyService {
  SpotifyService._();

  static final SpotifyService instance = SpotifyService._();

  String? _accessToken;
  String? _refreshToken;
  DateTime? _expiresAt;
  bool _loaded = false;

  /// El flujo de redirección solo está implementado para Flutter web.
  bool get isSupported =>
      debugSupportedOverride ?? (kIsWeb && kSpotifyClientId.isNotEmpty);

  /// Permite probar los estados conectados fuera de web.
  @visibleForTesting
  static bool? debugSupportedOverride;

  Future<bool> isConnected() async {
    await _load();
    return _refreshToken != null;
  }

  /// Redirige al permiso de Spotify. Al volver, [handleRedirectIfAny] completa.
  Future<void> connect() async {
    final verifier = _randomString(64);
    final state = _randomString(16);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kVerifierPref, verifier);
    await prefs.setString(_kStatePref, state);

    final challenge = base64Url
        .encode(sha256.convert(utf8.encode(verifier)).bytes)
        .replaceAll('=', '');
    final uri = Uri.parse(_kAuthorizeUrl).replace(queryParameters: {
      'client_id': kSpotifyClientId,
      'response_type': 'code',
      'redirect_uri': _redirectUri,
      'code_challenge_method': 'S256',
      'code_challenge': challenge,
      'scope': _kScopes,
      'state': state,
    });
    await launchUrl(uri, webOnlyWindowName: '_self');
  }

  /// Si la URL actual es la vuelta de Spotify (`?code=` / `?error=`), canjea el
  /// código por tokens y limpia la URL. Se llama una vez al arrancar la app.
  Future<void> handleRedirectIfAny() async {
    if (!isSupported) return;
    final params = Uri.base.queryParameters;
    final code = params['code'];
    final returnedState = params['state'];
    if (returnedState == null || (code == null && params['error'] == null)) {
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final expectedState = prefs.getString(_kStatePref);
    final verifier = prefs.getString(_kVerifierPref);
    await prefs.remove(_kStatePref);
    await prefs.remove(_kVerifierPref);
    clearQueryFromUrl();

    if (code == null || verifier == null || returnedState != expectedState) {
      debugPrint('[spotify] Vuelta de OAuth inválida o cancelada');
      return;
    }

    final response = await http.post(
      Uri.parse(_kTokenUrl),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {
        'grant_type': 'authorization_code',
        'code': code,
        'redirect_uri': _redirectUri,
        'client_id': kSpotifyClientId,
        'code_verifier': verifier,
      },
    ).timeout(_requestTimeout);

    if (response.statusCode != 200) {
      debugPrint('[spotify] Canje de código falló: ${response.statusCode} ${response.body}');
      return;
    }
    await _saveTokens(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<void> disconnect() async {
    _accessToken = null;
    _refreshToken = null;
    _expiresAt = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kAccessPref);
    await prefs.remove(_kRefreshPref);
    await prefs.remove(_kExpiresPref);
  }

  /// Canción actual, o `null` si no suena nada.
  Future<NowPlaying?> fetchNowPlaying() async {
    final response = await _send(
      'GET',
      '/me/player/currently-playing?additional_types=track,episode',
    );
    if (response.statusCode == 204 || response.body.isEmpty) return null;
    return NowPlaying.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<void> play() => _control('PUT', '/me/player/play');
  Future<void> pause() => _control('PUT', '/me/player/pause');
  Future<void> next() => _control('POST', '/me/player/next');
  Future<void> previous() => _control('POST', '/me/player/previous');

  Future<void> _control(String method, String path) async {
    await _send(method, path);
  }

  Future<http.Response> _send(String method, String path) async {
    final token = await _validAccessToken();
    final request = http.Request(method, Uri.parse('$_kApiBase$path'))
      ..headers['Authorization'] = 'Bearer $token';
    final response = await http.Response.fromStream(
      await request.send().timeout(_requestTimeout),
    );

    switch (response.statusCode) {
      case 200 || 202 || 204:
        return response;
      case 401:
        await disconnect();
        throw const SpotifyException(
          'Tu sesión de Spotify expiró. Vuelve a conectar.',
          disconnect: true,
        );
      case 403:
        // Modo desarrollo: usuario no añadido en el dashboard, o cuenta sin
        // Premium al usar controles.
        final body = response.body.toLowerCase();
        if (body.contains('not registered') || body.contains('developer')) {
          await disconnect();
          throw const SpotifyException(
            'Tu cuenta de Spotify no está autorizada para esta app. Pide que te añadan.',
            disconnect: true,
          );
        }
        throw const SpotifyException('Los controles necesitan Spotify Premium.');
      case 404:
        throw const SpotifyException(
          'Abre Spotify en algún dispositivo para poder controlarlo.',
        );
      case 429:
        throw const SpotifyException('Spotify pidió esperar un momento.');
      default:
        throw SpotifyException('Spotify respondió ${response.statusCode}.');
    }
  }

  Future<String> _validAccessToken() async {
    await _load();
    if (_refreshToken == null) {
      throw const SpotifyException('Spotify no está conectado.', disconnect: true);
    }
    final expiresAt = _expiresAt;
    if (_accessToken != null &&
        expiresAt != null &&
        DateTime.now().add(const Duration(minutes: 1)).isBefore(expiresAt)) {
      return _accessToken!;
    }

    final response = await http.post(
      Uri.parse(_kTokenUrl),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {
        'grant_type': 'refresh_token',
        'refresh_token': _refreshToken!,
        'client_id': kSpotifyClientId,
      },
    ).timeout(_requestTimeout);

    if (response.statusCode != 200) {
      await disconnect();
      throw const SpotifyException(
        'Tu sesión de Spotify expiró. Vuelve a conectar.',
        disconnect: true,
      );
    }
    await _saveTokens(jsonDecode(response.body) as Map<String, dynamic>);
    return _accessToken!;
  }

  Future<void> _load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    _accessToken = prefs.getString(_kAccessPref);
    _refreshToken = prefs.getString(_kRefreshPref);
    final expires = prefs.getInt(_kExpiresPref);
    _expiresAt = expires == null ? null : DateTime.fromMillisecondsSinceEpoch(expires);
    _loaded = true;
  }

  Future<void> _saveTokens(Map<String, dynamic> json) async {
    _accessToken = json['access_token'] as String;
    // Spotify puede no devolver un refresh token nuevo: se conserva el anterior.
    _refreshToken = json['refresh_token'] as String? ?? _refreshToken;
    final seconds = (json['expires_in'] as num?)?.toInt() ?? 3600;
    _expiresAt = DateTime.now().add(Duration(seconds: seconds));
    _loaded = true;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kAccessPref, _accessToken!);
    if (_refreshToken != null) await prefs.setString(_kRefreshPref, _refreshToken!);
    await prefs.setInt(_kExpiresPref, _expiresAt!.millisecondsSinceEpoch);
  }

  /// Debe coincidir exactamente con una Redirect URI del dashboard.
  static String get _redirectUri {
    final base = Uri.base;
    return Uri(
      scheme: base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
      path: '/',
    ).toString();
  }

  static String _randomString(int length) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final random = Random.secure();
    return List.generate(length, (_) => chars[random.nextInt(chars.length)]).join();
  }
}
