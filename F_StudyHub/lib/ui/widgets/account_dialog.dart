import 'confirm_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_icons.dart';
import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../data/services/auth_service.dart';
import '../../logic/auth_provider.dart';
import '../../logic/preferences_provider.dart';
import 'custom_snackbar.dart';
import 'package:url_launcher/url_launcher.dart';
import 'google_sign_in_button.dart';

const int _kMaxDisplayNameLength = 15;

enum _AuthMode { login, register }

/// Diálogo de iniciar sesión / crear cuenta (spec 001, Fase B). La cuenta es
/// opcional: cerrar el diálogo deja todo como invitado.
///
/// Con [allowLogin] en false solo se puede crear cuenta: dentro de una sala,
/// iniciar sesión cambiaría de identidad y sacaría al usuario de ella.
Future<void> showAccountDialog(
  BuildContext context, {
  bool startWithRegister = false,
  bool allowLogin = true,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _AccountDialog(
      initialMode: startWithRegister || !allowLogin
          ? _AuthMode.register
          : _AuthMode.login,
      allowLogin: allowLogin,
    ),
  );
}

class _AccountDialog extends ConsumerStatefulWidget {
  const _AccountDialog({required this.initialMode, required this.allowLogin});

  final _AuthMode initialMode;
  final bool allowLogin;

