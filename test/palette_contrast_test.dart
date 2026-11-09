// Әр палитрада (ескі/жаңа × күндізгі/түнгі) мәтін мен фон жұбының контрасты
// WCAG талабына сай ма — «көрінбейтін мәтін» багының алдын алу.
// Түсті өзгерткенде осы тест құласа — сол жұптағы мәтін оқылмайды деген сөз.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qoima/theme/qoima_design.dart';

double _lum(Color c) {
  double ch(double v) => v <= 0.03928
      ? v / 12.92
      : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double contrast(Color a, Color b) {
  final la = _lum(a), lb = _lum(b);
  final hi = math.max(la, lb), lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  const white = Color(0xFFFFFFFF);
  final palettes = {
    'classic': QPalette.classic,
    'emerald': QPalette.emerald,
    'classicNight': QPalette.classicNight,
    'emeraldNight': QPalette.emeraldNight,
  };

  for (final entry in palettes.entries) {
    final p = entry.value;
    group(entry.key, () {
      // (атауы, мәтін, фон, минимум)
      // 4.5 — қалыпты мәтін (AA); 3.0 — ірі/жуан мәтін, иконка, белгі.
      final pairs = <(String, Color, Color, double)>[
        ('ink / surface', p.ink, p.surface, 4.5),
        ('ink / bg', p.ink, p.bg, 4.5),
        ('ink2 / surface', p.ink2, p.surface, 4.5),
        ('ink2 / bg', p.ink2, p.bg, 4.5),
        ('ink3 / surface', p.ink3, p.surface, 3.0),
        ('greenDeep / greenTint', p.greenDeep, p.greenTint, 4.5),
        ('green / surface', p.green, p.surface, 3.0),
        ('white / cta', white, p.cta, 4.5),
        ('white / greenFill', white, p.greenFill, 3.0),
        ('white / inkFill', white, p.inkFill, 4.5),
        ('onPanel / panel', p.onPanel, p.panel, 4.5),
        ('white / grad start (тақырып)', white, p.grad.first, 4.5),
        ('white / grad end (ірі мәтін)', white, p.grad.last, 3.0),
        ('white / gradBtn end', white, p.gradBtn.last, 4.5),
        ('amberInk / amberTint', p.amberInk, p.amberTint, 4.5),
        ('redInk / redTint', p.redInk, p.redTint, 4.5),
        ('blueInk / blueTint', p.blueInk, p.blueTint, 4.5),
        ('purpleInk / purpleTint', p.purpleInk, p.purpleTint, 4.5),
        ('red / surface', p.red, p.surface, 3.0),
      ];
      for (final (name, fg, bg, min) in pairs) {
        test('$name ≥ $min', () {
          final c = contrast(fg, bg);
          expect(c, greaterThanOrEqualTo(min),
              reason: '$name контрасты ${c.toStringAsFixed(2)}');
        });
      }
    });
  }
}
