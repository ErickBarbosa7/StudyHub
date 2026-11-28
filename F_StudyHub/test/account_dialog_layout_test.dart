import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyhub/core/theme.dart';
import 'package:studyhub/ui/widgets/account_dialog.dart';

void main() {
  for (final width in [360.0, 1280.0]) {
    for (final register in [false, true]) {
      testWidgets('sin overflow a $width px (register: $register)', (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(ProviderScope(
          child: MaterialApp(
            theme: buildTheme(),
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => showAccountDialog(context, startWithRegister: register),
                child: const Text('abrir'),
              ),
            ),
          ),
        ));
        await tester.tap(find.text('abrir'));
        await tester.pumpAndSettle();
        expect(find.text('Crear cuenta'), findsWidgets);
        await tester.tap(find.text(register ? 'Iniciar sesión' : 'Crear cuenta').first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
