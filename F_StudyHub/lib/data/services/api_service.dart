import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/constants.dart';
import '../models/room_model.dart';
import 'auth_service.dart';

const Duration _requestTimeout = Duration(seconds: 8);

class ApiService {
  const ApiService();

  /// Crea una sala cuyo dueño es la identidad del token (spec 001).
  Future<Room> createRoom({required String name}) async {
    Future<http.Response> send(String token) => http
        .post(
          Uri.parse('$kApiBaseUrl/api/rooms'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'name': name}),
        )
        .timeout(_requestTimeout);

    final auth = AuthService.instance;
    var response = await send(await auth.getValidAccessToken());
    if (response.statusCode == 401) {
      response = await send(await auth.forceRefresh());
    }

    if (response.statusCode != 201) {
      String errMsg = 'Error al crear la sala';
      try {
        final errJson = jsonDecode(response.body);
        if (errJson['error'] != null) errMsg = errJson['error'];
      } catch (_) {}
      throw Exception(errMsg);
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    return Room.fromJson(json);
  }

  Future<Map<String, String>> _authHeaders() async => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${await AuthService.instance.getValidAccessToken()}',
      };

  /// Salas propias y en las que participa la cuenta (spec 001, Fase C).
  Future<List<MyRoom>> listMyRooms() async {
    final response = await http
        .get(Uri.parse('$kApiBaseUrl/api/me/rooms'), headers: await _authHeaders())
        .timeout(_requestTimeout);
    if (response.statusCode != 200) {
      throw Exception('No se pudieron cargar tus salas');
    }
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    return (json['rooms'] as List<dynamic>)
        .map((r) => MyRoom.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  /// Renombra una sala propia (solo dueño).
  Future<Room> renameRoom(String roomId, String name) => updateRoom(roomId, name: name);

  /// Cambia nombre y/o descansos de una sala propia (solo dueño).
  Future<Room> updateRoom(
    String roomId, {
    String? name,
    int? shortBreakMinutes,
    int? longBreakMinutes,
  }) async {
    final response = await http
        .patch(
          Uri.parse('$kApiBaseUrl/api/rooms/${Uri.encodeComponent(roomId)}'),
          headers: await _authHeaders(),
          body: jsonEncode({
            'name': ?name,
            'shortBreakMinutes': ?shortBreakMinutes,
            'longBreakMinutes': ?longBreakMinutes,
          }),
        )
        .timeout(_requestTimeout);
    if (response.statusCode != 200) {
      String message = 'No se pudo cambiar el nombre';
      try {
        message = (jsonDecode(response.body) as Map<String, dynamic>)['error'] as String? ?? message;
      } catch (_) {}
      throw Exception(message);
    }
    return Room.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// Borra una sala propia. Quien esté dentro sale de ella.
  Future<void> deleteRoom(String roomId) async {
    final response = await http
        .delete(
          Uri.parse('$kApiBaseUrl/api/rooms/${Uri.encodeComponent(roomId)}'),
          headers: await _authHeaders(),
        )
        .timeout(_requestTimeout);
    if (response.statusCode != 204) {
      String message = 'No se pudo borrar la sala';
      try {
        message = (jsonDecode(response.body) as Map<String, dynamic>)['error'] as String? ?? message;
      } catch (_) {}
      throw Exception(message);
    }
  }

  Future<Room> getRoom(String roomId) async {
    final response = await http
        .get(
          Uri.parse('$kApiBaseUrl/api/rooms/${Uri.encodeComponent(roomId)}'),
        )
        .timeout(_requestTimeout);

    if (response.statusCode != 200) {
      String errMsg = 'Error al obtener la sala';
      try {
        final errJson = jsonDecode(response.body);
        if (errJson['error'] != null) errMsg = errJson['error'];
      } catch (_) {}
      throw Exception(errMsg);
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    return Room.fromJson(json);
  }
}