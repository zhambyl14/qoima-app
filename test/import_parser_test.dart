import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qoima/data/services/import_parser.dart';

Uint8List _xlsx(String sheetXml, {List<String> shared = const []}) {
  final sst = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8"?><sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">');
  for (final s in shared) {
    sst.write('<si><t>$s</t></si>');
  }
  sst.write('</sst>');
  final a = Archive();
  void add(String name, String body) {
    final b = utf8.encode(body);
    a.addFile(ArchiveFile(name, b.length, b));
  }

  add('xl/workbook.xml',
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="TDSheet" sheetId="1" r:id="rId7"/></sheets></workbook>');
  add('xl/_rels/workbook.xml.rels',
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId7" Type="x" Target="worksheets/list.xml"/></Relationships>');
  add('xl/sharedStrings.xml', sst.toString());
  add('xl/worksheets/list.xml',
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>$sheetXml</sheetData></worksheet>');
  return Uint8List.fromList(ZipEncoder().encode(a));
}

void main() {
  group('сан оқу', () {
    test('орысша пішім: бос орын мыңдық, үтір ондық', () {
      expect(parseImportNumber('25 000,50'), 25000.5);
      expect(parseImportNumber('25 000'), 25000);
      expect(parseImportNumber('1.234,5'), 1234.5);
      expect(parseImportNumber('1,234.5'), 1234.5);
      expect(parseImportNumber('15000 ₸'), 15000);
      expect(parseImportNumber('3 шт'), 3);
      expect(parseImportNumber(''), isNull);
      expect(parseImportNumber('жоқ'), isNull);
    });
  });

  group('баған тану', () {
    test('1С тақырыптары', () {
      expect(fieldForHeader('Номенклатура'), ImportField.name);
      expect(fieldForHeader('Наименование товара'), ImportField.name);
      expect(fieldForHeader('Код'), ImportField.code);
      expect(fieldForHeader('Код товара'), ImportField.code);
      expect(fieldForHeader('Штрихкод'), ImportField.barcode);
      expect(fieldForHeader('Артикул'), ImportField.articul);
      expect(fieldForHeader('Характеристика'), ImportField.size);
      expect(fieldForHeader('Размер'), ImportField.size);
      expect(fieldForHeader('Количество'), ImportField.quantity);
      expect(fieldForHeader('Свободный остаток'), ImportField.quantity);
      expect(fieldForHeader('Цена'), ImportField.price);
      expect(fieldForHeader('Розничная цена, тг.'), ImportField.price);
      expect(fieldForHeader('Цена закупки'), ImportField.cost);
      expect(fieldForHeader('Себестоимость'), ImportField.cost);
      expect(fieldForHeader('Группа товаров'), ImportField.category);
      expect(fieldForHeader('Вид номенклатуры'), ImportField.category);
      expect(fieldForHeader('Цвет'), ImportField.color);
      expect(fieldForHeader('Склад'), isNull);
      expect(fieldForHeader(''), isNull);
    });

    test('қазақша тақырыптар', () {
      expect(fieldForHeader('Атауы'), ImportField.name);
      expect(fieldForHeader('Саны'), ImportField.quantity);
      expect(fieldForHeader('Бағасы'), ImportField.price);
      expect(fieldForHeader('Өлшем'), ImportField.size);
      expect(fieldForHeader('Түсі'), ImportField.color);
    });

    test('бір өріске бірінші баған', () {
      final m = guessMapping(['Код', 'Наименование', 'Цена', 'Цена опт', 'Остаток']);
      expect(m[ImportField.code], 0);
      expect(m[ImportField.name], 1);
      expect(m[ImportField.price], 2);
      expect(m[ImportField.quantity], 4);
    });
  });

  group('CSV', () {
    test('нүктелі үтір, тырнақша, тақырып үстінде есеп атауы', () {
      const csv = 'Остатки товаров на 10.11.2026\r\n'
          '\r\n'
          'Код;Номенклатура;Характеристика;Остаток;Цена\r\n'
          '00-01;"Кроссовки ""Air""; белые";42;3;25 000,00\r\n'
          '00-01;"Кроссовки ""Air""; белые";43;2;25 000,00\r\n'
          '00-02;Ремень;;5;3000\r\n'
          'Итого;;;10;\r\n';
      final t = parseImportFile(Uint8List.fromList(utf8.encode(csv)));
      expect(t.headers, ['Код', 'Номенклатура', 'Характеристика', 'Остаток', 'Цена']);
      expect(t.rows.length, 4);
      final r = buildImportItems(t, guessMapping(t.headers));
      expect(r.items.length, 2);
      expect(r.skippedRows, 1);
      final a = r.items.first;
      expect(a.externalId, '00-01');
      expect(a.name, 'Кроссовки "Air"; белые');
      expect(a.sizes, {'42': 3, '43': 2});
      expect(a.price, 25000);
      expect(r.items[1].sizes, {kImportOneSize: 5});
      expect(r.totalQuantity, 10);
    });

    test('Windows-1251 кодировкасы', () {
      // «Код;Товар;Цена» / «1;Шапка;500» cp1251-де.
      final bytes = <int>[
        0xCA, 0xEE, 0xE4, 0x3B, 0xD2, 0xEE, 0xE2, 0xE0, 0xF0, 0x3B, 0xD6, 0xE5, 0xED, 0xE0, 0x0A, //
        0x31, 0x3B, 0xD8, 0xE0, 0xEF, 0xEA, 0xE0, 0x3B, 0x35, 0x30, 0x30, 0x0A,
      ];
      final t = parseImportFile(Uint8List.fromList(bytes));
      expect(t.headers, ['Код', 'Товар', 'Цена']);
      expect(t.rows.single, ['1', 'Шапка', '500']);
    });

    test('UTF-8 BOM және үтір бөлгіш', () {
      final bytes = [0xEF, 0xBB, 0xBF, ...utf8.encode('name,qty\nBelt,2\n')];
      final t = parseImportFile(Uint8List.fromList(bytes));
      expect(t.headers, ['name', 'qty']);
      final r = buildImportItems(t, guessMapping(t.headers));
      expect(r.items.single.sizes, {kImportOneSize: 2});
    });
  });

  group('XLSX', () {
    test('ортақ жолдар, сан, бос ұяшық, экспонента', () {
      final bytes = _xlsx(
        '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c><c r="C1" t="s"><v>2</v></c><c r="D1" t="s"><v>3</v></c><c r="E1" t="s"><v>4</v></c></row>'
        '<row r="2"><c r="A2" t="s"><v>5</v></c><c r="B2"><v>4.601234567890E12</v></c><c r="C2"><v>42</v></c><c r="D2"><v>3</v></c><c r="E2"><v>24999.999999999996</v></c></row>'
        '<row r="3"><c r="A3" t="inlineStr"><is><t>Ремень</t></is></c><c r="D3"><v>5.0</v></c><c r="E3"><v>3000</v></c></row>',
        shared: ['Наименование', 'Штрихкод', 'Размер', 'Количество', 'Цена', 'Кеды'],
      );
      final t = parseImportFile(bytes);
      expect(t.headers, ['Наименование', 'Штрихкод', 'Размер', 'Количество', 'Цена']);
      expect(t.rows[0], ['Кеды', '4601234567890', '42', '3', '25000']);
      expect(t.rows[1], ['Ремень', '', '', '5', '3000']);
      final r = buildImportItems(t, guessMapping(t.headers));
      expect(r.items[0].barcodes, {'42': '4601234567890'});
      expect(r.items[0].toJson()['sizes'], {'42': 3});
      expect(r.items[1].sizes, {kImportOneSize: 5});
    });

    test('ескі .xls анық қате береді', () {
      expect(
          () => parseImportFile(Uint8List.fromList([0xD0, 0xCF, 0x11, 0xE0, 0, 0])),
          throwsA(isA<ImportFormatException>().having((e) => e.code, 'code', 'xls')));
    });

    test('бүлінген zip', () {
      expect(() => parseImportFile(Uint8List.fromList([0x50, 0x4B, 3, 4, 9, 9, 9])),
          throwsA(isA<ImportFormatException>()));
    });
  });

  group('тауар жинау', () {
    test('кодсыз файл: аты+түсі бойынша топтайды, топ тақырыбын өткізеді', () {
      final t = tableFromRows([
        ['Наименование', 'Цвет', 'Размер', 'Остаток', 'Цена закупки', 'Цена'],
        ['Обувь', '', '', '', '', ''],
        ['Туфли', 'черный', '38.0', '1', '9000', '18000'],
        ['Туфли', 'черный', '39', '2', '9000', '18000'],
        ['Туфли', 'белый', '38', '-4', '', '19000'],
      ]);
      final r = buildImportItems(t, guessMapping(t.headers));
      expect(r.skippedRows, 1);
      expect(r.items.length, 2);
      expect(r.items[0].sizes, {'38': 1, '39': 2});
      expect(r.items[0].cost, 9000);
      expect(r.items[0].price, 18000);
      expect(r.items[1].sizes, {'38': 0}); // теріс қалдық → 0
      expect(r.items[1].toJson().containsKey('external_id'), isFalse);
    });

    test('саны бағаны жоқ → sizes жіберілмейді (тек каталог)', () {
      final t = tableFromRows([
        ['Код', 'Наименование', 'Цена'],
        ['7', 'Шарф', '4500'],
      ]);
      final r = buildImportItems(t, guessMapping(t.headers));
      expect(r.items.single.sizes, isNull);
      expect(r.items.single.toJson().containsKey('sizes'), isFalse);
    });
  });
}
