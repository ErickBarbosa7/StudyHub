import 'package:flutter_test/flutter_test.dart';
import 'package:studyhub/core/links.dart';

void main() {
  test('separa texto y enlaces', () {
    final chunks = splitLinks('mira https://youtu.be/abc y ya');
    expect(chunks.map((c) => c.text), ['mira ', 'https://youtu.be/abc', ' y ya']);
    expect(chunks[1].url.toString(), 'https://youtu.be/abc');
  });

  test('no incluye la puntuación final', () {
    expect(firstLink('Escucha https://open.spotify.com/track/1.').toString(),
        'https://open.spotify.com/track/1');
    expect(firstLink('(ver https://x.com/a)').toString(), 'https://x.com/a');
  });

  test('www. se abre con https', () {
    expect(firstLink('entra a www.google.com').toString(), 'https://www.google.com');
  });

  test('texto sin enlaces', () {
    expect(splitLinks('hola').single.isLink, isFalse);
    expect(firstLink('hola'), isNull);
  });

  test('primer enlace de varios', () {
    expect(firstLink('a https://a.com b https://b.com').toString(), 'https://a.com');
  });
}
