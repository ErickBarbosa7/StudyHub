import 'package:flutter/material.dart';

import '../../../core/app_icons.dart';
import '../../../core/theme.dart';

/// Acción del menú de un mensaje (clic derecho o mantener presionado).
class MessageAction {
  const MessageAction({required this.icon, required this.label, required this.onSelected});

  final IconData icon;
  final String label;
  final VoidCallback onSelected;
}

/// Escritorio: menú contextual en la posición del clic derecho.
Future<void> showMessageMenu(
  BuildContext context,
  Offset globalPosition,
  List<MessageAction> actions,
) async {
  final c = context.colors;
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  final selected = await showMenu<MessageAction>(
    context: context,
    color: c.surface,
    position: RelativeRect.fromRect(
      globalPosition & const Size(1, 1),
      Offset.zero & overlay.size,
    ),
    items: [
      for (final action in actions)
        PopupMenuItem(
          value: action,
          child: Row(
            children: [
              Icon(action.icon, size: 18, color: c.muted),
              const SizedBox(width: 12),
              Text(action.label, style: TextStyle(color: c.ink)),
            ],
          ),
        ),
    ],
  );
  selected?.onSelected();
}

/// Móvil: hoja inferior con las acciones.
Future<void> showMessageSheet(
  BuildContext context,
  String preview,
  List<MessageAction> actions,
) async {
  final c = context.colors;
  final selected = await showModalBottomSheet<MessageAction>(
    context: context,
    backgroundColor: c.surface,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              preview,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.muted, fontSize: AppType.sizeLabel),
            ),
          ),
          for (final action in actions)
            ListTile(
              leading: Icon(action.icon, color: c.ink),
              title: Text(action.label, style: TextStyle(color: c.ink)),
              onTap: () => Navigator.of(sheetContext).pop(action),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  selected?.onSelected();
}

/// Iconos usados por las acciones de mensaje.
abstract final class MessageActionIcons {
  static const IconData copy = AppIcons.copy;
  static const IconData react = AppIcons.smilePlus;
  static const IconData reply = AppIcons.reply;
}
