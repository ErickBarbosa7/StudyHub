import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studyhub/core/theme.dart';
import 'package:studyhub/data/services/auth_service.dart';
import 'package:studyhub/ui/widgets/account_button.dart';

Future<void> _pump(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        home: const Scaffold(body: Center(child: AccountButton())),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => AuthService.instance.user.value = null);

  testWidgets('invitado ve "Iniciar sesión" y abre el diálogo', (tester) async {
    SharedPreferences.setMockInitialValues({});
    AuthService.instance.user.value = const AuthUser(id: 'g1', kind: 'guest');
    await _pump(tester);

    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(find.text('Crear cuenta'), findsOneWidget);
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();
    expect(find.text('Entrar'), findsOneWidget);

    // Spec 011: pestañas "Iniciar sesión | Crear cuenta" en el diálogo.
    await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text('Crear cuenta')).first);
    await tester.pumpAndSettle();
    expect(find.text('Tu nombre'), findsOneWidget);
  });

  testWidgets('cuenta muestra su nombre y permite cerrar sesión', (tester) async {
    const user = AuthUser(id: 'a1', kind: 'account', email: 'ana@x.com', displayName: 'Ana');
    SharedPreferences.setMockInitialValues({'flutter.auth_user': jsonEncode(user.toJson())});
    AuthService.instance.user.value = user;
    await _pump(tester);

    expect(find.text('Ana'), findsOneWidget);
    await tester.tap(find.text('Ana'));
    await tester.pumpAndSettle();
    expect(find.text('Cerrar sesión'), findsOneWidget);
  });
}
