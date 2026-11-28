import 'logic/preferences_provider.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'data/services/spotify_service.dart';
import 'package:flutter/services.dart';
import 'core/app_icons.dart';
import 'ui/widgets/inactivity_detector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/avatars.dart';
import 'core/theme.dart';
import 'logic/theme_provider.dart';
import 'ui/screens/create_room_screen.dart';
import 'ui/screens/home_screen.dart';

Widget _buildErrorWidget(FlutterErrorDetails errorDetails) {
  // Esta pantalla se dibuja cuando el árbol ya está roto, así que no hay
  // MaterialApp del que sacar el tema: se queda en la paleta clara.
  const c = AppColors.light;

  return Builder(
    builder: (context) {
      return Material(
        color: c.bg,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: c.studySoft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(
                    AppIcons.circleAlert,
                    color: c.study,
                    size: 40,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Algo salió mal',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: c.ink,
                        fontWeight: AppType.weightSemiBold,
                      ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Ocurrió un error inesperado. Por favor, reinicia la aplicación.',
                  textAlign: TextAlign.center,
                  style: AppType.secondaryItalic(context: context, color: c.ink),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: 200,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(
                          builder: (_) => const HomeScreen(),
                        ),
                        (route) => false,
                      );
                    },
                    icon: const Icon(AppIcons.house),
                    label: const Text('Volver al inicio'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

void main() {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      final initialPalette = await loadSavedPalette();
      // Vuelta del permiso de Spotify (?code=...): canjear antes de dibujar.
      try {
        await SpotifyService.instance.handleRedirectIfAny();
      } catch (e) {
        debugPrint('[spotify] No se pudo completar la conexión: $e');
      }
      FlutterError.onError = (details) {
        debugPrint('[FlutterError] ${details.exceptionAsString()}');
        debugPrint('${details.stack}');
      };
      ErrorWidget.builder = _buildErrorWidget;
      // Tras el primer cuadro: la primera vez que se dibuja un avatar el estilo
      // se interpreta (cientos de ms) y así no cae sobre la sala.
      WidgetsBinding.instance.addPostFrameCallback((_) => warmUpAvatars());
      runApp(
        ProviderScope(
          overrides: [
            initialPaletteProvider.overrideWithValue(initialPalette),
          ],
          child: const StudyHubApp(),
        ),
      );
    },
    (error, stackTrace) {
      debugPrint('[ZoneError] $error');
      debugPrint('$stackTrace');
    },
  );
}


class StudyHubApp extends ConsumerWidget {
  const StudyHubApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(themeProvider);
    final prefs = ref.watch(preferencesProvider);

    return InactivityDetector(
      child: MaterialApp(
        title: 'StudyHub',
        // Paleta elegida (spec 005). En automática: blanca o negra según el
        // sistema; las demás fijan su propio modo.
        theme: buildPaletteTheme(palette, Brightness.light),
        darkTheme: buildPaletteTheme(palette, Brightness.dark),
        themeMode: themeModeFor(palette),
        builder: (context, child) {
          // Iconos de la barra de estado legibles sobre el fondo del modo activo.
          final isDark = Theme.of(context).brightness == Brightness.dark;
          // Tamaño de texto y animaciones según Configuración (spec 005).
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              textScaler: TextScaler.linear(prefs.textScale),
              disableAnimations: media.disableAnimations || prefs.reduceMotion,
            ),
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: isDark
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark,
              child: child!,
            ),
          );
        },
        // No se usa `home`: es incompatible con onGenerateInitialRoutes.
        // El enlace de invitación es `/?sala=CODIGO`: Flutter lo leería como una
        // ruta desconocida. Siempre se arranca en el inicio y la pantalla lee el código.
        onGenerateInitialRoutes: (_) => [
          MaterialPageRoute(builder: (_) => const HomeScreen()),
        ],
        routes: {
          CreateRoomScreen.routeName: (_) => const CreateRoomScreen(),
        },
      ),
    );
  }
}
