import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_icons.dart';
import '../../core/theme.dart';
import '../../data/services/spotify_service.dart';
import '../../logic/spotify_provider.dart';
import '../widgets/custom_snackbar.dart';

/// Verde de marca de Spotify, para que el widget se reconozca de un vistazo.
const Color _kSpotifyGreen = Color(0xFF1DB954);

final Uri _kSpotifyAppUri = Uri.parse('spotify:');
final Uri _kSpotifyWebUri = Uri.parse('https://open.spotify.com');

/// Abre [appUri] en la app de Spotify; si no está instalada, [webUri].
Future<void> openInSpotify({String? appUri, String? webUrl}) async {
  final app = appUri != null ? Uri.parse(appUri) : _kSpotifyAppUri;
  final web = webUrl != null ? Uri.parse(webUrl) : _kSpotifyWebUri;
  bool opened = false;
  try {
    opened = await launchUrl(app, mode: LaunchMode.externalApplication);
  } catch (_) {
    opened = false;
  }
  if (!opened) await launchUrl(web, mode: LaunchMode.externalApplication);
}

/// Widget de Spotify del encabezado de la sala (spec 002, v2): conectar,
/// canción actual y controles. Con [compact] solo muestra la carátula; con
/// [maxWidth] se compacta solo si no cabe la versión completa.
class SpotifyNowPlaying extends ConsumerWidget {
  const SpotifyNowPlaying({
    super.key,
    bool compact = false,
    this.maxWidth = double.infinity,
  }) : _forceCompact = compact;

  final bool _forceCompact;
  final double maxWidth;

  /// Ancho mínimo para "Conectar Spotify" / "Nada sonando" con texto.
  static const double _labelMinWidth = 190;

  /// Ancho mínimo para carátula + título + controles.
  static const double _playerMinWidth = 300;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<SpotifyState>(spotifyProvider, (prev, next) {
      final error = next.error;
      if (error != null && error != prev?.error) {
        showCustomNotification(
          context,
          title: error,
          icon: AppIcons.circleAlert,
          iconColor: context.colors.error,
        );
        ref.read(spotifyProvider.notifier).clearError();
      }
    });

    final state = ref.watch(spotifyProvider);
    final notifier = ref.read(spotifyProvider.notifier);
    final supported = SpotifyService.instance.isSupported;

    if (state.loading) return const SizedBox.shrink();

    final bool compact = _forceCompact || maxWidth < _labelMinWidth;

    // Fuera de web (app móvil) no hay OAuth: solo acceso directo (nivel 0).
    if (!supported || !state.connected) {
      return _Pill(
        tooltip: supported ? 'Conectar tu cuenta de Spotify' : 'Abrir Spotify',
        onTap: supported ? notifier.connect : () => openInSpotify(),
        padding: compact ? const EdgeInsets.all(8) : _Pill.defaultPadding,
        children: [
          const _SpotifyMark(),
          if (!compact) ...[
            const SizedBox(width: 8),
            Flexible(child: _Label(supported ? 'Conectar Spotify' : 'Abrir Spotify')),
          ],
        ],
      );
    }

    final playing = state.nowPlaying;
    if (playing == null) {
      return _Pill(
        tooltip: 'Abrir Spotify',
        onTap: () => openInSpotify(),
        onSecondary: () => _showMenu(context, notifier),
        padding: compact ? const EdgeInsets.all(8) : _Pill.defaultPadding,
        children: [
          const _SpotifyMark(),
          if (!compact) ...[
            const SizedBox(width: 8),
            const Flexible(child: _Label('Nada sonando', muted: true)),
          ],
        ],
      );
    }

    final cover = _Cover(url: playing.imageUrl, size: compact ? 32 : 36);
    final open = () => openInSpotify(appUri: playing.appUri, webUrl: playing.webUrl);

    if (_forceCompact || maxWidth < _playerMinWidth) {
      return Tooltip(
        message: '${playing.title} — ${playing.artist}',
        child: _Pill(
          onTap: open,
          onSecondary: () => _showMenu(context, notifier),
          padding: const EdgeInsets.all(4),
          children: [cover],
        ),
      );
    }

    return _Pill(
      onSecondary: () => _showMenu(context, notifier),
      padding: const EdgeInsets.fromLTRB(4, 4, 6, 4),
      children: [
        Flexible(
          child: Tooltip(
            message: 'Abrir en Spotify',
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: open,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  cover,
                  const SizedBox(width: 10),
                  Flexible(child: _TrackText(playing: playing)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        _ControlButton(
          icon: AppIcons.skipBack,
          tooltip: 'Anterior',
          onPressed: notifier.previous,
        ),
        _ControlButton(
          icon: playing.isPlaying ? AppIcons.pause : AppIcons.play,
          tooltip: playing.isPlaying ? 'Pausar' : 'Reproducir',
          onPressed: notifier.togglePlay,
          emphasized: true,
        ),
        _ControlButton(
          icon: AppIcons.skipForward,
          tooltip: 'Siguiente',
          onPressed: notifier.next,
        ),
      ],
    );
  }

  static Future<void> _showMenu(BuildContext context, SpotifyNotifier notifier) async {
    final c = context.colors;
    final box = context.findRenderObject() as RenderBox?;
    final offset = box?.localToGlobal(Offset(0, box.size.height)) ?? Offset.zero;
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(offset.dx, offset.dy, offset.dx, offset.dy),
      color: c.surface,
      items: [
        PopupMenuItem(
          value: 'disconnect',
          child: Text('Desconectar Spotify', style: TextStyle(color: c.ink)),
        ),
      ],
    );
    if (choice == 'disconnect') await notifier.disconnect();
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.children,
    this.onTap,
    this.onSecondary,
    this.tooltip,
    this.padding = defaultPadding,
  });

