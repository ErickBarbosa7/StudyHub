import '../../ui/widgets/custom_snackbar.dart';
import '../settings/settings_sheet.dart';
import 'temporary_room_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_icons.dart';

import '../../core/theme.dart';
import '../../data/models/user_model.dart';
import '../../logic/chat_provider.dart';
import '../../logic/room_provider.dart';
import '../widgets/pomodoro_timer.dart';
import '../widgets/qr_display.dart';
import 'room_widgets.dart';
import 'spotify_now_playing.dart';

void _copyCode(BuildContext context, String roomId) {
  Clipboard.setData(ClipboardData(text: roomId));
  showAppMessage(context, 'Código $roomId copiado al portapapeles');
}

/// Barra superior de la sala: nombre, código, personas, chat y ayuda.
/// Ancho desde el que Spotify va en el centro exacto del encabezado.
const double _kCenteredHeaderMinWidth = 1150;

class RoomHeader extends ConsumerWidget {
  const RoomHeader({
    super.key,
    required this.layout,
    required this.chatHidden,
    required this.onLeave,
    required this.onHelp,
    required this.onToggleChat,
    required this.onKick,
  });

  final RoomLayout layout;
  final bool chatHidden;
  final VoidCallback onLeave;
  final VoidCallback onHelp;
  final VoidCallback onToggleChat;
  final ValueChanged<User> onKick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final roomState = ref.watch(roomProvider);
    final room = roomState.room;
    final users = roomState.users;
    // Se observa solo "hay o no hay no leídos", no cada cambio del contador.
    final hasUnread = ref.watch(chatProvider.select((s) => s.unreadCount > 0));
    final unread = chatHidden && hasUnread;

