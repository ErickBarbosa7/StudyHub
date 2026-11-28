import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Diálogo de confirmación con el estilo de la app (como expulsar o salir).
/// Usa `TextButton` en las acciones: el `ElevatedButton` del tema ocupa todo
/// el ancho y hacía que "Cancelar" quedara encima del botón principal.
///
/// Devuelve true si se confirma.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancelar',
  bool destructive = false,
}) async {
  final c = context.colors;
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: c.bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(
        title,
        style: TextStyle(color: c.ink, fontWeight: AppType.weightSemiBold),
      ),
      content: Text(
        message,
        style: AppType.secondaryItalic(context: dialogContext, color: c.ink),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          style: TextButton.styleFrom(foregroundColor: c.muted),
          child: Text(cancelLabel),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: TextButton.styleFrom(foregroundColor: destructive ? c.error : c.study),
          child: Text(
            confirmLabel,
            style: const TextStyle(fontWeight: AppType.weightSemiBold),
          ),
        ),
      ],
    ),
  );
  return result == true;
}
