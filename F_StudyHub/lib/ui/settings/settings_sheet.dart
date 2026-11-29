import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_icons.dart';
import '../../core/constants.dart';
import '../../core/sound_catalog.dart';
import '../../core/theme.dart';
import '../../data/services/browser_notifications.dart';
import '../../data/services/sound_service.dart';
import '../../data/services/spotify_service.dart';
import '../../logic/auth_provider.dart';
import '../../logic/onboarding_provider.dart';
import '../../logic/preferences_provider.dart';
import '../../logic/room_provider.dart';
import '../../logic/spotify_provider.dart';
import '../room/room_widgets.dart';
import '../room/spotify_now_playing.dart';
import '../widgets/account_dialog.dart';
import '../widgets/avatar_picker.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/custom_snackbar.dart';
import '../widgets/mascot/onboarding_tour.dart';
import '../widgets/pomodoro_timer.dart';
import '../../logic/theme_provider.dart';

/// Ancho desde el que Configuración se abre en dos paneles (menú + página).
const double _kTwoPaneMinWidth = 840;

/// Contexto de la sala que abrió Configuración: para cerrarla por completo y
/// volver a la sala (p. ej. al abrir el tutorial).
BuildContext? _roomContext;

/// Abre Configuración (specs 004 y 005), organizada por categorías:
/// - Escritorio: diálogo con el menú a la izquierda y la página a la derecha.
/// - Móvil y tablet: pantalla completa con la lista; cada categoría abre su
///   propia página (patrón de ajustes de iOS/Android).
Future<void> showSettingsSheet(BuildContext context) {
  _roomContext = context;
  if (MediaQuery.sizeOf(context).width >= _kTwoPaneMinWidth) {
    final size = MediaQuery.sizeOf(context);
    return showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(32),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: SizedBox(
          width: 920,
          height: (size.height - 64).clamp(420.0, 720.0),
          child: const _TwoPaneSettings(),
        ),
      ),
    );
  }
  return Navigator.of(context).push(
    MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => const _SettingsList()),
  );
}

