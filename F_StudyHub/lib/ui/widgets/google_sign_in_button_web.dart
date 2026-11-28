import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_web/web_only.dart' as web;

import '../../core/constants.dart';

bool get isAvailable => kGoogleClientId.isNotEmpty;

Future<void>? _initialized;

/// GIS solo se inicializa una vez por página.
Future<void> _ensureInitialized() =>
    _initialized ??= GoogleSignIn.instance.initialize(clientId: kGoogleClientId);

Widget buildButton(
  BuildContext context, {
  required Future<void> Function(String idToken) onIdToken,
  void Function(String message)? onError,
}) {
  if (!isAvailable) return const SizedBox.shrink();
  return _GoogleButton(onIdToken: onIdToken, onError: onError);
}

class _GoogleButton extends StatefulWidget {
  const _GoogleButton({required this.onIdToken, this.onError});

  final Future<void> Function(String idToken) onIdToken;
  final void Function(String message)? onError;

  @override
  State<_GoogleButton> createState() => _GoogleButtonState();
}

class _GoogleButtonState extends State<_GoogleButton> {
  StreamSubscription<GoogleSignInAuthenticationEvent>? _sub;
  late final Future<void> _ready = _ensureInitialized();

  @override
  void initState() {
    super.initState();
    _ready.then((_) {
      if (!mounted) return;
      _sub = GoogleSignIn.instance.authenticationEvents.listen(
        _onEvent,
        onError: (Object _) => widget.onError?.call('No se pudo iniciar sesión con Google.'),
      );
    }).catchError((Object _) {
      widget.onError?.call('Google no está disponible ahora.');
    });
  }

  Future<void> _onEvent(GoogleSignInAuthenticationEvent event) async {
    if (event is! GoogleSignInAuthenticationEventSignIn) return;
    final idToken = event.user.authentication.idToken;
    if (idToken == null) {
      widget.onError?.call('Google no devolvió credenciales.');
      return;
    }
    await widget.onIdToken(idToken);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return FutureBuilder<void>(
      future: _ready,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done || snap.hasError) {
          return const SizedBox(height: 44);
        }
        return LayoutBuilder(
          builder: (context, constraints) => SizedBox(
            height: 44,
            child: Center(
              child: web.renderButton(
                configuration: web.GSIButtonConfiguration(
                  type: web.GSIButtonType.standard,
                  theme: dark ? web.GSIButtonTheme.filledBlack : web.GSIButtonTheme.outline,
                  size: web.GSIButtonSize.large,
                  text: web.GSIButtonText.continueWith,
                  shape: web.GSIButtonShape.pill,
                  locale: 'es',
                  // GIS acepta máximo 400 px.
                  minimumWidth: constraints.maxWidth.clamp(200, 400).toDouble(),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
