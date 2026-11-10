import 'package:flutter_test/flutter_test.dart';
import 'package:qoima/data/services/import_parser.dart';
import 'package:qoima/data/services/integration_service.dart';
import 'package:qoima/ui/admin/integration/import_labels.dart';
import 'package:qoima/ui/admin/integration/integration_screen.dart';
import 'package:qoima/ui/shared/barcode_scanner_screen.dart';

void main() {
  group('сканер мәнін тазалау', () {
    test('бос орын мен басқару таңбалары алынады', () {
      expect(cleanScannedCode(' 4601 2345\n'), '46012345');
      expect(cleanScannedCode('ABC-12\r'), 'ABC-12');
    });
    test('бос не тым ұзын → null', () {
      expect(cleanScannedCode(null), isNull);
      expect(cleanScannedCode('  \n'), isNull);
      expect(cleanScannedCode('1' * 65), isNull);
    });
  });

  group('штрих-код пішімі (сервердегі шектеумен бірдей)', () {
    test('жарамды', () {
      expect(IntegrationService.isValidBarcode('4601234567890'), isTrue);
      expect(IntegrationService.isValidBarcode('AB-12_x.9'), isTrue);
    });
    test('жарамсыз', () {
      expect(IntegrationService.isValidBarcode('12'), isFalse);
      expect(IntegrationService.isValidBarcode('460 123'), isFalse);
      expect(IntegrationService.isValidBarcode('код123'), isFalse);
      expect(IntegrationService.isValidBarcode('1' * 65), isFalse);
    });
  });

  group('импорт нәтижесі', () {
    test('бөліктер қосылады, қате индексі бөлік ығысуымен түзетіледі', () {
      final out = ImportOutcome()
        ..absorb({'total': 200, 'created': 190, 'updated': 10, 'errors': []})
        ..absorb({
          'total': 50,
          'created': 0,
          'updated': 48,
          'failed': 2,
          'warnings': [
            {'warning': 'reserved'}
          ],
          'errors': [
            {'index': 3, 'name': 'Кеды', 'error': 'warehouse_not_found'},
            {'index': 7, 'external_id': 'X', 'error': 'name_required'},
          ],
        }, offset: 200);
      expect(out.total, 250);
      expect(out.created, 190);
      expect(out.updated, 58);
      expect(out.failed, 2);
      expect(out.reservedWarnings, 1);
      expect(out.errors.map((e) => e.index), [203, 207]);
    });

    test('қолмен импортта расталмаған оқиға түзетуі өшірулі', () {
      final m = const ImportOptions(stockMode: 'add', warehouseId: 'w').toMap();
      expect(m['adjust_pending'], isFalse);
      expect(m['stock_mode'], 'add');
      expect(m['default_warehouse_id'], 'w');
      expect(m.containsKey('default_category_key'), isFalse);
    });
  });

  group('категория сәйкестігі', () {
    const names = {
      'shoes': ['Обувь', 'Аяқ киім'],
      'outer': ['Верхняя одежда', 'Сыртқы киім'],
    };
    test('кілт, орысша, қазақша — регистрге тәуелсіз', () {
      expect(matchCategoryKey('shoes', names), 'shoes');
      expect(matchCategoryKey(' обувь ', names), 'shoes');
      expect(matchCategoryKey('Сыртқы киім', names), 'outer');
    });
    test('белгісіз → бос (әдепкі категория қолданылады)', () {
      expect(matchCategoryKey('Прочее', names), '');
      expect(matchCategoryKey('', names), '');
    });
    test('JSON-ға категория кілті қосылады', () {
      final json = importItemsToJson(
          [ImportItem(name: 'Кеды', category: 'Обувь')], names);
      expect(json.single['category_key'], 'shoes');
    });
  });

  group('мәтіндер', () {
    test('әр баған өрісінің атауы бар', () {
      for (final f in ImportField.values) {
        expect(importFieldLabel(f), isNotEmpty);
      }
    });
    test('жол қателері адамға түсінікті', () {
      expect(importRowError('name_required'), isNot(contains('_')));
      expect(importRowError('warehouse_not_mapped:WH9'), isNot(contains('_')));
      expect(importRowError('қандай да бір sql қатесі'), isNot(contains('sql')));
    });
    test('қысқаша: размерлер мен баға', () {
      final s = importItemSummary(ImportItem(
          name: 'Кеды',
          externalId: '7',
          price: 25000,
          sizes: {'42': 3, '43': 2}));
      expect(s, contains('42×3'));
      expect(s, contains('25 000'));
    });
    test('бағдарламашыға нұсқаулықта мекенжай мен негізгі жолдар бар', () {
      final g = integrationGuideText('https://x.supabase.co/functions/v1/integration-api');
      expect(g, contains('https://x.supabase.co/functions/v1/integration-api'));
      for (final route in ['/ping', '/items', '/sales', '/events', '/events/ack']) {
        expect(g, contains(route));
      }
    });
    test('интеграция қателері', () {
      expect(integrationError(Exception('too_many_keys')), contains('5'));
      expect(integrationError(Exception('not_authorized')), isNotEmpty);
    });
  });
}