/// Cierra todo Configuración y vuelve a la sala.
void _closeSettings() {
  final room = _roomContext;
  if (room == null || !room.mounted) return;
  final route = ModalRoute.of(room);
  Navigator.of(room).popUntil((r) => r == route);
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

// ================================================================ Categorías

enum _Category {
  profile('Perfil y cuenta', 'Avatar, nombre y cuenta', AppIcons.user),
  room('Sala', 'Nombre, descansos y guardado', AppIcons.house),
  sounds('Sonidos', 'Alarmas, volumen y avisos', AppIcons.volume2),
  notifications('Notificaciones', 'Navegador, vibración y pestaña', AppIcons.bell),
  chat('Chat', 'Vistas previas y privacidad', AppIcons.messageSquare),
  spotify('Spotify', 'Música mientras trabajas', AppIcons.music),
  appearance('Apariencia y accesibilidad', 'Tema, texto y animaciones', AppIcons.sun),
  help('Ayuda', 'Tutorial y acerca de StudyHub', AppIcons.circleHelp);

  const _Category(this.title, this.subtitle, this.icon);

  final String title;
  final String subtitle;
  final IconData icon;

  Widget page() => switch (this) {
    _Category.profile => const _ProfilePage(),
    _Category.room => const _RoomPage(),
    _Category.sounds => const _SoundsPage(),
    _Category.notifications => const _NotificationsPage(),
    _Category.chat => const _ChatPage(),
    _Category.spotify => const _SpotifyPage(),
    _Category.appearance => const _AppearancePage(),
    _Category.help => const _HelpPage(),
  };
}

// ================================================================ Móvil

class _SettingsList extends StatelessWidget {
  const _SettingsList();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        surfaceTintColor: Colors.transparent,
        title: Text('Configuración', style: TextStyle(color: c.ink, fontWeight: AppType.weightBold)),
        leading: IconButton(
          tooltip: 'Cerrar',
          onPressed: () => Navigator.of(context).pop(),
          icon: Icon(AppIcons.x, color: c.ink),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            const _ProfileHeader(),
            const SizedBox(height: 16),
            _Group(
              children: [
                for (final category in _Category.values)
                  if (category != _Category.profile)
                    _CategoryTile(
                      category: category,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => _CategoryScaffold(category: category)),
                      ),
                    ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryScaffold extends StatelessWidget {
  const _CategoryScaffold({required this.category});

  final _Category category;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        surfaceTintColor: Colors.transparent,
        iconTheme: IconThemeData(color: c.ink),
        title: Text(category.title, style: TextStyle(color: c.ink, fontWeight: AppType.weightBold)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [category.page()],
        ),
      ),
    );
  }
}

/// Cabecera de la lista móvil: tu perfil, que abre "Perfil y cuenta".
class _ProfileHeader extends ConsumerWidget {
  const _ProfileHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final roomState = ref.watch(roomProvider);
    final me = roomState.localUser;
    final account = ref.watch(authProvider);
    if (me == null) return const SizedBox.shrink();
    final index = roomState.users.indexWhere((u) => u.id == me.id);
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const _CategoryScaffold(category: _Category.profile)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              RoomAvatar(name: me.name, seed: me.avatarSeed, index: index < 0 ? 0 : index, size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      me.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.ink, fontSize: 18, fontWeight: AppType.weightBold),
                    ),
                    Text(
                      account?.isAccount == true ? (account!.email ?? 'Cuenta') : 'Invitado · sin cuenta',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _muted(context),
                    ),
                  ],
                ),
              ),
              Icon(AppIcons.chevronRight, color: c.muted, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.category, required this.onTap, this.selected = false});

  final _Category category;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: selected ? c.studySoft : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: selected ? c.surface : c.studySoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(category.icon, size: 18, color: c.study),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.ink, fontWeight: AppType.weightSemiBold),
                    ),
                    Text(
                      category.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.muted, fontSize: AppType.sizeCaption),
                    ),
                  ],
                ),
              ),
              Icon(AppIcons.chevronRight, size: 18, color: c.muted),
            ],
          ),
        ),
      ),
    );
  }
}

// ================================================================ Escritorio

class _TwoPaneSettings extends StatefulWidget {
  const _TwoPaneSettings();

  @override
  State<_TwoPaneSettings> createState() => _TwoPaneSettingsState();
}

class _TwoPaneSettingsState extends State<_TwoPaneSettings> {
  _Category _selected = _Category.profile;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ColoredBox(
      color: c.bg,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 290,
            child: ColoredBox(
              color: c.surface,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 20, 12, 20),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                    child: Text(
                      'Configuración',
                      style: TextStyle(color: c.ink, fontSize: 20, fontWeight: AppType.weightBold),
                    ),
                  ),
                  for (final category in _Category.values)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: _CategoryTile(
                        category: category,
                        selected: category == _selected,
                        onTap: () => setState(() => _selected = category),
                      ),
                    ),
                ],
              ),
            ),
          ),
          VerticalDivider(width: 1, color: c.line),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 18, 12, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _selected.title,
                          style: TextStyle(color: c.ink, fontSize: 20, fontWeight: AppType.weightBold),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Cerrar',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(AppIcons.x, color: c.muted),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    key: ValueKey(_selected),
                    padding: const EdgeInsets.fromLTRB(28, 8, 28, 28),
                    children: [_selected.page()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ================================================================ Piezas

/// Grupo de filas en una tarjeta, con título y nota opcionales.
class _Group extends StatelessWidget {
  const _Group({required this.children, this.title, this.footer});

  final String? title;
  final String? footer;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(
                title!.toUpperCase(),
                style: TextStyle(
                  color: c.muted,
                  fontSize: AppType.sizeCaption,
                  fontWeight: AppType.weightBold,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          if (children.isNotEmpty)
            Container(
              decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(18)),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(footer!, style: _muted(context)),
            ),
        ],
      ),
    );
  }
}