  @override
  ConsumerState<_AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends ConsumerState<_AccountDialog> {
  late _AuthMode _mode = widget.initialMode;
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  bool get _isRegister => _mode == _AuthMode.register;

  Future<void> _submit() async {
    if (_busy || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    final notifier = ref.read(authProvider.notifier);
    try {
      if (_isRegister) {
        await notifier.register(
          email: _email.text.trim(),
          password: _password.text,
          displayName: _name.text.trim(),
        );
        if (!mounted) return;
        Navigator.of(context).pop();
        _notify(context, 'Cuenta creada. ¡Bienvenido!', AppIcons.userCheck);
        return;
      }

      final result = await notifier.login(
        email: _email.text.trim(),
        password: _password.text,
      );
      await _afterLogin(result);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted)
        setState(() => _error = 'Algo salió mal. Inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Cierra el diálogo y, si el invitado tenía salas, ofrece pasarlas.
  Future<void> _afterLogin(LoginResult result) async {
    if (!mounted) return;
    final navigator = Navigator.of(context);
    final rootContext = navigator.context;
    navigator.pop();
    _notify(rootContext, 'Sesión iniciada', AppIcons.userCheck);
    final mergeToken = result.mergeToken;
    if (mergeToken != null && result.guestRooms > 0 && rootContext.mounted) {
      await _askMerge(rootContext, ref, result.guestRooms, mergeToken);
    }
  }

  /// Spec 008: el backend verifica el ID token y entra o crea la cuenta.
  Future<void> _googleSignIn(String idToken) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _afterLogin(await ref.read(authProvider.notifier).loginWithGoogle(idToken));
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Algo salió mal. Inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _switchMode(_AuthMode mode) {
    if (_busy || mode == _mode) return;
    setState(() {
      _mode = mode;
      _error = null;
    });
    _formKey.currentState?.reset();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final reduceMotion = ref.watch(preferencesProvider.select((p) => p.reduceMotion));
    final motion = reduceMotion ? Duration.zero : const Duration(milliseconds: 220);
    return Dialog(
      backgroundColor: c.surface,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 20, 24),
          child: AutofillGroup(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(isRegister: _isRegister),
                  const SizedBox(height: 20),
                  if (widget.allowLogin) ...[
                    _ModeTabs(
                      mode: _mode,
                      duration: motion,
                      onChanged: _busy ? null : _switchMode,
                    ),
                    const SizedBox(height: 20),
                  ],
                  if (GoogleSignInButton.isAvailable) ...[
                    GoogleSignInButton(
                      onIdToken: _googleSignIn,
                      onError: (m) {
                        if (mounted) setState(() => _error = m);
                      },
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(child: Divider(color: c.line)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            'o con tu email',
                            style: TextStyle(color: c.muted, fontSize: AppType.sizeLabel),
                          ),
                        ),
                        Expanded(child: Divider(color: c.line)),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                  AnimatedSize(
                    duration: motion,
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: _isRegister
                        ? Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _Field(
                              controller: _name,
                              label: 'Tu nombre',
                              icon: AppIcons.user,
                              maxLength: _kMaxDisplayNameLength,
                              autofill: AutofillHints.nickname,
                              validator: (v) =>
                                  (v == null || v.trim().isEmpty) ? 'Escribe tu nombre' : null,
                            ),
                          )
                        : const SizedBox(width: double.infinity),
                  ),
                  _Field(
                    controller: _email,
                    label: 'Email',
                    icon: AppIcons.mail,
                    keyboardType: TextInputType.emailAddress,
                    autofill: AutofillHints.email,
                    validator: (v) {
                      final text = v?.trim() ?? '';
                      return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)
                          ? null
                          : 'Email no válido';
                    },
                  ),
                  const SizedBox(height: 12),
                  _Field(
                    controller: _password,
                    label: 'Contraseña',
                    icon: AppIcons.lock,
                    obscure: _obscure,
                    helper: _isRegister ? 'Mínimo 8 caracteres' : null,
                    autofill: _isRegister ? AutofillHints.newPassword : AutofillHints.password,
                    onSubmitted: (_) => _submit(),
                    suffix: IconButton(
                      tooltip: _obscure ? 'Mostrar contraseña' : 'Ocultar contraseña',
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(_obscure ? AppIcons.eye : AppIcons.eyeOff, size: 18),
                    ),
                    validator: (v) {
                      final text = v ?? '';
                      if (text.isEmpty) return 'Escribe tu contraseña';
                      if (_isRegister && text.length < 8) return 'Mínimo 8 caracteres';
                      return null;
                    },
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    _ErrorBox(message: _error!),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2.5),
                            )
                          : Text(_isRegister ? 'Crear cuenta' : 'Entrar'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const _LegalNotice(),
                  const SizedBox(height: 6),
                  Text(
                    'También puedes seguir sin cuenta.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.muted, fontSize: AppType.sizeLabel),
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

/// Logo SH, título y texto corto según el modo.
class _Header extends StatelessWidget {
  const _Header({required this.isRegister});

  final bool isRegister;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c.brand, borderRadius: BorderRadius.circular(14)),
          child: Text(
            'SH',
            style: TextStyle(color: c.onAccent, fontWeight: AppType.weightBold, fontSize: 17),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isRegister ? 'Crea tu cuenta' : 'Bienvenido de nuevo',
                style: TextStyle(color: c.ink, fontSize: 21, fontWeight: AppType.weightBold),
              ),
              const SizedBox(height: 2),
              Text(
                isRegister
                    ? 'Guarda tus salas y entra desde cualquier dispositivo.'
                    : 'Entra para ver tus salas guardadas.',
                style: TextStyle(color: c.muted, fontSize: AppType.sizeLabel),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Cerrar',
          onPressed: () => Navigator.of(context).pop(),
          icon: Icon(AppIcons.x, color: c.muted),
        ),
      ],
    );
  }
}

/// Pestañas "Iniciar sesión | Crear cuenta" con indicador deslizante.
class _ModeTabs extends StatelessWidget {
  const _ModeTabs({required this.mode, required this.duration, required this.onChanged});

  final _AuthMode mode;
  final Duration duration;
  final ValueChanged<_AuthMode>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final register = mode == _AuthMode.register;
    Widget tab(String label, _AuthMode value) {
      final selected = mode == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onChanged == null ? null : () => onChanged!(value),
            child: Center(
              child: AnimatedDefaultTextStyle(
                duration: duration,
                style: TextStyle(
                  color: selected ? c.ink : c.muted,
                  fontWeight: selected ? AppType.weightBold : AppType.weightSemiBold,
                  fontSize: AppType.sizeBody,
                ),
                child: Text(label),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(18)),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: duration,
            curve: Curves.easeOutCubic,
            alignment: register ? Alignment.centerRight : Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [BoxShadow(color: c.shadow, blurRadius: 8, offset: const Offset(0, 2))],
                ),
              ),
            ),
          ),
          Row(
            children: [
              tab('Iniciar sesión', _AuthMode.login),
              tab('Crear cuenta', _AuthMode.register),
            ],
          ),
        ],
      ),
    );
  }
}

