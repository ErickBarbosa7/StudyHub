import 'package:flutter/widgets.dart';

import 'google_sign_in_button_stub.dart'
    if (dart.library.js_interop) 'google_sign_in_button_web.dart' as impl;

/// Botón oficial "Continuar con Google" (spec 008). Solo existe en web; en
/// otras plataformas, o sin `GOOGLE_CLIENT_ID`, no pinta nada.
///
/// [onIdToken] recibe el ID token de Google para enviarlo al backend.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({super.key, required this.onIdToken, this.onError});

  final Future<void> Function(String idToken) onIdToken;
  final void Function(String message)? onError;

  /// `true` si en esta plataforma y build hay botón de Google.
  static bool get isAvailable => impl.isAvailable;

  @override
  Widget build(BuildContext context) =>
      impl.buildButton(context, onIdToken: onIdToken, onError: onError);
}