TextStyle _muted(BuildContext context) =>
    TextStyle(color: context.colors.muted, fontSize: AppType.sizeLabel, height: 1.35);

/// Fila de acción tipo lista (icono, texto, valor y flecha), 48 px de alto.
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
    this.value,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool destructive;

  /// Valor actual a la derecha (p. ej. "5 min").
  final String? value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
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
                style: TextStyle(color: destructive ? c.error : c.ink, fontWeight: AppType.weightSemiBold),
              ),
            ),
            if (value != null)
              Flexible(
                child: Text(
                  value!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: _muted(context),
                ),
              ),
            if (!destructive && onTap != null) ...[
              const SizedBox(width: 4),
              Icon(AppIcons.chevronRight, size: 18, color: c.muted),
            ],
          ],
        ),
      ),
    );
  }
}

/// Interruptor con título y descripción.
class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.title, required this.value, required this.onChanged, this.subtitle});

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: TextStyle(color: c.ink, fontWeight: AppType.weightSemiBold)),
      subtitle: subtitle == null ? null : Text(subtitle!, style: _muted(context)),
      value: value,
      onChanged: onChanged,
    );
  }
}

Divider _divider(BuildContext context) => Divider(height: 1, color: context.colors.line);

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
          child: const Text('Guardar', style: TextStyle(fontWeight: AppType.weightSemiBold)),
        ),
      ],
    ),
  );
  controller.dispose();
  return value;
}

/// Pide minutos con − / + (1..max).
Future<int?> _askMinutes(
  BuildContext context, {
  required String title,
  required int initial,
  required int max,
}) {
  final c = context.colors;
  int value = initial;
  return showDialog<int>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        backgroundColor: c.bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(title, style: TextStyle(color: c.ink)),
        content: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.outlined(
              tooltip: 'Menos',
              onPressed: value > 1 ? () => setState(() => value--) : null,
              icon: const Text('−', style: TextStyle(fontSize: 20)),
            ),
            SizedBox(
              width: 96,
              child: Text(
                '$value min',
                textAlign: TextAlign.center,
                style: TextStyle(color: c.ink, fontSize: 22, fontWeight: AppType.weightBold),
              ),
            ),
            IconButton.outlined(
              tooltip: 'Más',
              onPressed: value < max ? () => setState(() => value++) : null,
              icon: const Icon(AppIcons.plus, size: 18),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            style: TextButton.styleFrom(foregroundColor: c.muted),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(value),
            style: TextButton.styleFrom(foregroundColor: c.study),
            child: const Text('Guardar', style: TextStyle(fontWeight: AppType.weightSemiBold)),
          ),
        ],
      ),
    ),
  );
}

void _report(BuildContext context, String? error) {
  if (error != null && context.mounted) showAppMessage(context, error, error: true);
}

// ================================================================ Páginas

