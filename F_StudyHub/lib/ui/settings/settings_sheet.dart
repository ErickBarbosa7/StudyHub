import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_icons.dart';
import '../../core/sound_catalog.dart';
import '../../core/theme.dart';
import '../../data/services/sound_service.dart';
import '../widgets/theme_toggle.dart';

/// Configuración (spec 004, Fase A): sonidos y apariencia. Las secciones de
/// perfil y sala llegan en las fases B y C.
Future<void> showSettingsSheet(BuildContext context) {
  final c = context.colors;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: c.surface,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => const _SettingsSheet(),
  );
}

/// Engranaje que abre Configuración.
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return IconButton(
      tooltip: 'Configuración',
      onPressed: () => showSettingsSheet(context),
      style: IconButton.styleFrom(
        backgroundColor: c.surface,
        side: BorderSide(color: c.line),
        minimumSize: Size(size, size),
      ),
      icon: Icon(AppIcons.settings, color: c.muted, size: 20),
    );
  }
}

class _SettingsSheet extends ConsumerWidget {
  const _SettingsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final sound = ref.watch(soundProvider);
    final notifier = ref.read(soundProvider.notifier);
    final catalog = ref.watch(soundCatalogProvider);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        children: [
          Text(
            'Configuración',
            style: TextStyle(color: c.ink, fontSize: 22, fontWeight: AppType.weightBold),
          ),
          const SizedBox(height: 20),
          const _SectionTitle(icon: AppIcons.volume2, text: 'Sonidos'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Sonidos activados', style: TextStyle(color: c.ink)),
            value: sound.isEnabled,
            onChanged: (_) => notifier.toggleSound(),
          ),
          Row(
            children: [
              Icon(AppIcons.volumeX, size: 18, color: c.muted),
              Expanded(
                child: Slider(
                  value: sound.volume,
                  divisions: 10,
                  label: '${(sound.volume * 100).round()} %',
                  onChanged: sound.isEnabled ? notifier.setVolume : null,
                  onChangeEnd: sound.isEnabled
                      ? (_) => notifier.preview(sound.assetFor(SoundEvent.taskNew))
                      : null,
                ),
              ),
              Icon(AppIcons.volume2, size: 18, color: c.muted),
            ],
          ),
          const SizedBox(height: 8),
          catalog.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
            ),
            error: (_, _) => Text(
              'No se pudo leer la lista de sonidos.',
              style: TextStyle(color: c.error),
            ),
            data: (options) => Column(
              children: [
                for (final event in SoundEvent.values)
                  _SoundPicker(
                    event: event,
                    options: options[event] ?? const [],
                    selected: sound.assetFor(event),
                    enabled: sound.isEnabled &&
                        (event != SoundEvent.chatMessage || sound.chatEnabled),
                    onChanged: (asset) {
                      notifier.choose(event, asset);
                      notifier.preview(asset);
                    },
                    onPreview: () => notifier.preview(sound.assetFor(event)),
                    trailing: event == SoundEvent.chatMessage
                        ? Switch(
                            value: sound.chatEnabled,
                            onChanged: sound.isEnabled ? notifier.setChatEnabled : null,
                          )
                        : null,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const _SectionTitle(icon: AppIcons.sun, text: 'Apariencia'),
          const SizedBox(height: 8),
          const ThemeToggleRow(),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: [
        Icon(icon, size: 18, color: c.study),
        const SizedBox(width: 8),
        Text(
          text,
          style: TextStyle(color: c.ink, fontSize: 16, fontWeight: AppType.weightBold),
        ),
      ],
    );
  }
}

class _SoundPicker extends StatelessWidget {
  const _SoundPicker({
    required this.event,
    required this.options,
    required this.selected,
    required this.enabled,
    required this.onChanged,
    required this.onPreview,
    this.trailing,
  });

  final SoundEvent event;
  final List<SoundOption> options;
  final String selected;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final VoidCallback onPreview;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Si el archivo elegido ya no existe (se borró de la carpeta), se muestra
    // el predeterminado.
    final value = options.any((o) => o.asset == selected) ? selected : event.defaultAsset;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Text(event.label, style: TextStyle(color: c.ink)),
          ),
          Expanded(
            flex: 6,
            child: DropdownButtonFormField<String>(
              initialValue: value,
              isExpanded: true,
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              items: [
                for (final option in options)
                  DropdownMenuItem(
                    value: option.asset,
                    child: Text(option.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: enabled ? (v) => v == null ? null : onChanged(v) : null,
            ),
          ),
          IconButton(
            tooltip: 'Escuchar',
            onPressed: enabled ? onPreview : null,
            icon: Icon(AppIcons.play, size: 18, color: enabled ? c.study : c.disabled),
          ),
          // Hueco fijo para que todos los desplegables queden alineados.
          SizedBox(width: 56, child: trailing),
        ],
      ),
    );
  }
}
