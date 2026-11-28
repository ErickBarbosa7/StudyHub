import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_icons.dart';
import '../../core/sound_catalog.dart';
import '../../core/theme.dart';
import '../../data/services/sound_service.dart';
import '../../data/services/spotify_service.dart';
import '../../logic/auth_provider.dart';
import '../../logic/room_provider.dart';
import '../../logic/spotify_provider.dart';
import '../room/room_widgets.dart';
import '../room/spotify_now_playing.dart';
import '../widgets/account_dialog.dart';
import '../widgets/avatar_picker.dart';
import '../widgets/theme_toggle.dart';

/// Configuración de la sala (specs 004 y 005). Todo lo personal vive aquí para
/// que el encabezado quede limpio: perfil y avatar, Spotify, sala, sonidos y
/// tema. Orden pensado para móvil: lo que más se usa, arriba.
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

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          Text(
            'Configuración',
            style: TextStyle(
              color: c.ink,
              fontSize: 22,
              fontWeight: AppType.weightBold,
            ),
          ),
          const SizedBox(height: 16),
          const _ProfileSection(),
          const _SpotifySection(),
          const _RoomSection(),
          const _SoundSection(),
          const _Section(
            icon: AppIcons.sun,
            title: 'Apariencia',
            child: ThemeToggleRow(),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta de sección: título con icono y contenido.
class _Section extends StatelessWidget {
  const _Section({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        decoration: BoxDecoration(
          color: c.bg,
          borderRadius: BorderRadius.circular(18),
        ),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: c.study),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(
                    color: c.ink,
                    fontSize: 16,
                    fontWeight: AppType.weightBold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

/// Fila de acción tipo lista (icono, texto y flecha): más ligera que un botón
/// de contorno a todo el ancho y cómoda de tocar en móvil (48 px de alto).
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final Color color = destructive ? c.error : c.ink;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Icon(icon, size: 18, color: destructive ? c.error : c.study),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: color,
                  fontWeight: AppType.weightSemiBold,
                ),
              ),
            ),
            if (!destructive)
              Icon(AppIcons.chevronRight, size: 18, color: c.muted),
          ],
        ),
      ),
    );
  }
}

TextStyle _muted(BuildContext context) => TextStyle(
  color: context.colors.muted,
  fontSize: AppType.sizeLabel,
  height: 1.35,
);

// ---------------------------------------------------------------- Perfil

class _ProfileSection extends ConsumerWidget {
  const _ProfileSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final roomState = ref.watch(roomProvider);
    final me = roomState.localUser;
    final account = ref.watch(authProvider);
    if (me == null) return const SizedBox.shrink();
    final index = roomState.users.indexWhere((u) => u.id == me.id);

    return _Section(
      icon: AppIcons.user,
      title: 'Tu perfil',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Semantics(
                button: true,
                label: 'Cambiar avatar',
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => showAvatarPicker(context),
                  child: RoomAvatar(
                    name: me.name,
                    seed: me.avatarSeed,
                    index: index < 0 ? 0 : index,
                    size: 64,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      me.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.ink,
                        fontSize: 18,
                        fontWeight: AppType.weightBold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      account?.isAccount == true
                          ? (account!.email ?? 'Cuenta')
                          : 'Invitado · sin cuenta',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _muted(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ActionRow(
                icon: AppIcons.user,
                label: 'Cambiar avatar',
                onTap: () => showAvatarPicker(context),
              ),
              _ActionRow(
                icon: AppIcons.pencil,
                label: 'Cambiar nombre',
                onTap: () => _editName(context, ref, me.name),
              ),
              if (account?.isAccount != true)
                _ActionRow(
                  icon: AppIcons.userCheck,
                  label: 'Crear cuenta',
                  onTap: () async {
                    await showAccountDialog(
                      context,
                      startWithRegister: true,
                      allowLogin: false,
                    );
                    await ref.read(roomProvider.notifier).refreshRoom();
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  static Future<void> _editName(
    BuildContext context,
    WidgetRef ref,
    String current,
  ) async {
    final name = await _askText(
      context,
      title: 'Tu nombre en la sala',
      initial: current,
      maxLength: 15,
    );
    if (name == null) return;
    final error = await ref.read(roomProvider.notifier).setName(name);
    if (error != null && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
    }
  }
}

/// Pide un texto corto en un diálogo. `null` si se cancela.
Future<String?> _askText(
  BuildContext context, {
  required String title,
  required String initial,
  required int maxLength,
}) async {
  final c = context.colors;
  final controller = TextEditingController(text: initial);
  final value = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: c.bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(title, style: TextStyle(color: c.ink)),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLength: maxLength,
        textCapitalization: TextCapitalization.sentences,
        style: TextStyle(color: c.ink),
        onSubmitted: (v) => Navigator.of(dialogContext).pop(v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          style: TextButton.styleFrom(foregroundColor: c.muted),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(controller.text),
          style: TextButton.styleFrom(foregroundColor: c.study),
          child: const Text(
            'Guardar',
            style: TextStyle(fontWeight: AppType.weightSemiBold),
          ),
        ),
      ],
    ),
  );
  controller.dispose();
  return value;
}

// ---------------------------------------------------------------- Spotify

class _SpotifySection extends ConsumerWidget {
  const _SpotifySection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final state = ref.watch(spotifyProvider);
    final notifier = ref.read(spotifyProvider.notifier);
    final supported = SpotifyService.instance.isSupported;

    final Widget body;
    if (!supported) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Abre Spotify para poner música mientras estudias.',
              style: _muted(context),
            ),
          ),
          _ActionRow(
            icon: AppIcons.music,
            label: 'Abrir Spotify',
            onTap: () => openInSpotify(),
          ),
        ],
      );
    } else if (!state.connected) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Conecta tu cuenta para ver y controlar lo que suena desde la sala. Solo tú lo ves.',
            style: _muted(context),
          ),
          const SizedBox(height: 8),
          _ActionRow(
            icon: AppIcons.music,
            label: 'Conectar Spotify',
            onTap: notifier.connect,
          ),
        ],
      );
    } else {
      final playing = state.nowPlaying;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            playing == null
                ? 'Conectado · nada sonando'
                : 'Sonando: ${playing.title} — ${playing.artist}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.ink, fontSize: AppType.sizeLabel),
          ),
          const SizedBox(height: 12),
          if (playing != null) ...[
            const Center(child: SpotifyNowPlaying(maxWidth: 400)),
            const SizedBox(height: 12),
          ],
          _ActionRow(
            icon: AppIcons.logOut,
            label: 'Cerrar sesión de Spotify',
            onTap: notifier.disconnect,
            destructive: true,
          ),
        ],
      );
    }

    return _Section(icon: AppIcons.music, title: 'Spotify', child: body);
  }
}

