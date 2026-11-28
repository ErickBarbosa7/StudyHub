import 'package:flutter/widgets.dart';

const bool isAvailable = false;

Widget buildButton(
  BuildContext context, {
  required Future<void> Function(String idToken) onIdToken,
  void Function(String message)? onError,
}) =>
    const SizedBox.shrink();
