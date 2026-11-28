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

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Dialog(
      backgroundColor: c.surface,
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: AutofillGroup(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _isRegister ? 'Crear cuenta' : 'Iniciar sesión',
                          style: TextStyle(
                            color: c.ink,
                            fontSize: 22,
                            fontWeight: AppType.weightBold,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Cerrar',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(AppIcons.x, color: c.muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isRegister
                        ? 'Guarda tus salas y entra desde cualquier dispositivo. Sin cuenta puedes seguir usando StudyHub igual.'
                        : 'Entra para ver tus salas guardadas.',
                    style: TextStyle(
                      color: c.muted,
                      fontSize: AppType.sizeBody,
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (_isRegister) ...[
                    _Field(
                      controller: _name,
                      label: 'Tu nombre',
                      icon: AppIcons.user,
                      maxLength: _kMaxDisplayNameLength,
                      autofill: AutofillHints.nickname,
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Escribe tu nombre'
                          : null,
                    ),
                    const SizedBox(height: 12),
                  ],
                  _Field(
                    controller: _email,
                    label: 'Email',
                    icon: AppIcons.mail,
                    keyboardType: TextInputType.emailAddress,
                    autofill: AutofillHints.email,
                    validator: (v) {
                      final text = v?.trim() ?? '';
                      return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                              .hasMatch(text)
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
                    autofill: _isRegister
                        ? AutofillHints.newPassword
                        : AutofillHints.password,
                    onSubmitted: (_) => _submit(),
                    suffix: IconButton(
                      tooltip: _obscure
                          ? 'Mostrar contraseña'
                          : 'Ocultar contraseña',
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure ? AppIcons.eye : AppIcons.eyeOff,
                        size: 18,
                      ),
                    ),
                    validator: (v) {
                      final text = v ?? '';
                      if (_isRegister && text.length < 8)
                        return 'Mínimo 8 caracteres';
                      if (text.isEmpty) return 'Escribe tu contraseña';
                      return null;
                    },
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: c.error,
                        fontSize: AppType.sizeLabel,
                      ),
                    ),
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
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                              ),
                            )
                          : Text(_isRegister ? 'Crear cuenta' : 'Entrar'),
                    ),
                  ),
                  if (GoogleSignInButton.isAvailable) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(child: Divider(color: c.line)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text('o', style: TextStyle(color: c.muted)),
                        ),
                        Expanded(child: Divider(color: c.line)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    GoogleSignInButton(
                      onIdToken: _googleSignIn,
                      onError: (m) {
                        if (mounted) setState(() => _error = m);
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  const _LegalNotice(),
                  const SizedBox(height: 4),
                  if (widget.allowLogin)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _mode = _isRegister
                                  ? _AuthMode.login
                                  : _AuthMode.register;
                              _error = null;
                            }),
                      child: Text(
                        _isRegister
                            ? '¿Ya tienes cuenta? Inicia sesión'
                            : '¿No tienes cuenta? Crea una',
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
  });

  final TextEditingController controller;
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
