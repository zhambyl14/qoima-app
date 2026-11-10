import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:qoima/theme/app_theme.dart';
import 'package:qoima/theme/qoima_design.dart';

/// Тар экранда (320px) негізгі дизайн виджеттері RenderFlex overflow-сыз
/// салынады. Бұрынғы `QoimaApp`-ты тікелей көтеретін smoke-тест Supabase/
/// provider-сіз әрқашан құлайтын, сондықтан осымен ауыстырылды.
void main() {
  testWidgets('QGradientHeader + QPrimaryButton 320px-та толмайды',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.theme,
      home: Scaffold(
        body: Column(children: [
          const QGradientHeader(
            title: 'Өте ұзын тақырып — тар экранда да сыйып тұруы керек',
            subtitle: 'Қосымша жол',
            showBack: true,
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: QPrimaryButton(
              label: 'Сатып алу · 1 234 567 ₸',
              onPressed: () {},
            ),
          ),
        ]),
      ),
    ));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(QPrimaryButton), findsOneWidget);
  });
}
