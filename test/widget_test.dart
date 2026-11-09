// Дизайн жүйесінің түтін тесті: әр палитрада (ескі/жаңа × күндізгі/түнгі)
// негізгі виджеттер ТАР экранда (320px — кішкентай телефон немесе «Экран
// өлшемі: үлкен» баптауы) қатесіз салынады. Flutter тесттерінде мәтін/жол
// сыймай кетуі (RenderFlex overflow) қате ретінде ұсталады — яғни бұл тест
// «шрифт үлкейгенде интерфейс бұзылады» багының алдын алады.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qoima/theme/app_theme.dart';
import 'package:qoima/theme/qoima_design.dart';
import 'package:qoima/theme/qoima_icons.dart';
import 'package:qoima/ui/shared/store_logo.dart';

Widget _sample() => MaterialApp(
      theme: AppTheme.theme,
      home: Scaffold(
        backgroundColor: cBg,
        body: Column(children: [
          const QGradientHeader(
            title: 'Тапсырыстар және қайтарулар тізімі',
            subtitle: 'Бүгінгі барлық онлайн тапсырыстар',
            showBack: true,
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final k in QIconKind.values)
                  QIcon(k, color: cGreen, active: k == QIconKind.yurt),
              ]),
              const SizedBox(height: 12),
              const Row(children: [
                StoreLogo(name: 'Maga', logoUrl: '', size: 40),
                SizedBox(width: 8),
                Expanded(child: Text('Өте ұзын дүкен атауы, бір жолға сыймайды')),
              ]),
              const SizedBox(height: 12),
              QPrimaryButton(
                  label: 'Сатып алу · 1 234 567 ₸', onPressed: () {}),
            ]),
          ),
        ]),
      ),
    );

void main() {
  final cases = {
    'classic': (QDesign.classic, false),
    'emerald': (QDesign.emerald, false),
    'classicNight': (QDesign.classic, true),
    'emeraldNight': (QDesign.emerald, true),
  };

  for (final c in cases.entries) {
    testWidgets('${c.key}: 320px тар экранда қатесіз салынады', (tester) async {
      QTheme.apply(design: c.value.$1, night: c.value.$2);
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_sample());
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byType(QIcon), findsNWidgets(QIconKind.values.length));
      // Палитра шын ауысты ма
      expect(cBg, QPalette.of(c.value.$1, night: c.value.$2).bg);
    });
  }

  test('QTheme.apply revision-ды арттырады (MaterialApp қайта құрылады)', () {
    final before = QTheme.revision;
    QTheme.apply(design: QDesign.classic, night: false);
    expect(QTheme.revision, before + 1);
    expect(QTheme.isV2, isFalse);
    QTheme.apply(design: QDesign.emerald, night: true);
    expect(QTheme.isV2, isTrue);
    expect(QTheme.isDark, isTrue);
    QTheme.apply(design: QDesign.emerald, night: false);
  });
}
