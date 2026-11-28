import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyhub/core/theme.dart';

/// Contraste WCAG 2.x entre dos colores opacos.
double contrast(Color a, Color b) {
  double lum(Color c) {
    double ch(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  final la = lum(a), lb = lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  final palettes = {
    'Blanca': AppColors.light,
    'Negra': AppColors.black,
    'Vino': AppColors.wine,
  };

  for (final entry in palettes.entries) {
    final c = entry.value;
    group('Paleta ${entry.key}', () {
      test('texto principal legible (≥ 7:1, AAA)', () {
        expect(contrast(c.ink, c.bg), greaterThanOrEqualTo(7));
        expect(contrast(c.ink, c.surface), greaterThanOrEqualTo(7));
      });

      test('texto secundario legible (≥ 4.5:1, AA)', () {
        expect(contrast(c.muted, c.bg), greaterThanOrEqualTo(4.5));
        expect(contrast(c.muted, c.surface), greaterThanOrEqualTo(4.5));
      });

      test('botón principal: texto sobre acento (≥ 4.5:1)', () {
        expect(contrast(c.onAccent, c.study), greaterThanOrEqualTo(4.5));
      });

      test('acentos y error visibles sobre la tarjeta (≥ 3:1, UI)', () {
        for (final color in [c.study, c.rest, c.longRest, c.error, c.helpFg]) {
          expect(contrast(color, c.surface), greaterThanOrEqualTo(3));
        }
      });

      test('acentos sobre sus fondos suaves (≥ 3:1)', () {
        expect(contrast(c.study, c.studySoft), greaterThanOrEqualTo(3));
        expect(contrast(c.error, c.errorSoft), greaterThanOrEqualTo(3));
        expect(contrast(c.helpFg, c.helpSoft), greaterThanOrEqualTo(3));
        expect(contrast(c.chatFg, c.chatSoft), greaterThanOrEqualTo(3));
      });

      test('avisos: texto sobre su fondo (≥ 4.5:1)', () {
        expect(contrast(c.snackText, c.snackBg), greaterThanOrEqualTo(4.5));
      });
    });
  }

  test('en Vino el error se distingue del acento', () {
    final hueGap = (HSVColor.fromColor(AppColors.wine.error).hue -
            HSVColor.fromColor(AppColors.wine.study).hue)
        .abs();
    expect(math.min(hueGap, 360 - hueGap), greaterThan(20));
  });
}
