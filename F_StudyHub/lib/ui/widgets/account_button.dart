import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_icons.dart';
import '../../core/theme.dart';
import '../../logic/auth_provider.dart';
import 'account_dialog.dart';
import 'custom_snackbar.dart';

/// Botón de cuenta fuera de la sala: "Iniciar sesión" y "Crear cuenta" para invitados; nombre
/// con menú (cerrar sesión) para cuentas (spec 001, Fase B).
class AccountButton extends ConsumerWidget {
  const AccountButton({super.key, this.showLabel = true});

  final bool showLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final user = ref.watch(authProvider);

    if (user == null || !user.isAccount) {
      final button = showLabel
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: () => showAccountDialog(context),
                  style: TextButton.styleFrom(
                    foregroundColor: c.ink,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    minimumSize: const Size(0, 44),
                  ),
                  child: const Text('Iniciar sesión'),
                ),
                const SizedBox(width: 6),
                FilledButton(
                  onPressed: () => showAccountDialog(context, startWithRegister: true),
                  style: FilledButton.styleFrom(
                    foregroundColor: c.onAccent,
                    backgroundColor: c.study,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    minimumSize: const Size(0, 44),
                  ),
                  child: const Text('Crear cuenta'),
                ),
              ],
            )
          // Pantallas estrechas: un solo icono; el diálogo tiene las dos pestañas.
          : IconButton(
              tooltip: 'Iniciar sesión o crear cuenta',
              onPressed: () => showAccountDialog(context),
              style: IconButton.styleFrom(
                backgroundColor: c.studySoft,
                minimumSize: const Size(44, 44),
              ),
              icon: Icon(AppIcons.logIn, color: c.study, size: 20),
            );
      return button;
    }

    final name = user.displayName ?? user.email ?? 'Mi cuenta';
    return PopupMenuButton<String>(
      tooltip: user.email ?? name,
      color: c.surface,
      position: PopupMenuPosition.under,
      onSelected: (value) async {
        if (value != 'logout') return;
        await ref.read(authProvider.notifier).logout();
        if (context.mounted) {
          showCustomNotification(context, title: 'Sesión cerrada', icon: AppIcons.logOut);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: Text(user.email ?? '', style: TextStyle(color: c.muted, fontSize: AppType.sizeLabel)),
        ),
        PopupMenuItem(
          value: 'logout',
          child: Row(
            children: [
              Icon(AppIcons.logOut, size: 18, color: c.error),
              const SizedBox(width: 10),
              Text('Cerrar sesión', style: TextStyle(color: c.ink)),
            ],
          ),
        ),
      ],
      child: Container(
        height: 44,
        padding: EdgeInsets.symmetric(horizontal: showLabel ? 14 : 0),
        constraints: const BoxConstraints(minWidth: 44),
        decoration: BoxDecoration(
          color: c.studySoft,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(AppIcons.userCheck, size: 18, color: c.study),
            if (showLabel) ...[
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.study, fontWeight: AppType.weightSemiBold),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