class _ProfilePage extends ConsumerWidget {
  const _ProfilePage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final roomState = ref.watch(roomProvider);
    final me = roomState.localUser;
    final account = ref.watch(authProvider);
    if (me == null) return const SizedBox.shrink();
    final index = roomState.users.indexWhere((u) => u.id == me.id);
    final isAccount = account?.isAccount == true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Column(
              children: [
                Semantics(
                  button: true,
                  label: 'Cambiar avatar',
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => showAvatarPicker(context),
                    child: RoomAvatar(name: me.name, seed: me.avatarSeed, index: index < 0 ? 0 : index, size: 88),
                  ),
                ),
                const SizedBox(height: 10),
                Text(me.name, style: TextStyle(color: c.ink, fontSize: 20, fontWeight: AppType.weightBold)),
                Text(isAccount ? (account!.email ?? 'Cuenta') : 'Invitado · sin cuenta', style: _muted(context)),
              ],
            ),
          ),
        ),
        _Group(
          title: 'En esta sala',
          children: [
            _ActionRow(icon: AppIcons.user, label: 'Cambiar avatar', onTap: () => showAvatarPicker(context)),
            _divider(context),
            _ActionRow(
              icon: AppIcons.pencil,
              label: 'Nombre',
              value: me.name,
              onTap: () async {
                final name = await _askText(context, title: 'Tu nombre en la sala', initial: me.name, maxLength: 15);
                if (name == null || !context.mounted) return;
                _report(context, await ref.read(roomProvider.notifier).setName(name));
              },
            ),
          ],
        ),
        _Group(
          title: 'Cuenta',
          footer: isAccount
              ? 'Tus salas se guardan en tu cuenta y las ves desde cualquier dispositivo.'
              : 'Sin cuenta puedes usar todo, pero tus salas son temporales.',
          children: [
            if (!isAccount)
              _ActionRow(
                icon: AppIcons.userCheck,
                label: 'Crear cuenta',
                // Dentro de la sala solo se crea cuenta: iniciar sesión
                // cambiaría de identidad y te sacaría (spec 001).
                onTap: () async {
                  await showAccountDialog(context, startWithRegister: true, allowLogin: false);
                  await ref.read(roomProvider.notifier).refreshRoom();
                },
              )
            else
              _ActionRow(
                icon: AppIcons.logOut,
                label: 'Cerrar sesión',
                destructive: true,
                onTap: () async {
                  final ok = await showConfirmDialog(
                    context,
                    title: '¿Cerrar sesión?',
                    message: 'Saldrás de esta sala. Tus salas siguen guardadas en tu cuenta.',
                    confirmLabel: 'Cerrar sesión',
                    destructive: true,
                  );
                  if (!ok || !context.mounted) return;
                  _closeSettings();
                  ref.read(roomProvider.notifier).leaveRoom();
                  await ref.read(authProvider.notifier).logout();
                },
              ),
          ],
        ),
      ],
    );
  }
}

class _RoomPage extends ConsumerWidget {
  const _RoomPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roomState = ref.watch(roomProvider);
    final room = roomState.room;
    final account = ref.watch(authProvider);
    if (room == null) return const SizedBox.shrink();
    final isOwner = room.hostId == roomState.localUser?.id;
    final canSave = !room.persistent && isOwner && account?.isAccount != true;
    final notifier = ref.read(roomProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Group(
          title: 'General',
          footer: isOwner ? null : 'Solo el dueño de la sala puede cambiar estos ajustes.',
          children: [
            _ActionRow(
              icon: AppIcons.pencil,
              label: 'Nombre',
              value: room.name,
              onTap: !isOwner
                  ? null
                  : () async {
                      final name = await _askText(context, title: 'Nombre de la sala', initial: room.name, maxLength: 20);
                      if (name == null || !context.mounted) return;
                      _report(context, await notifier.renameRoom(name));
                    },
            ),
            _divider(context),
            _ActionRow(icon: AppIcons.copy, label: 'Código', value: room.roomId, onTap: null),
          ],
        ),
        _Group(
          title: 'Pomodoro',
          footer: 'Se aplica a todos en la sala. El tiempo de enfoque se elige en el reloj.',
          children: [
            _ActionRow(
              icon: AppIcons.coffee,
              label: 'Descanso corto',
              value: '${room.shortBreakMinutes} min',
              onTap: !isOwner
                  ? null
                  : () async {
                      final v = await _askMinutes(context, title: 'Descanso corto', initial: room.shortBreakMinutes, max: 60);
                      if (v == null || !context.mounted) return;
                      _report(context, await notifier.setBreaks(shortMinutes: v));
                    },
            ),
            _divider(context),
            _ActionRow(
              icon: AppIcons.moon,
              label: 'Descanso largo',
              value: '${room.longBreakMinutes} min',
              onTap: !isOwner
                  ? null
                  : () async {
                      final v = await _askMinutes(context, title: 'Descanso largo', initial: room.longBreakMinutes, max: 90);
                      if (v == null || !context.mounted) return;
                      _report(context, await notifier.setBreaks(longMinutes: v));
                    },
            ),
          ],
        ),
        _Group(
          title: 'Guardado',
          footer: room.persistent
              ? 'Guardada: no se borra aunque quede vacía.'
              : 'Temporal: se borra tras 7 días sin uso.${isOwner ? '' : ' Solo su dueño puede guardarla.'}',
          children: [
            _ActionRow(
              icon: AppIcons.house,
              label: room.persistent ? 'Sala guardada' : 'Guardar sala',
              value: canSave ? 'Crear cuenta' : null,
              onTap: !canSave
                  ? null
                  : () async {
                      await showAccountDialog(context, startWithRegister: true, allowLogin: false);
                      await notifier.refreshRoom();
                    },
            ),
          ],
        ),
      ],
    );
  }
}

