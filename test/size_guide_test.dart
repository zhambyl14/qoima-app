import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qoima/core/size_guide.dart';
import 'package:qoima/data/models/category_data.dart';
import 'package:qoima/ui/client/size_guide_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('кесте таңдау', () {
    test('киім мен аяқ киімде бар, басқасында жоқ', () {
      expect(sizeGuideFor('shoes')!.kind, SizeGuideKind.shoes);
      expect(sizeGuideFor('tshirt')!.kind, SizeGuideKind.tops);
      expect(sizeGuideFor('outer')!.kind, SizeGuideKind.tops);
      expect(sizeGuideFor('pants')!.kind, SizeGuideKind.pants);
      expect(sizeGuideFor('phones'), isNull);
      expect(sizeGuideFor('acc'), isNull);
    });

    test('кесте өлшемдері категорияның стандартты өлшемдерін қамтиды', () {
      for (final key in ['shoes', 'tshirt', 'outer', 'pants', 'dress']) {
        final guide = sizeGuideFor(key)!;
        final known = {for (final r in guide.rows) r.size};
        final std = categoryByKey(key).sizes;
        expect(known.containsAll(std), isTrue, reason: '$key: $std');
      }
    });

    test('дүкен басқа өлшем жүйесін қолданса кесте көрсетілмейді', () {
      final shoes = sizeGuideFor('shoes')!;
      expect(sizeGuideApplies(shoes, ['41', '42']), isTrue);
      expect(sizeGuideApplies(shoes, ['S', 'M']), isFalse);
      expect(sizeGuideApplies(shoes, ['Один размер']), isFalse);
    });
  });

  group('ұсыныс', () {
    test('аяқ киім: аралыққа түссе үлкен өлшем', () {
      final g = sizeGuideFor('shoes')!;
      expect(g.recommend(27), '42');
      expect(g.recommend(24.2), '38'); // 23.5 (37) пен 24.5 (38) арасы → 38
      expect(g.recommend(22.2), '35'); // өлшеу қателігі шегінде
      expect(g.recommend(29.5), '46');
    });
    test('кестеден тыс → null', () {
      final g = sizeGuideFor('shoes')!;
      expect(g.recommend(20), isNull);
      expect(g.recommend(31), isNull);
      expect(g.recommend(0), isNull);
      expect(g.recommend(double.nan), isNull);
    });
    test('киім: кеуде айналымы', () {
      final g = sizeGuideFor('tshirt')!;
      expect(g.recommend(84), 'XS');
      expect(g.recommend(95), 'M');
      expect(g.recommend(116), 'XXL');
      expect(g.recommend(130), isNull);
    });
    test('шалбар: бел айналымы', () {
      final g = sizeGuideFor('pants')!;
      expect(g.recommend(81), '32');
      expect(g.recommend(73.5), '30'); // аралық саңылауы → үлкені
    });
    test('жолдар өсу ретімен, аралықтар қабаттаспайды', () {
      for (final key in ['shoes', 'tshirt', 'pants']) {
        final rows = sizeGuideFor(key)!.rows;
        for (var i = 1; i < rows.length; i++) {
          expect(rows[i].minCm, greaterThanOrEqualTo(rows[i - 1].maxCm),
              reason: '$key ${rows[i].size}');
        }
      }
    });
  });

  group('тауар бетіндегі жол', () {
    Future<void> pump(WidgetTester tester,
        {required String category,
        required Map<String, int> sizes,
        ValueChanged<String>? onPick}) =>
        tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SizeGuideHint(
                categoryKey: category, sizes: sizes, onPick: onPick ?? (_) {}),
          ),
        ));

    testWidgets('сақталған өлшем жоқ: «таңдап беру» ғана', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await pump(tester, category: 'shoes', sizes: {'41': 1, '42': 2});
      await tester.pumpAndSettle();
      expect(find.text('Подобрать размер'), findsOneWidget);
      expect(find.textContaining('подойдёт'), findsNothing);
    });

    testWidgets('сақталған өлшем: ұсыныс шығады, басқанда таңдалады',
        (tester) async {
      SharedPreferences.setMockInitialValues(
          {sizeGuidePrefKey(SizeGuideKind.shoes): 27.0});
      String? picked;
      await pump(tester,
          category: 'shoes',
          sizes: {'41': 1, '42': 2},
          onPick: (s) => picked = s);
      await tester.pumpAndSettle();
      expect(find.text('Вам подойдёт 42'), findsOneWidget);
      await tester.tap(find.text('Вам подойдёт 42'));
      expect(picked, '42');
    });

    testWidgets('өлшем біткен болса — таңдалмайды, солай деп жазылады',
        (tester) async {
      SharedPreferences.setMockInitialValues(
          {sizeGuidePrefKey(SizeGuideKind.shoes): 27.0});
      String? picked;
      await pump(tester,
          category: 'shoes',
          sizes: {'41': 1, '42': 0},
          onPick: (s) => picked = s);
      await tester.pumpAndSettle();
      expect(find.textContaining('закончился'), findsOneWidget);
      await tester.tap(find.textContaining('закончился'));
      expect(picked, isNull);
    });

    testWidgets('кестесі жоқ категорияда жол мүлде жоқ', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await pump(tester, category: 'phones', sizes: {'Один размер': 3});
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.straighten_rounded), findsNothing);
    });

    testWidgets('парақ: мән енгізгенде өлшем ұсынылып, сақталады',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      String? picked;
      await pump(tester,
          category: 'shoes',
          sizes: {'41': 1, '42': 2},
          onPick: (s) => picked = s);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Подобрать размер'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '27');
      await tester.pumpAndSettle();
      expect(find.text('Ваш размер: 42'), findsOneWidget);
      await tester.ensureVisible(find.text('Запомнить мой размер'));
      await tester.tap(find.text('Запомнить мой размер'));
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getDouble(sizeGuidePrefKey(SizeGuideKind.shoes)), 27.0);
      expect(picked, '42');
      expect(find.text('Вам подойдёт 42'), findsOneWidget);
    });
  });
}