/// Error con icono, en un recuadro suave.
class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.errorSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.errorLine),
      ),
      child: Row(
        children: [
          Icon(AppIcons.circleAlert, color: c.error, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: TextStyle(color: c.error, fontSize: AppType.sizeLabel)),
          ),
        ],
      ),
    );
  }
}

/// "Al continuar aceptas los Términos y el Aviso de privacidad", con enlaces.
class _LegalNotice extends StatefulWidget {
  const _LegalNotice();

  @override
  State<_LegalNotice> createState() => _LegalNoticeState();
}

class _LegalNoticeState extends State<_LegalNotice> {
  late final TapGestureRecognizer _terms = TapGestureRecognizer()..onTap = () => _open(kTermsUrl);
  late final TapGestureRecognizer _privacy = TapGestureRecognizer()..onTap = () => _open(kPrivacyUrl);

  static void _open(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication, webOnlyWindowName: '_blank');

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final link = TextStyle(color: c.ink, decoration: TextDecoration.underline);
    return Text.rich(
      TextSpan(
        style: TextStyle(color: c.muted, fontSize: AppType.sizeLabel),
        children: [
          const TextSpan(text: 'Al continuar aceptas los '),
          TextSpan(text: 'Términos y condiciones', style: link, recognizer: _terms),
          const TextSpan(text: ' y el '),
          TextSpan(text: 'Aviso de privacidad', style: link, recognizer: _privacy),
          const TextSpan(text: '.'),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}

void _notify(BuildContext context, String title, IconData icon) {
  if (context.mounted)
    showCustomNotification(context, title: title, icon: icon);
}

/// Pregunta si pasar a la cuenta las salas creadas como invitado (spec 001).
Future<void> _askMerge(
  BuildContext context,
  WidgetRef ref,
  int rooms,
  String mergeToken,
) async {
  final accept = await showConfirmDialog(
    context,
    title: '¿Pasar tus salas a tu cuenta?',
    message: rooms == 1
        ? 'Creaste 1 sala como invitado. Si la pasas a tu cuenta, no se borrará y podrás verla desde cualquier dispositivo.'
        : 'Creaste $rooms salas como invitado. Si las pasas a tu cuenta, no se borrarán y podrás verlas desde cualquier dispositivo.',
    confirmLabel: 'Sí, pasarlas',
    cancelLabel: 'No, dejarlas',
  );
  if (!accept) return;
  try {
    final merged = await ref.read(authProvider.notifier).mergeGuest(mergeToken);
    if (context.mounted) {
      _notify(
        context,
        merged == 1
            ? '1 sala pasó a tu cuenta'
            : '$merged salas pasaron a tu cuenta',
        AppIcons.check,
      );
    }
  } on AuthException catch (e) {
    if (context.mounted) _notify(context, e.message, AppIcons.circleAlert);
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    required this.icon,
    this.validator,
    this.keyboardType,
    this.obscure = false,
    this.maxLength,
    this.autofill,
    this.suffix,
    this.onSubmitted,
    this.helper,
  });

  final TextEditingController controller;
  final String? helper;
  final String label;
  final IconData icon;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final bool obscure;
  final int? maxLength;
  final String? autofill;
  final Widget? suffix;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final radius = BorderRadius.circular(18);
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: keyboardType,
      obscureText: obscure,
      maxLength: maxLength,
      maxLengthEnforcement: maxLength != null
          ? MaxLengthEnforcement.enforced
          : null,
      autofillHints: autofill == null ? null : [autofill!],
      onFieldSubmitted: onSubmitted,
      style: TextStyle(color: c.ink),
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        helperStyle: TextStyle(color: c.muted),
        counterText: '',
        labelStyle: TextStyle(color: c.muted),
        prefixIcon: Icon(icon, color: c.study, size: 20),
        suffixIcon: suffix,
        filled: true,
        fillColor: c.bg,
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: c.study, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: c.error),
        ),
      ),
    );
  }
}