// ---------------------------------------------------------------- Sala

class _RoomSection extends ConsumerWidget {
  const _RoomSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final roomState = ref.watch(roomProvider);
    final room = roomState.room;
    final account = ref.watch(authProvider);
    if (room == null) return const SizedBox.shrink();

    final isOwner = room.hostId == roomState.localUser?.id;
    final canSave = !room.persistent && isOwner && account?.isAccount != true;

    return _Section(
      icon: AppIcons.house,
      title: 'Sala',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${room.name} · ${room.roomId}',
            style: TextStyle(color: c.ink, fontWeight: AppType.weightSemiBold),
          ),
          const SizedBox(height: 4),
          Text(
            room.persistent
                ? 'Guardada: no se borra aunque quede vacía.'
                : 'Temporal: se borra tras 7 días sin uso.${isOwner ? '' : ' Solo su dueño puede guardarla.'}',
            style: _muted(context),
          ),
          if (isOwner || canSave) const SizedBox(height: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isOwner)
                _ActionRow(
                  icon: AppIcons.pencil,
                  label: 'Cambiar nombre',
                  onTap: () async {
                    final name = await _askText(
                      context,
                      title: 'Nombre de la sala',
                      initial: room.name,
                      maxLength: 20,
                    );
                    if (name == null) return;
                    final error = await ref
                        .read(roomProvider.notifier)
                        .renameRoom(name);
                    if (error != null && context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(error)));
                    }
                  },
                ),
              if (canSave)
                _ActionRow(
                  icon: AppIcons.house,
                  label: 'Guardar sala (crear cuenta)',
                  onTap: () async {
                    await showAccountDialog(
                      context,
                      startWithRegister: true,
                      allowLogin: false,
                    );
                    await ref.read(roomProvider.notifier).refreshRoom();
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Sonidos

class _SoundSection extends ConsumerWidget {
  const _SoundSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final sound = ref.watch(soundProvider);
    final notifier = ref.read(soundProvider.notifier);
    final catalog = ref.watch(soundCatalogProvider);

    return _Section(
      icon: AppIcons.volume2,
      title: 'Sonidos',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                      ? (_) =>
                            notifier.preview(sound.assetFor(SoundEvent.taskNew))
                      : null,
                ),
              ),
              Icon(AppIcons.volume2, size: 18, color: c.muted),
            ],
          ),
          const SizedBox(height: 4),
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
                    enabled:
                        sound.isEnabled &&
                        (event != SoundEvent.chatMessage || sound.chatEnabled),
                    onChanged: (asset) {
                      notifier.choose(event, asset);
                      notifier.preview(asset);
                    },
                    onPreview: () => notifier.preview(sound.assetFor(event)),
                    trailing: event == SoundEvent.chatMessage
                        ? Switch(
                            value: sound.chatEnabled,
                            onChanged: sound.isEnabled
                                ? notifier.setChatEnabled
                                : null,
                          )
                        : null,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Un evento con su sonido. En pantallas angostas el desplegable baja a su
/// propia línea para no apretar el texto (móvil primero).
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
    final value = options.any((o) => o.asset == selected)
        ? selected
        : event.defaultAsset;

    final dropdown = DropdownButtonFormField<String>(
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
    );
    final play = IconButton(
      tooltip: 'Escuchar',
      onPressed: enabled ? onPreview : null,
      icon: Icon(
        AppIcons.play,
        size: 18,
        color: enabled ? c.study : c.disabled,
      ),
    );
    final label = Text(event.label, style: TextStyle(color: c.ink));

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 420) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: label),
                    ?trailing,
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(child: dropdown),
                    play,
                  ],
                ),
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(flex: 4, child: label),
              Expanded(flex: 6, child: dropdown),
              play,
              // Hueco fijo para que todos los desplegables queden alineados.
              SizedBox(width: 56, child: trailing),
            ],
          ),
        );
      },
    );
  }
}