class _SoundsPage extends ConsumerWidget {
  const _SoundsPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final sound = ref.watch(soundProvider);
    final notifier = ref.read(soundProvider.notifier);
    final catalog = ref.watch(soundCatalogProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Group(
          children: [
            _SwitchRow(
              title: 'Sonidos',
              subtitle: 'Alarmas del Pomodoro y avisos de la sala.',
              value: sound.isEnabled,
              onChanged: (_) => notifier.toggleSound(),
            ),
            _divider(context),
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
          ],
        ),
        _Group(
          title: 'Qué suena',
          footer: 'Toca ▶ para escuchar.',
          children: [
            catalog.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
              ),
              error: (_, _) => Text('No se pudo leer la lista de sonidos.', style: TextStyle(color: c.error)),
              data: (options) => Column(
                children: [
                  for (final event in SoundEvent.values)
                    _SoundPicker(
                      event: event,
                      options: options[event] ?? const [],
                      selected: sound.assetFor(event),
                      enabled: sound.isEnabled && (event != SoundEvent.chatMessage || sound.chatEnabled),
                      onChanged: (asset) {
                        notifier.choose(event, asset);
                        notifier.preview(asset);
                      },
                      onPreview: () => notifier.preview(sound.assetFor(event)),
                    ),
                ],
              ),
            ),
          ],
        ),
        _Group(
          children: [
            _SwitchRow(
              title: 'Sonido de mensajes',
              subtitle: 'Cuando alguien escribe en el chat.',
              value: sound.chatEnabled,
              onChanged: sound.isEnabled ? notifier.setChatEnabled : null,
            ),
          ],
        ),
      ],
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
  });

  final SoundEvent event;
  final List<SoundOption> options;
  final String selected;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Si el archivo elegido ya no existe (se borró de la carpeta), se muestra
    // el predeterminado.
    final value = options.any((o) => o.asset == selected) ? selected : event.defaultAsset;

    final dropdown = DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: const InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      items: [
        for (final option in options)
          DropdownMenuItem(value: option.asset, child: Text(option.name, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: enabled ? (v) => v == null ? null : onChanged(v) : null,
    );
    final play = IconButton(
      tooltip: 'Escuchar',
      onPressed: enabled ? onPreview : null,
      icon: Icon(AppIcons.play, size: 18, color: enabled ? c.study : c.disabled),
    );
    final label = Text(event.label, style: TextStyle(color: c.ink, fontWeight: AppType.weightSemiBold));

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 420) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                label,
                const SizedBox(height: 6),
                Row(children: [Expanded(child: dropdown), play]),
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
            ],
          ),
        );
      },
    );
  }
}

