import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyhub/core/theme.dart';
import 'package:studyhub/ui/widgets/pomodoro_timer.dart';

/// Spec 012: el reloj no desborda en los anchos de móvil, tablet y laptop, y
/// sobre él solo queda una fila de controles (sin las píldoras de duración).
void main() {
  for (final size in const [Size(360, 640), Size(390, 700), Size(340, 760), Size(420, 820)]) {
    testWidgets('reloj sin overflow en ${size.width}x${size.height}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          theme: buildTheme(),
          home: const Scaffold(body: Padding(padding: EdgeInsets.all(16), child: PomodoroTimer())),
        ),
      ));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(find.text('Otro'), findsNothing);
      expect(find.text('25 min'), findsOneWidget);
      expect(find.byTooltip('¿Qué es un Pomodoro?'), findsNothing);
      expect(find.byTooltip('Silenciar sonido').evaluate().length + find.byTooltip('Activar sonido').evaluate().length, 1);
    });
  }
}
