import '../widgets/confirm_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_icons.dart';
import '../../core/theme.dart';
import '../../logic/auth_provider.dart';
import '../../logic/room_provider.dart';
import '../widgets/account_dialog.dart';

/// Aviso de sala temporal (spec 001, Fase C). Al invitado dueño le ofrece crear
/// cuenta para guardarla; registrarse convierte al mismo usuario, así que sigue
/// en la sala sin perder nada.
class TemporaryRoomChip extends ConsumerWidget {
  const TemporaryRoomChip({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final room = ref.watch(roomProvider.select((s) => s.room));
    final localId = ref.watch(roomProvider.select((s) => s.localUser?.id));
    final user = ref.watch(authProvider);
    if (room == null || room.persistent) return const SizedBox.shrink();

    final c = context.colors;
    final bool canSave = room.hostId == localId && user?.isAccount != true;

    return Tooltip(
      message: 'Sala temporal: se borra tras 7 días sin uso',
      child: Material(
        color: c.longRestSoft,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _explain(context, ref, canSave),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(AppIcons.timer, size: 16, color: c.longRest),
                if (!compact) ...[
                  const SizedBox(width: 6),
                  Text(
                    canSave ? 'Guardar sala' : 'Temporal',
                    style: TextStyle(
                      color: c.longRest,
                      fontSize: AppType.sizeLabel,
                      fontWeight: AppType.weightSemiBold,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Future<void> _explain(BuildContext context, WidgetRef ref, bool canSave) async {
    final message = canSave
        ? 'Esta sala se borra si nadie la usa durante 7 días. Crea una cuenta gratis para guardarla y volver a ella desde cualquier dispositivo.'
        : 'Esta sala se borra si nadie la usa durante 7 días. Solo su dueño puede guardarla.';
    if (!canSave) {
      await showConfirmDialog(
        context,
        title: 'Sala temporal',
        message: message,
        confirmLabel: 'Entendido',
        cancelLabel: 'Cerrar',
      );
      return;
    }
    final register = await showConfirmDialog(
      context,
      title: 'Sala temporal',
      message: message,
      confirmLabel: 'Crear cuenta',
      cancelLabel: 'Ahora no',
    );
    if (!register || !context.mounted) return;
    await showAccountDialog(context, startWithRegister: true, allowLogin: false);
    // Al registrarse, el servidor guardó la sala: refrescar su estado.
    await ref.read(roomProvider.notifier).refreshRoom();
  }
}