  static const EdgeInsets defaultPadding =
      EdgeInsets.symmetric(horizontal: 14, vertical: 10);

  final List<Widget> children;
  final VoidCallback? onTap;
  final VoidCallback? onSecondary;
  final String? tooltip;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget pill = Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: c.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onSecondary,
        onSecondaryTap: onSecondary,
        child: Padding(
          padding: padding,
          child: Row(mainAxisSize: MainAxisSize.min, children: children),
        ),
      ),
    );
    if (tooltip != null) pill = Tooltip(message: tooltip!, child: pill);
    return pill;
  }
}

class _SpotifyMark extends StatelessWidget {
  const _SpotifyMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      decoration: const BoxDecoration(color: _kSpotifyGreen, shape: BoxShape.circle),
      child: const Icon(AppIcons.music, size: 14, color: Colors.white),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text, {this.muted = false});

  final String text;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: muted ? c.muted : c.ink,
        fontSize: AppType.sizeBody,
        fontWeight: AppType.weightSemiBold,
      ),
    );
  }
}

class _TrackText extends StatelessWidget {
  const _TrackText({required this.playing});

  final NowPlaying playing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 220),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            playing.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: c.ink,
              fontSize: AppType.sizeLabel,
              fontWeight: AppType.weightBold,
            ),
          ),
          Text(
            playing.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.muted, fontSize: AppType.sizeCaption),
          ),
        ],
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.url, required this.size});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: size,
      height: size,
      color: _kSpotifyGreen,
      child: Icon(AppIcons.music, size: size * 0.5, color: Colors.white),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: url == null
          ? placeholder
          : Image.network(
              url!,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => placeholder,
            ),
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.emphasized = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      iconSize: 18,
      visualDensity: VisualDensity.compact,
      style: emphasized
          ? IconButton.styleFrom(
              backgroundColor: _kSpotifyGreen,
              foregroundColor: Colors.white,
            )
          : IconButton.styleFrom(foregroundColor: c.muted),
      icon: Icon(icon),
    );
  }
}

/// Mini reproductor móvil (spec 005): barra fija sobre la navegación inferior,
/// como en las apps de música. Solo aparece si Spotify está conectado y suena
/// algo; no ocupa el encabezado. Tocarla abre la canción en Spotify.
class SpotifyMiniPlayer extends ConsumerWidget {
  const SpotifyMiniPlayer({super.key, this.embedded = false});

  /// Dentro de una tarjeta (tablet): sin márgenes laterales y con un espacio
  /// arriba para separarse del reloj.
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playing = ref.watch(spotifyProvider.select((s) => s.nowPlaying));
    if (playing == null) return const SizedBox.shrink();
    final c = context.colors;
    final notifier = ref.read(spotifyProvider.notifier);

    return Padding(
      padding: embedded ? const EdgeInsets.only(top: 12) : const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Material(
        color: c.surface,
        elevation: 2,
        shadowColor: Colors.black26,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: c.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openInSpotify(appUri: playing.appUri, webUrl: playing.webUrl),
          child: SizedBox(
            height: 56,
            child: Row(
              children: [
                const SizedBox(width: 8),
                _Cover(url: playing.imageUrl, size: 40),
                const SizedBox(width: 10),
                Expanded(child: _TrackText(playing: playing)),
                IconButton(
                  tooltip: playing.isPlaying ? 'Pausar' : 'Reproducir',
                  onPressed: notifier.togglePlay,
                  icon: Icon(
                    playing.isPlaying ? AppIcons.pause : AppIcons.play,
                    color: c.ink,
                  ),
                ),
                IconButton(
                  tooltip: 'Siguiente',
                  onPressed: notifier.next,
                  icon: Icon(AppIcons.skipForward, color: c.ink),
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tarjeta grande de lo que suena, para Configuración → Spotify.
class SpotifyNowPlayingCard extends ConsumerWidget {
  const SpotifyNowPlayingCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playing = ref.watch(spotifyProvider.select((s) => s.nowPlaying));
    final c = context.colors;
    final notifier = ref.read(spotifyProvider.notifier);
    if (playing == null) {
      return Row(
        children: [
          const _SpotifyMark(),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Nada sonando. Pon música en Spotify y aparecerá aquí.',
              style: TextStyle(color: c.muted, fontSize: AppType.sizeLabel),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => openInSpotify(appUri: playing.appUri, webUrl: playing.webUrl),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: _Cover(url: playing.imageUrl, size: 88),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    playing.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.ink, fontSize: 16, fontWeight: AppType.weightBold),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    playing.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.muted, fontSize: AppType.sizeLabel),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Anterior',
              onPressed: notifier.previous,
              icon: Icon(AppIcons.skipBack, color: c.ink),
            ),
            const SizedBox(width: 12),
            IconButton.filled(
              tooltip: playing.isPlaying ? 'Pausar' : 'Reproducir',
              onPressed: notifier.togglePlay,
              style: IconButton.styleFrom(
                backgroundColor: _kSpotifyGreen,
                foregroundColor: Colors.white,
                minimumSize: const Size(52, 52),
              ),
              icon: Icon(playing.isPlaying ? AppIcons.pause : AppIcons.play),
            ),
            const SizedBox(width: 12),
            IconButton(
              tooltip: 'Siguiente',
              onPressed: notifier.next,
              icon: Icon(AppIcons.skipForward, color: c.ink),
            ),
          ],
        ),
      ],
    );
  }
}