class _NotificationsPage extends ConsumerWidget {
  const _NotificationsPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesProvider);
    final notifier = ref.read(preferencesProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Group(
          title: 'Al terminar una fase',
          children: [
            if (BrowserNotifications.isSupported) ...[
              _SwitchRow(
                title: 'Aviso del navegador',
                subtitle: 'Te avisa aunque estés en otra pestaña.',
                value: prefs.browserNotifications,
                onChanged: (v) async {
                  final ok = await notifier.setBrowserNotifications(v);
                  if (!ok && context.mounted) {
                    showAppMessage(
                      context,
                      'El navegador bloqueó los avisos. Actívalos en los permisos del sitio.',
                      error: true,
                    );
                  }
                },
              ),
              _divider(context),
            ],
            _SwitchRow(
              title: 'Vibrar',
              subtitle: 'En celulares compatibles.',
              value: prefs.vibrate,
              onChanged: notifier.setVibrate,
            ),
          ],
        ),
        _Group(
          title: 'Pestaña del navegador',
          children: [
            _SwitchRow(
              title: 'Tiempo en el título',
              subtitle: 'Muestra el reloj en la pestaña mientras corre.',
              value: prefs.timerInTabTitle,
              onChanged: notifier.setTimerInTabTitle,
            ),
          ],
        ),
      ],
    );
  }
}

class _ChatPage extends ConsumerWidget {
  const _ChatPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesProvider);
    final notifier = ref.read(preferencesProvider.notifier);
    return _Group(
      children: [
        _SwitchRow(
          title: 'Vistas previas de enlaces',
          subtitle: 'Portada y título de YouTube y Spotify.',
          value: prefs.linkPreviews,
          onChanged: notifier.setLinkPreviews,
        ),
        _divider(context),
        _SwitchRow(
          title: 'Mostrar que estoy escribiendo',
          subtitle: 'Si lo apagas, nadie verá "escribiendo…" cuando escribas.',
          value: prefs.shareTyping,
          onChanged: notifier.setShareTyping,
        ),
      ],
    );
  }
}

class _SpotifyPage extends ConsumerWidget {
  const _SpotifyPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(spotifyProvider);
    final notifier = ref.read(spotifyProvider.notifier);

    if (!SpotifyService.instance.isSupported) {
      return _Group(
        footer: 'Ver y controlar la canción desde la sala solo está disponible en la versión web.',
        children: [_ActionRow(icon: AppIcons.music, label: 'Abrir Spotify', onTap: () => openInSpotify())],
      );
    }
    if (!state.connected) {
      return _Group(
        footer:
            'Verás lo que suena y podrás pausar o cambiar de canción sin salir de la sala. Solo tú lo ves. Los controles necesitan Spotify Premium.',
        children: [_ActionRow(icon: AppIcons.music, label: 'Conectar Spotify', onTap: notifier.connect)],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Group(
          title: 'Sonando ahora',
          children: [Padding(padding: EdgeInsets.symmetric(vertical: 10), child: SpotifyNowPlayingCard())],
        ),
        _Group(
          children: [
            _ActionRow(icon: AppIcons.music, label: 'Abrir Spotify', onTap: () => openInSpotify()),
            _divider(context),
            _ActionRow(
              icon: AppIcons.logOut,
              label: 'Cerrar sesión de Spotify',
              destructive: true,
              onTap: notifier.disconnect,
            ),
          ],
        ),
      ],
    );
  }
}

class _AppearancePage extends ConsumerWidget {
  const _AppearancePage();

  static const List<String> _labels = ['Chico', 'Normal', 'Grande', 'Enorme'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesProvider);
    final notifier = ref.read(preferencesProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Group(
          title: 'Paleta de colores',
          children: [Padding(padding: EdgeInsets.symmetric(vertical: 10), child: _PalettePicker())],
        ),
        _Group(
          title: 'Tamaño del texto',
          footer: 'Se aplica a toda la app.',
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: SegmentedButton<double>(
                showSelectedIcon: false,
                segments: [
                  for (final scale in kTextScales)
                    ButtonSegment(value: scale, label: Text(_labels[kTextScales.indexOf(scale)], maxLines: 1)),
                ],
                selected: {prefs.textScale},
                onSelectionChanged: (s) => notifier.setTextScale(s.first),
              ),
            ),
          ],
        ),
        _Group(
          title: 'Movimiento',
          children: [
            _SwitchRow(
              title: 'Reducir animaciones',
              subtitle: 'Menos movimiento en transiciones y efectos.',
              value: prefs.reduceMotion,
              onChanged: notifier.setReduceMotion,
            ),
          ],
        ),
      ],
    );
  }
}