    final chatToggle = Stack(
      clipBehavior: Clip.none,
      children: [
        RoomIconButton(
          icon: chatHidden ? AppIcons.messageSquareOff : AppIcons.messageSquare,
          tooltip: chatHidden ? 'Mostrar chat' : 'Ocultar chat',
          foreground: chatHidden ? c.muted : c.ink,
          onPressed: onToggleChat,
        ),
        if (unread)
          Positioned(
            top: -2,
            right: -2,
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: c.error,
                shape: BoxShape.circle,
                border: Border.all(color: c.bg, width: 2),
              ),
            ),
          ),
      ],
    );

    void openMembers() =>
        showRoomMembersSheet(context, onKick: onKick, layout: layout);

    if (layout == RoomLayout.phone) {
      final bool narrow = MediaQuery.sizeOf(context).width < 360;
      final double gap = narrow ? 6 : 8;
      return SizedBox(
        height: 64,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              RoomIconButton(
                icon: AppIcons.arrowLeft,
                tooltip: 'Salir de la sala',
                bordered: false,
                foreground: c.error,
                background: c.errorSoft,
                onPressed: onLeave,
              ),
              SizedBox(width: narrow ? 2 : 4),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: room == null
                      ? null
                      : () => _copyCode(context, room.roomId),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        room?.name ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: c.ink,
                          fontSize: 17,
                          fontWeight: AppType.weightBold,
                        ),
                      ),
                      if (room != null)
                        Row(
                          children: [
                            Text(
                              room.roomId,
                              style: TextStyle(
                                color: c.muted,
                                fontSize: AppType.sizeCaption,
                                fontWeight: AppType.weightSemiBold,
                                letterSpacing: narrow ? 1.0 : 1.4,
                              ),
                            ),
                            // En pantallas muy angostas se omite el icono: el
                            // código sigue copiándose al tocarlo.
                            if (!narrow) ...[
                              const SizedBox(width: 6),
                              Icon(AppIcons.copy, size: 13, color: c.muted),
                            ],
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              // Móvil (spec 005): solo lo esencial. Spotify va en un mini
              // reproductor sobre la navegación inferior; lo personal, en
              // Configuración.
              // Spec 012: el chat se abre desde la navegación inferior; si se
              // ocultó, "Mostrar chat" está en el menú ⋯ (con punto si hay no leídos).
              _PeopleButton(count: users.length, onPressed: openMembers),
              if (room != null) ...[
                SizedBox(width: gap),
                RoomIconButton(
                  icon: AppIcons.qrCode,
                  tooltip: 'Mostrar código QR',
                  onPressed: () => QrDisplaySheet.show(context, room.roomId),
                ),
              ],
              SizedBox(width: gap),
              _MoreMenu(
                onHelp: onHelp,
                onShowChat: chatHidden ? onToggleChat : null,
                unread: unread,
              ),
            ],
          ),
        ),
      );
    }

    final bool wide = layout == RoomLayout.wide;
    // Tres zonas (spec 005): sala a la izquierda, Spotify en el centro real del
    // encabezado y ayuda + perfil + configuración a la derecha. Izquierda y
    // derecha tienen el mismo flex, así el centro queda centrado aunque los
    // lados tengan contenido distinto.
    List<Widget> left({required bool codeLabel, required bool chipCompact}) => [
        RoomIconButton(
          icon: AppIcons.logOut,
          tooltip: 'Salir de la sala',
          foreground: c.error,
          background: c.errorSoft,
          borderColor: c.errorLine,
          onPressed: onLeave,
        ),
        const SizedBox(width: 16),
        Flexible(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                room?.name ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: c.ink,
                  fontSize: wide ? 22 : 20,
                  fontWeight: AppType.weightBold,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        if (room != null) ...[
          _CodeChip(roomId: room.roomId, showLabel: codeLabel),
          const SizedBox(width: 10),
          RoomIconButton(
            icon: AppIcons.qrCode,
            tooltip: 'Mostrar código QR',
            onPressed: () => QrDisplaySheet.show(context, room.roomId),
          ),
          const SizedBox(width: 10),
          TemporaryRoomChip(compact: chipCompact),
        ],
      ];

    List<Widget> right({required bool flexibleAvatars}) => [
        // En laptop el chat se pliega desde su propia tarjeta (y el riel que
        // queda al plegarlo); el botón del header es para tablet.
        // En tablet el chat es una pestaña: solo se ofrece volver a mostrarlo.
        if (!wide && chatHidden) ...[chatToggle, const SizedBox(width: 10)],
        RoomIconButton(
          icon: AppIcons.circleHelp,
          tooltip: '¿Cómo funciona?',
          foreground: c.helpFg,
          background: c.helpSoft,
          borderColor: c.helpLine,
          onPressed: onHelp,
        ),
        const SizedBox(width: 12),
        if (flexibleAvatars)
          Flexible(
            child: _AvatarStack(users: users, showLabel: wide, onPressed: openMembers),
          )
        else
          _AvatarStack(users: users, showLabel: wide, onPressed: openMembers),
        const SizedBox(width: 10),
        // Configuración al extremo derecho, junto al perfil. El tema vive
        // dentro de Configuración.
        const SettingsButton(),
      ];

    return SizedBox(
      height: wide ? 80 : 76,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: wide ? 24 : 20),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double width = constraints.maxWidth;
            // Con poco ancho no caben tres zonas iguales: Spotify ocupa el
            // hueco libre entre la sala y los botones.
            if (!wide || width < _kCenteredHeaderMinWidth) {
              return Row(
                children: [
                  ...left(codeLabel: wide, chipCompact: true),
                  Expanded(
                    // En tablet Spotify va al pie de la tarjeta del reloj
                    // (spec 012); en laptop estrecho sigue aquí.
                    child: wide
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              child: LayoutBuilder(
                                builder: (context, box) => box.maxWidth < 44
                                    ? const SizedBox.shrink()
                                    : SpotifyNowPlaying(maxWidth: box.maxWidth),
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  ...right(flexibleAvatars: false),
                ],
              );
            }
            final double center = (width * 0.28).clamp(44.0, 360.0);
            final double side = (width - center) / 2;
            return Row(
              children: [
                Expanded(
                  child: Row(
                    children: left(codeLabel: side >= 560, chipCompact: side < 640),
                  ),
                ),
                SizedBox(
                  width: center,
                  child: Center(child: SpotifyNowPlaying(maxWidth: center - 16)),
                ),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: right(flexibleAvatars: true),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Menú `⋯` del header en móvil: ayuda y configuración (spec 012).
class _MoreMenu extends StatelessWidget {
  const _MoreMenu({required this.onHelp, this.onShowChat, this.unread = false});

  final VoidCallback onHelp;

  /// Solo con el chat oculto: añade "Mostrar chat" al menú.
  final VoidCallback? onShowChat;
  final bool unread;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    PopupMenuItem<String> item(String value, IconData icon, String label) => PopupMenuItem(
          value: value,
          child: Row(
            children: [
              Icon(icon, size: 18, color: c.ink),
              const SizedBox(width: 12),
              Text(label, style: TextStyle(color: c.ink)),
            ],
          ),
        );
    return PopupMenuButton<String>(
      tooltip: 'Más opciones',
      color: c.surface,
      position: PopupMenuPosition.under,
      onSelected: (value) => switch (value) {
        'tour' => onHelp(),
        'pomodoro' => showPomodoroHelp(context),
        'chat' => onShowChat?.call(),
        _ => showSettingsSheet(context),
      },
      itemBuilder: (_) => [
        if (onShowChat != null) item('chat', AppIcons.messageSquare, 'Mostrar chat'),
        item('tour', AppIcons.circleHelp, '¿Cómo funciona?'),
        item('pomodoro', AppIcons.timer, '¿Qué es un Pomodoro?'),
        item('settings', AppIcons.settings, 'Configuración'),
      ],
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: c.surface,
          border: Border.all(color: c.line),
          borderRadius: BorderRadius.circular(14),
        ),
        alignment: Alignment.center,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Text('⋯', style: TextStyle(color: c.ink, fontSize: 20, fontWeight: AppType.weightBold, height: 1)),
            if (unread)
              Positioned(
                top: -10,
                right: -12,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: c.error,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.surface, width: 2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CodeChip extends StatelessWidget {
  const _CodeChip({required this.roomId, required this.showLabel});

  final String roomId;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: 'Copiar código de la sala',
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: c.line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _copyCode(context, roomId),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: SizedBox(
              height: 44,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showLabel) ...[
                    Text(
                      'Código',
                      style: TextStyle(
                        color: c.muted,
                        fontSize: AppType.sizeCaption,
                        fontWeight: AppType.weightSemiBold,
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Text(
                    roomId,
                    style: TextStyle(
                      color: c.ink,
                      fontSize: 15,
                      fontWeight: AppType.weightBold,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Icon(AppIcons.copy, size: 17, color: c.muted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Avatares superpuestos; al tocarlos abre la lista de la sala.
class _AvatarStack extends StatelessWidget {
  const _AvatarStack({
    required this.users,
    required this.showLabel,
    required this.onPressed,
  });

  final List<User> users;
  final bool showLabel;
  final VoidCallback onPressed;

  static const _max = 4;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shown = users.take(_max).toList();
    final extra = users.length - shown.length;
    final label = users.length <= 1 ? 'Solo tú' : '${users.length} en la sala';

    return Tooltip(
      message: 'Ver personas en la sala',
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 36,
                width: shown.isEmpty
                    ? 0
                    : 36 + (shown.length - 1 + (extra > 0 ? 1 : 0)) * 26.0,
                child: Stack(
                  children: [
                    for (var i = 0; i < shown.length; i++)
                      Positioned(
                        left: i * 26.0,
                        child: RoomAvatar(
                          name: shown[i].name,
                          seed: shown[i].avatarSeed,
                          index: i,
                        ),
                      ),
                    if (extra > 0)
                      Positioned(
                        left: shown.length * 26.0,
                        child: Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: c.track,
                            shape: BoxShape.circle,
                            border: Border.all(color: c.bg, width: 2),
                          ),
                          child: Text(
                            '+$extra',
                            style: TextStyle(
                              color: c.muted,
                              fontSize: 12,
                              fontWeight: AppType.weightBold,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (showLabel) ...[
                const SizedBox(width: 12),
                Text(
                  label,
                  style: TextStyle(color: c.muted, fontSize: AppType.sizeBody),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PeopleButton extends StatelessWidget {
  const _PeopleButton({required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: 'Personas en la sala e invitación',
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: c.line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onPressed,
          child: SizedBox(
            height: 44,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(AppIcons.users, size: 18, color: c.ink),
                  const SizedBox(width: 8),
                  Text(
                    '$count',
                    style: TextStyle(
                      color: c.ink,
                      fontSize: 14,
                      fontWeight: AppType.weightBold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Hoja con la invitación (código y QR) y las personas de la sala.
Future<void> showRoomMembersSheet(
  BuildContext context, {
  required ValueChanged<User> onKick,
  required RoomLayout layout,
}) {
  return showModalBottomSheet<void>(
    context: context,
    // Transparente: el fondo lo pinta _MembersSheet con el tema vigente,
    // así cambia al alternar claro/oscuro con la hoja abierta.
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (sheetContext) => _MembersSheet(
      layout: layout,
      onKick: (user) {
        Navigator.of(sheetContext).pop();
        onKick(user);
      },
    ),
  );
}

class _MembersSheet extends ConsumerWidget {
  const _MembersSheet({required this.onKick, required this.layout});

  final ValueChanged<User> onKick;
  final RoomLayout layout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final roomState = ref.watch(roomProvider);
    final room = roomState.room;
    final users = roomState.users;
    final bool iAmHost = room?.hostId == roomState.localUser?.id;

    return Material(
      color: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Invita a tu equipo',
                style: TextStyle(
                  color: c.ink,
                  fontSize: AppType.sizeTitle - 2,
                  fontWeight: AppType.weightBold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Comparte el código o el QR para que entren a esta sala.',
                style: TextStyle(color: c.muted, fontSize: AppType.sizeBody),
              ),
              if (room != null) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _CodeChip(roomId: room.roomId, showLabel: true),
                    ),
                    const SizedBox(width: 10),
                    RoomIconButton(
                      icon: AppIcons.qrCode,
                      tooltip: 'Mostrar código QR',
                      onPressed: () =>
                          QrDisplaySheet.show(context, room.roomId),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 24),
              Text(
                users.length == 1
                    ? 'En la sala · 1 persona'
                    : 'En la sala · ${users.length} personas',
                style: TextStyle(
                  color: c.ink,
                  fontSize: AppType.sizeBodyLarge,
                  fontWeight: AppType.weightBold,
                ),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < users.length; i++)
                _MemberRow(
                  user: users[i],
                  index: i,
                  isHost: room?.hostId == users[i].id,
                  isMe: roomState.localUser?.id == users[i].id,
                  canKick:
                      iAmHost &&
                      room?.hostId != users[i].id &&
                      roomState.localUser?.id != users[i].id,
                  onKick: () => onKick(users[i]),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.user,
    required this.index,
    required this.isHost,
    required this.isMe,
    required this.canKick,
    required this.onKick,
  });

  final User user;
  final int index;
  final bool isHost;
  final bool isMe;
  final bool canKick;
  final VoidCallback onKick;

  /// Solo la fila propia: abrir el selector de macetas. No se añade nada visible
  /// a la hoja para no recargarla; se toca la propia fila.

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          RoomAvatar(
            name: user.name,
            seed: user.avatarSeed,
            index: index,
            ringColor: c.surface,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              user.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: c.ink,
                fontSize: 15,
                fontWeight: AppType.weightSemiBold,
              ),
            ),
          ),
          if (isHost) ...[
            const SizedBox(width: 8),
            RoomChip(
              label: 'Anfitrión',
              background: c.restSoft,
              foreground: c.restInk,
            ),
          ],
          if (isMe) ...[
            const SizedBox(width: 8),
            RoomChip(label: 'Tú', background: c.studySoft, foreground: c.study),
          ],
          if (canKick) ...[
            const SizedBox(width: 8),
            RoomIconButton(
              icon: AppIcons.userX,
              tooltip: 'Expulsar a ${user.name}',
              foreground: c.error,
              onPressed: onKick,
            ),
          ],
        ],
      ),
    );

    return row;
  }
}
