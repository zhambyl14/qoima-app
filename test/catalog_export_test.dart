import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:qoima/data/services/catalog_export.dart';
import 'package:qoima/data/services/import_parser.dart';

void main() {
  group('CSV ұяшығы', () {
    test('бөлгіш пен тырнақша қашырылады', () {
      expect(csvCell('Кеды'), 'Кеды');
      expect(csvCell('Кеды; белые'), '"Кеды; белые"');
      expect(csvCell('Кеды "Air"'), '"Кеды ""Air"""');
      expect(csvCell('екі\nжол'), '"екі\nжол"');
    });
    test('формула инъекциясы бейтараптандырылады', () {
      expect(csvCell('=HYPERLINK("http://x")'), startsWith('"\'='));
      expect(csvCell('+7 700'), "'+7 700");
      expect(csvCell('@admin'), "'@admin");
      expect(csvCell('-10%'), '-10%'); // минус — қалыпты мәтін
    });
  });

  final products = [
    {
      'id': 'p1',
      'name': 'Кеды "Air"; белые',
      'brand': 'Nike',
      'color': 'белый',
      'articul': 'QM-0000001',
      'category_key': 'shoes',
      'external_id': '00-01',
    },
    {'id': 'p2', 'name': 'Ремень', 'category_key': 'acc', 'articul': 'QM-0000002'},
    {'id': 'p3', 'name': 'Басқа қоймада', 'category_key': 'acc'},
  ];
  final batches = [
    {
      'id': 'b1',
      'product_id': 'p1',
      'date_arrived': '2026-10-01T00:00:00Z',
      'selling_price': 24000,
      'sizes_quantity': {'42': 1, '43': 2},
    },
    {
      'id': 'b2',
      'product_id': 'p1',
      'date_arrived': '2026-11-01T00:00:00Z',
      'selling_price': 25000,
      'sizes_quantity': {'42': 2, '41': 0},
    },
    {
      'id': 'b3',
      'product_id': 'p2',
      'date_arrived': '2026-11-01T00:00:00Z',
      'selling_price': 3000.5,
      'sizes_quantity': {'Один размер': 5},
    },
  ];

  List<ExportRow> rows() => buildExportRows(
        products: products,
        batches: batches,
        costByBatch: {'b1': 14000, 'b2': 15000, 'b3': 1200},
        barcodes: [
          {'product_id': 'p1', 'size': '42', 'barcode': '4600000000042'},
          {'product_id': 'p1', 'size': '', 'barcode': '4600000000011'},
          {'product_id': 'p2', 'size': '', 'barcode': '4600000000028'},
        ],
        categoryName: (k) => k == 'shoes' ? 'Обувь' : 'Аксессуары',
      );

  test('партиялар қосылады, баға/құн соңғы партиядан, өлшем ретімен', () {
    final r = rows();
    expect(r.map((e) => '${e.name}|${e.size}|${e.quantity}'), [
      'Кеды "Air"; белые|41|0',
      'Кеды "Air"; белые|42|3',
      'Кеды "Air"; белые|43|2',
      'Ремень|Один размер|5',
    ]);
    expect(r[1].price, 25000);
    expect(r[1].cost, 15000);
    expect(r[1].barcode, '4600000000042'); // өлшемнің өз коды
    expect(r[2].barcode, ''); // жалпы код өлшемді жолға жазылмайды
    expect(r[0].code, '00-01');
    expect(r.any((e) => e.name == 'Басқа қоймада'), isFalse);
  });

  test('экспорт → импорт: дерек өзгеріссіз қайтады', () {
    final bytes = buildCatalogCsv(rows());
    expect(bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
    expect(utf8.decode(bytes.sublist(3)).split('\r\n').first, kExportHeaders.join(';'));

    final table = parseImportFile(bytes);
    final mapping = guessMapping(table.headers);
    // Әр тақырыпты импорт таниды.
    expect(mapping.length, kExportHeaders.length);
    final built = buildImportItems(table, mapping);
    expect(built.items.length, 2);

    final kedy = built.items.first;
    expect(kedy.externalId, '00-01');
    expect(kedy.name, 'Кеды "Air"; белые');
    expect(kedy.articul, 'QM-0000001');
    expect(kedy.sizes, {'41': 0, '42': 3, '43': 2});
    expect(kedy.price, 25000);
    expect(kedy.cost, 15000);
    // Жалпы код өлшемдерге «жабыспайды» — тек өлшемнің өз коды қайтады.
    expect(kedy.barcodes, {'42': '4600000000042'});
    expect(kedy.barcode, '');
    expect(kedy.category, 'Обувь');

    final belt = built.items[1];
    expect(belt.sizes, {kImportOneSize: 5});
    expect(belt.barcode, '4600000000028'); // размерсіз тауарда жалпы код сақталады
    expect(belt.price, 3000.5);
    expect(built.totalQuantity, 10);
  });
}
