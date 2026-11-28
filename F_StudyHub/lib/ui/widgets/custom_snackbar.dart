import 'package:flutter/material.dart';

import '../../core/app_icons.dart';
import '../../core/theme.dart';

/// Ancho desde el que los avisos son "toasts" arriba a la derecha (escritorio).
/// Por debajo (tablet y móvil) se mantiene la barra inferior (spec 005).
const double kDesktopToastMinWidth = 1024;
const Duration _kToastDuration = Duration(milliseconds: 3500);

/// Aviso de texto simple (errores, confirmaciones). Mismo estilo que
/// [showCustomNotification]; en escritorio sale como toast.
void showAppMessage(
  BuildContext context,
  String message, {
  bool error = false,
}) {
  showCustomNotification(
    context,
    title: message,
    icon: error ? AppIcons.circleAlert : AppIcons.info,
    iconColor: error ? context.colors.error : null,
  );
}

void showCustomNotification(
  BuildContext context, {
  required String title,
  required IconData icon,
  Color? iconColor,
}) {
  final c = context.colors;
  if (MediaQuery.sizeOf(context).width >= kDesktopToastMinWidth) {
    _DesktopToast.show(
      context,
      title: title,
      icon: icon,
      iconColor: iconColor ?? c.study,
    );
    return;
  }
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.all(24),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      backgroundColor: c.snackBg,
      content: Row(
        children: [
          Icon(icon, color: iconColor ?? c.study, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: c.snackText,
                fontWeight: AppType.weightSemiBold,
                fontSize: 15,
              ),
            ),
          ),
        ],
      ),
      duration: const Duration(seconds: 3),
    ),
  );
}

/// Toast de escritorio: tarjeta compacta arriba a la derecha que entra
/// deslizándose, no tapa el contenido principal y se cierra sola o con ✕.
/// Solo uno a la vez: uno nuevo reemplaza al anterior.
class _DesktopToast extends StatefulWidget {
  const _DesktopToast({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.onDismissed,
  });

  final String title;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onDismissed;

  static OverlayEntry? _current;

  static void show(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Color iconColor,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    _current?.remove();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _DesktopToast(
        title: title,
        icon: icon,
        iconColor: iconColor,
        onDismissed: () {
          if (_current == entry) _current = null;
          if (entry.mounted) entry.remove();
        },
      ),
    );
    _current = entry;
    overlay.insert(entry);
  }

  @override
  State<_DesktopToast> createState() => _DesktopToastState();
}

class _DesktopToastState extends State<_DesktopToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    reverseDuration: const Duration(milliseconds: 160),
  )..forward();
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(_kToastDuration, _close);
  }

  Future<void> _close() async {
    if (_closing || !mounted) return;
    _closing = true;
    await _controller.reverse();
    widget.onDismissed();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    // Debajo del encabezado de la sala (80 px) para no tapar sus botones.
    return Positioned(
      top: 92,
      right: 24,
      child: SafeArea(
        child: FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0.15, 0),
              end: Offset.zero,
            ).animate(curved),
            child: Material(
              color: c.surface,
              elevation: 8,
              shadowColor: Colors.black26,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: c.line),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 280, maxWidth: 380),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: widget.iconColor.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          widget.icon,
                          size: 18,
                          color: widget.iconColor,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          widget.title,
                          style: TextStyle(
                            color: c.ink,
                            fontSize: AppType.sizeBody,
                            fontWeight: AppType.weightSemiBold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Cerrar',
                        visualDensity: VisualDensity.compact,
                        onPressed: _close,
                        icon: Icon(AppIcons.x, size: 16, color: c.muted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
