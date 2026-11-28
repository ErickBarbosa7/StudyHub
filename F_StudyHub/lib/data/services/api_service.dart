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