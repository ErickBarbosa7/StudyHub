import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/app_icons.dart';
import '../../../core/theme.dart';
import '../../../data/models/message_model.dart';

const Color _kSpotifyGreen = Color(0xFF1DB954);
const Color _kYoutubeRed = Color(0xFFFF0033);

/// Tarjeta de vista previa de YouTube / Spotify bajo el texto (spec 003).
/// Al tocarla abre el enlace fuera (app si está instalada).
class LinkPreviewCard extends StatelessWidget {
  const LinkPreviewCard({super.key, required this.preview, required this.onDark});

  final LinkPreview preview;

  /// true sobre la burbuja propia (fondo de color).
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final Color fg = onDark ? c.onAccent : c.ink;
    final Color sub = onDark ? c.onAccent.withValues(alpha: 0.8) : c.muted;
    final Color brand = preview.isSpotify ? _kSpotifyGreen : _kYoutubeRed;
    final bool spotify = preview.isSpotify;

    final thumb = preview.thumbnailUrl == null
        ? null
        : Image.network(
            preview.thumbnailUrl!,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          );

    final info = Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(spotify ? AppIcons.music : AppIcons.play, size: 12, color: brand),
              const SizedBox(width: 4),
              Text(
                spotify ? 'Spotify' : 'YouTube',
                style: TextStyle(color: sub, fontSize: AppType.sizeMicro, fontWeight: AppType.weightBold),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            preview.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: fg, fontSize: AppType.sizeLabel, fontWeight: AppType.weightBold),
          ),
          if (preview.author != null)
            Text(
              preview.author!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: sub, fontSize: AppType.sizeCaption),
            ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Material(
        color: (onDark ? Colors.black : c.surface).withValues(alpha: onDark ? 0.12 : 1),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => launchUrl(Uri.parse(preview.url), mode: LaunchMode.externalApplication),
          child: spotify
              // Spotify: carátula cuadrada a la izquierda.
              ? Row(
                  children: [
                    if (thumb != null) SizedBox(width: 64, height: 64, child: thumb),
                    Expanded(child: info),
                  ],
                )
              // YouTube: miniatura 16:9 arriba.
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (thumb != null) AspectRatio(aspectRatio: 16 / 9, child: thumb),
                    info,
                  ],
                ),
        ),
      ),
    );
  }
}