class _HelpPage extends ConsumerWidget {
  const _HelpPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Group(
          children: [
            _ActionRow(
              icon: AppIcons.circleHelp,
              label: 'Ver el tutorial',
              onTap: () {
                final room = _roomContext;
                _closeSettings();
                if (room != null && room.mounted) {
                  showOnboardingTour(room, ref.read(onboardingProvider.notifier));
                }
              },
            ),
            _ActionRow(
              icon: AppIcons.timer,
              label: '¿Qué es un Pomodoro?',
              onTap: () => showPomodoroHelp(context),
            ),
          ],
        ),
        _Group(
          title: 'Acerca de',
          footer: 'StudyHub · salas para organizarte y concentrarte en equipo.\nVersión 1.0.0',
          children: [
            _ActionRow(
              icon: AppIcons.lock,
              label: 'Aviso de privacidad',
              onTap: () => _openLegal(kPrivacyUrl),
            ),
            _ActionRow(
              icon: AppIcons.bookOpen,
              label: 'Términos y condiciones',
              onTap: () => _openLegal(kTermsUrl),
            ),
          ],
        ),
      ],
    );
  }
}

/// Abre una página legal en una pestaña nueva.
void _openLegal(String url) =>
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication, webOnlyWindowName: '_blank');

/// Elección de paleta con vista previa de sus colores (spec 005).
class _PalettePicker extends ConsumerWidget {
  const _PalettePicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(themeProvider);
    final brightness = MediaQuery.platformBrightnessOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Dos columnas en móvil, cuatro si hay espacio.
        final columns = constraints.maxWidth >= 560 ? 4 : 2;
        const gap = 10.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final palette in AppPalette.values)
              SizedBox(
                width: width,
                child: _PaletteCard(
                  palette: palette,
                  colors: palette.colors(brightness),
                  selected: palette == selected,
                  onTap: () => ref.read(themeProvider.notifier).setPalette(palette),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PaletteCard extends StatelessWidget {
  const _PaletteCard({
    required this.palette,
    required this.colors,
    required this.selected,
    required this.onTap,
  });

  final AppPalette palette;
  final AppColors colors;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = colors;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Paleta ${palette.label}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? c.study : c.line, width: selected ? 2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Miniatura: fondo, una tarjeta y los colores de acento.
              AspectRatio(
                aspectRatio: 16 / 10,
                child: Container(
                  decoration: BoxDecoration(
                    color: p.bg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: p.line),
                  ),
                  padding: const EdgeInsets.all(8),
                  child: palette == AppPalette.auto
                      ? Row(
                          children: [
                            Expanded(child: _Swatch(colors: AppColors.light)),
                            const SizedBox(width: 4),
                            Expanded(child: _Swatch(colors: AppColors.black)),
                          ],
                        )
                      : _Swatch(colors: p),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      palette.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.ink, fontWeight: AppType.weightBold),
                    ),
                  ),
                  if (selected) Icon(AppIcons.check, size: 16, color: c.study),
                ],
              ),
              Text(
                palette.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.muted, fontSize: AppType.sizeCaption),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.colors});

  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    final p = colors;
    Widget dot(Color color) => Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: p.line),
      ),
      padding: const EdgeInsets.all(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(height: 5, width: 34, decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(3))),
          Container(height: 4, width: 22, decoration: BoxDecoration(color: p.muted, borderRadius: BorderRadius.circular(3))),
          Wrap(spacing: 3, children: [dot(p.study), dot(p.rest), dot(p.longRest)]),
        ],
      ),
    );
  }
}
