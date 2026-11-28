class Room {
  const Room({
    required this.roomId,
    required this.name,
    required this.hostId,
    this.persistent = false,
    this.expireAt,
    this.shortBreakMinutes = 5,
    this.longBreakMinutes = 15,
  });

  final String roomId;
  final String name;

  /// Dueño de la sala (spec 001, Fase C).
  final String hostId;

  /// true: sala de una cuenta, no caduca. false: sala de invitado temporal.
  final bool persistent;

  /// Cuándo se borra una sala temporal si nadie la usa.
  final DateTime? expireAt;

  /// Descansos configurados por el dueño (spec 004).
  final int shortBreakMinutes;
  final int longBreakMinutes;

  factory Room.fromJson(Map<String, dynamic> json) {
    final expire = json['expireAt'] as String?;
    return Room(
      roomId: json['roomId'] as String,
      name: json['name'] as String,
      hostId: json['hostId'] as String,
      persistent: json['persistent'] as bool? ?? false,
      expireAt: expire == null ? null : DateTime.tryParse(expire),
      shortBreakMinutes: (json['shortBreakMinutes'] as num?)?.toInt() ?? 5,
      longBreakMinutes: (json['longBreakMinutes'] as num?)?.toInt() ?? 15,
    );
  }

  Map<String, dynamic> toJson() => {
        'roomId': roomId,
        'name': name,
        'hostId': hostId,
        'persistent': persistent,
        if (expireAt != null) 'expireAt': expireAt!.toIso8601String(),
        'shortBreakMinutes': shortBreakMinutes,
        'longBreakMinutes': longBreakMinutes,
      };

  Room copyWith({String? hostId, String? name, int? shortBreakMinutes, int? longBreakMinutes}) {
    return Room(
      roomId: roomId,
      name: name ?? this.name,
      hostId: hostId ?? this.hostId,
      persistent: persistent,
      expireAt: expireAt,
      shortBreakMinutes: shortBreakMinutes ?? this.shortBreakMinutes,
      longBreakMinutes: longBreakMinutes ?? this.longBreakMinutes,
    );
  }
}

/// Sala en "Mis salas" (GET /api/me/rooms).
class MyRoom {
  const MyRoom({
    required this.room,
    required this.isOwner,
    required this.memberCount,
    this.ownerName,
    this.updatedAt,
  });

  factory MyRoom.fromJson(Map<String, dynamic> json) {
    final updated = json['updatedAt'] as String?;
    return MyRoom(
      room: Room.fromJson(json),
      isOwner: json['isOwner'] as bool? ?? false,
      memberCount: (json['memberCount'] as num?)?.toInt() ?? 0,
      ownerName: json['ownerName'] as String?,
      updatedAt: updated == null ? null : DateTime.tryParse(updated),
    );
  }

  final Room room;
  final bool isOwner;
  final int memberCount;
  final String? ownerName;
  final DateTime? updatedAt;
}
