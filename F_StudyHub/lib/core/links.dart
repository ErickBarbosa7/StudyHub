/// Detección de enlaces en texto de chat (spec 003).
///
/// Solo `http(s)://` y `www.`; se excluye la puntuación final típica de una
/// frase ("mira https://x.com." no incluye el punto).
final RegExp _linkPattern = RegExp(
  r'''(?:https?://|www\.)[^\s<>"']+''',
  caseSensitive: false,
);

const String _trailingPunctuation = '.,;:!?)]}¡¿';

/// Un trozo de texto: plano o enlace.
class TextChunk {
  const TextChunk(this.text, {this.url});

  final String text;

  /// URL a abrir si el trozo es un enlace; `null` si es texto plano.
  final Uri? url;

  bool get isLink => url != null;
}

/// Parte [text] en trozos de texto plano y enlaces.
List<TextChunk> splitLinks(String text) {
  final chunks = <TextChunk>[];
  var cursor = 0;
  for (final match in _linkPattern.allMatches(text)) {
    var raw = match.group(0)!;
    while (raw.isNotEmpty && _trailingPunctuation.contains(raw[raw.length - 1])) {
      raw = raw.substring(0, raw.length - 1);
    }
    final uri = Uri.tryParse(raw.toLowerCase().startsWith('www.') ? 'https://$raw' : raw);
    if (uri == null || uri.host.isEmpty) continue;

    if (match.start > cursor) chunks.add(TextChunk(text.substring(cursor, match.start)));
    chunks.add(TextChunk(raw, url: uri));
    cursor = match.start + raw.length;
  }
  if (cursor < text.length) chunks.add(TextChunk(text.substring(cursor)));
  return chunks;
}

/// Primer enlace del texto, o `null`.
Uri? firstLink(String text) {
  for (final chunk in splitLinks(text)) {
    if (chunk.isLink) return chunk.url;
  }
  return null;
}
