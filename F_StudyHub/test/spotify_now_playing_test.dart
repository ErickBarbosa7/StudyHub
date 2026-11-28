import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyhub/core/theme.dart';
import 'package:studyhub/data/services/spotify_service.dart';
import 'package:studyhub/logic/spotify_provider.dart';
import 'package:studyhub/ui/room/spotify_now_playing.dart';

Future<void> _pump(WidgetTester tester, SpotifyState state, {bool compact = false}) {
  return tester.pumpWidget(
    ProviderScope(
      overrides: [
        spotifyProvider.overrideWith((ref) => SpotifyNotifier.fixed(state)),
      ],
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(body: Center(child: SpotifyNowPlaying(compact: compact))),
      ),
    ),
  );
}

void main() {
  setUp(() => SpotifyService.debugSupportedOverride = true);
  tearDown(() => SpotifyService.debugSupportedOverride = null);

  testWidgets('sin conectar muestra "Conectar Spotify"', (tester) async {
    await _pump(tester, const SpotifyState(loading: false));
    expect(find.text('Conectar Spotify'), findsOneWidget);
  });

  testWidgets('conectado sin música muestra "Nada sonando"', (tester) async {
    await _pump(tester, const SpotifyState(loading: false, connected: true));
    expect(find.text('Nada sonando'), findsOneWidget);
  });

  testWidgets('sonando muestra canción, artista y controles', (tester) async {
    await _pump(
      tester,
      const SpotifyState(
        loading: false,
        connected: true,
        nowPlaying: NowPlaying(title: 'Canción', artist: 'Artista', isPlaying: true),
      ),
    );
    expect(find.text('Canción'), findsOneWidget);
    expect(find.text('Artista'), findsOneWidget);
    expect(find.byTooltip('Pausar'), findsOneWidget);
    expect(find.byTooltip('Siguiente'), findsOneWidget);
    expect(find.byTooltip('Anterior'), findsOneWidget);
  });

  testWidgets('compacto solo muestra carátula, sin texto', (tester) async {
    await _pump(
      tester,
      const SpotifyState(
        loading: false,
        connected: true,
        nowPlaying: NowPlaying(title: 'Canción', artist: 'Artista', isPlaying: false),
      ),
      compact: true,
    );
    expect(find.text('Canción'), findsNothing);
    expect(find.byTooltip('Canción — Artista'), findsOneWidget);
  });

  testWidgets('fuera de web solo ofrece abrir Spotify', (tester) async {
    SpotifyService.debugSupportedOverride = false;
    await _pump(tester, const SpotifyState(loading: false));
    expect(find.text('Abrir Spotify'), findsOneWidget);
  });
}
