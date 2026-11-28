/// Reacciones rápidas permitidas, en el orden en que se muestran. El servidor
/// valida contra la misma lista (`ALLOWED_REACTIONS` en `chatHandler.ts`).
const List<String> kReactionEmojis = ['🚀', '🔥', '🍅'];

/// Cita del mensaje al que se responde (spec 003). Es una copia guardada por
/// el servidor: se ve aunque el original no esté en el historial cargado.
class ReplyRef {
  const ReplyRef({required this.messageId, required this.senderName, required this.text});

  static ReplyRef? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['messageId'];
    final name = raw['senderName'];
    final text = raw['text'];
    if (id is! String || name is! String || text is! String) return null;
    return ReplyRef(messageId: id, senderName: name, text: text);
  }

  final String messageId;
  final String senderName;
  final String text;
}

/// Vista previa de un enlace de YouTube o Spotify (spec 003), generada por el
/// servidor después de enviar el mensaje.
class LinkPreview {
  const LinkPreview({
    required this.provider,
    required this.url,
    required this.title,
    this.author,
    this.thumbnailUrl,
  });

  static LinkPreview? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final provider = raw['provider'];
    final url = raw['url'];
    final title = raw['title'];
    if (provider is! String || url is! String || title is! String) return null;
    return LinkPreview(
      provider: provider,
      url: url,
      title: title,
      author: raw['author'] as String?,
      thumbnailUrl: raw['thumbnailUrl'] as String?,
    );
  }

  /// `youtube` o `spotify`.
  final String provider;
  final String url;
  final String title;
  final String? author;
  final String? thumbnailUrl;

  bool get isSpotify => provider == 'spotify';
}

class Message {
  const Message({
    required this.id,
    required this.roomId,
    required this.senderId,
    required this.senderName,
    required this.text,
    required this.timestamp,
    this.reactions = const {},
    this.replyTo,
    this.linkPreview,
  });

  final String id;
  final String roomId;
  final String senderId;
  final String senderName;
  final String text;
  final DateTime timestamp;

  /// Emoji -> ids de quienes reaccionaron con él. Sin entradas vacías.
  final Map<String, List<String>> reactions;

  /// Mensaje al que responde, si es una respuesta.
  final ReplyRef? replyTo;

  /// Tarjeta del primer enlace de YouTube/Spotify, si ya llegó.
  final LinkPreview? linkPreview;

  factory Message.fromJson(Map<String, dynamic> json) {
    return Message(
      id: json['id'] as String,
      roomId: json['roomId'] as String,
      senderId: json['senderId'] as String,
      senderName: json['senderName'] as String,
      text: json['text'] as String,
      timestamp: (DateTime.tryParse(json['timestamp'] as String) ??
          DateTime.now()).toLocal(),
      reactions: reactionsFromJson(json['reactions']),
      replyTo: ReplyRef.fromJson(json['replyTo']),
      linkPreview: LinkPreview.fromJson(json['linkPreview']),
    );
  }

  /// Tolera servidores sin reacciones (campo ausente) y descarta emojis vacíos.
  static Map<String, List<String>> reactionsFromJson(Object? raw) {
    if (raw is! List) return const {};
    final result = <String, List<String>>{};
    for (final item in raw) {
      if (item is! Map) continue;
      final emoji = item['emoji'];
      final userIds = item['userIds'];
      if (emoji is! String || userIds is! List || userIds.isEmpty) continue;
      result[emoji] = userIds.whereType<String>().toList(growable: false);
    }
    return result;
  }

  Message copyWith({Map<String, List<String>>? reactions, LinkPreview? linkPreview}) {
    return Message(
      id: id,
      roomId: roomId,
      senderId: senderId,
      senderName: senderName,
      text: text,
      timestamp: timestamp,
      reactions: reactions ?? this.reactions,
      replyTo: replyTo,
      linkPreview: linkPreview ?? this.linkPreview,
    );
  }

  bool isOwn(String userId) => senderId == userId;
}
