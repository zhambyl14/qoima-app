import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Тауар импорты: Excel (.xlsx) / CSV файлын оқып, [ImportItem] тізіміне
/// айналдырады. Таза Dart — желі де, UI де жоқ (тесттеледі).
///
/// 1С-тен «Сохранить как → xlsx» не CSV арқылы шығарылған қалдық/прайс
/// есептеріне бейімделген:
///  • тақырып жолы бірінші жолда болмауы мүмкін (үстінде есеп атауы тұрады);
///  • бір тауар бірнеше жол болады (әр размер/характеристика — бөлек жол);
///  • сандар «25 000,50» түрінде, CSV көбіне Windows-1251 кодировкасында.

/// Файл бағанының мағынасы.
enum ImportField {
  name,
  code,
  articul,
  barcode,
  size,
  quantity,
  price,
  cost,
  brand,
  color,
  category,
}

/// Размерсіз тауардың размер кілті (category_data.dart-тағымен бірдей,
/// сервердегі 0091 `c_one_size`-пен де).
const String kImportOneSize = 'Один размер';

class ImportFormatException implements Exception {
  /// `xls` — ескі бинарлы Excel; `empty` — бос файл; `broken` — оқылмады;
  /// `too_big` — тым үлкен.
  final String code;
  const ImportFormatException(this.code);
  @override
  String toString() => 'ImportFormatException($code)';
}

/// Оқылған кесте: тақырып + дерек жолдары (бәрі мәтін).
class ImportTable {
  final List<String> headers;
  final List<List<String>> rows;
  const ImportTable(this.headers, this.rows);

  int get columnCount => headers.length;
}

class ImportItem {
  final String externalId;
  final String name;
  final String articul;
  final String brand;
  final String color;
  final String category;
  String barcode;
  double? price;
  double? cost;

  /// null — файлда саны бағаны жоқ (тек каталог/баға).
  Map<String, int>? sizes;
  final Map<String, String> barcodes = {};

  ImportItem({
    this.externalId = '',
    required this.name,
    this.articul = '',
    this.brand = '',
    this.color = '',
    this.category = '',
    this.barcode = '',
    this.price,
    this.cost,
    this.sizes,
  });

  int get totalQuantity =>
      sizes?.values.fold<int>(0, (a, b) => a + b) ?? 0;

  /// `integration_apply_items` (0091) күтетін пішін. [categoryKey] — файлдағы
  /// категория мәтінінен табылған кілт (табылмаса жіберілмейді → әдепкі).
  Map<String, dynamic> toJson({String categoryKey = ''}) => {
        if (externalId.isNotEmpty) 'external_id': externalId,
        'name': name,
        if (articul.isNotEmpty) 'articul': articul,
        if (brand.isNotEmpty) 'brand': brand,
        if (color.isNotEmpty) 'color': color,
        if (categoryKey.isNotEmpty) 'category_key': categoryKey,
        if (barcode.isNotEmpty) 'barcode': barcode,
        if (barcodes.isNotEmpty) 'barcodes': barcodes,
        if (price != null) 'price': price,
        if (cost != null) 'cost': cost,
        if (sizes != null) 'sizes': sizes,
      };
}

class ImportBuildResult {
  final List<ImportItem> items;

  /// Өткізіліп жіберілген жолдар (бос, топ тақырыбы, «Итого»).
  final int skippedRows;
  const ImportBuildResult(this.items, this.skippedRows);

  int get totalQuantity => items.fold(0, (a, i) => a + i.totalQuantity);
}

// ── Файлды оқу ───────────────────────────────────────────────────────────────

const int _kMaxRows = 20000;
const int _kMaxCols = 60;
const int _kMaxBytes = 15 * 1024 * 1024;

/// Байттардан кесте оқиды (пішімі мазмұнынан анықталады, кеңейтімнен емес).
ImportTable parseImportFile(Uint8List bytes) {
  if (bytes.isEmpty) throw const ImportFormatException('empty');
  if (bytes.length > _kMaxBytes) throw const ImportFormatException('too_big');
  final List<List<String>> raw;
  if (bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
    raw = _readXlsx(bytes);
  } else if (bytes.length > 4 &&
      bytes[0] == 0xD0 &&
      bytes[1] == 0xCF &&
      bytes[2] == 0x11 &&
      bytes[3] == 0xE0) {
    throw const ImportFormatException('xls');
  } else {
    raw = parseCsvText(decodeImportText(bytes));
  }
  return tableFromRows(raw);
}

/// Шикі жолдардан тақырыпты тауып, кестеге айналдырады.
ImportTable tableFromRows(List<List<String>> raw) {
  final rows = raw
      .map((r) => r.map((c) => c.trim()).toList())
      .where((r) => r.any((c) => c.isNotEmpty))
      .toList();
  if (rows.isEmpty) throw const ImportFormatException('empty');

  // Тақырып: алғашқы 30 жолдың ішінде ≥2 таныс баған атауы бар бірінші жол.
  var headerAt = 0;
  final scan = rows.length < 30 ? rows.length : 30;
  for (var i = 0; i < scan; i++) {
    final hits = rows[i].where((c) => fieldForHeader(c) != null).length;
    if (hits >= 2) {
      headerAt = i;
      break;
    }
  }
  var width = 0;
  for (var i = headerAt; i < rows.length; i++) {
    if (rows[i].length > width) width = rows[i].length;
  }
  if (width > _kMaxCols) width = _kMaxCols;

  List<String> fit(List<String> r) =>
      List<String>.generate(width, (i) => i < r.length ? r[i] : '');

  final headers = fit(rows[headerAt]);
  final data = <List<String>>[];
  for (var i = headerAt + 1; i < rows.length && data.length < _kMaxRows; i++) {
    data.add(fit(rows[i]));
  }
  return ImportTable(headers, data);
}

/// UTF-8 (BOM-мен не онсыз) → әйтпесе Windows-1251.
String decodeImportText(Uint8List bytes) {
  var start = 0;
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    start = 3;
  }
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    // UTF-16 LE (Excel «Unicode мәтін»).
    final codes = <int>[];
    for (var i = 2; i + 1 < bytes.length; i += 2) {
      codes.add(bytes[i] | (bytes[i + 1] << 8));
    }
    return String.fromCharCodes(codes);
  }
  final body = start == 0 ? bytes : Uint8List.sublistView(bytes, start);
  try {
    return utf8.decode(body);
  } on FormatException {
    return _decodeCp1251(body);
  }
}

// Windows-1251-дің 0x80–0xBF аралығы (0xC0–0xFF — А..я, есептеледі).
const List<int> _cp1251High = [
  0x0402, 0x0403, 0x201A, 0x0453, 0x201E, 0x2026, 0x2020, 0x2021, //
  0x20AC, 0x2030, 0x0409, 0x2039, 0x040A, 0x040C, 0x040B, 0x040F,
  0x0452, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
  0x0098, 0x2122, 0x0459, 0x203A, 0x045A, 0x045C, 0x045B, 0x045F,
  0x00A0, 0x040E, 0x045E, 0x0408, 0x00A4, 0x0490, 0x00A6, 0x00A7,
  0x0401, 0x00A9, 0x0404, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x0407,
  0x00B0, 0x00B1, 0x0406, 0x0456, 0x0491, 0x00B5, 0x00B6, 0x00B7,
  0x0451, 0x2116, 0x0454, 0x00BB, 0x0458, 0x0405, 0x0455, 0x0457,
];

String _decodeCp1251(Uint8List bytes) {
  final sb = StringBuffer();
  for (final b in bytes) {
    if (b < 0x80) {
      sb.writeCharCode(b);
    } else if (b >= 0xC0) {
      sb.writeCharCode(0x0410 + (b - 0xC0));
    } else {
      sb.writeCharCode(_cp1251High[b - 0x80]);
    }
  }
  return sb.toString();
}

/// CSV мәтінін жолдарға бөледі. Бөлгіш (`;` `,` таб) автоматты анықталады;
/// тырнақша ішіндегі бөлгіш пен жол үзілімі сақталады.
List<List<String>> parseCsvText(String text) {
  final delimiter = _detectDelimiter(text);
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  var i = 0;
  void endCell() {
    row.add(cell.toString());
    cell.clear();
  }

  void endRow() {
    endCell();
    rows.add(row);
    row = <String>[];
  }

  while (i < text.length && rows.length <= _kMaxRows + 40) {
    final ch = text[i];
    if (quoted) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(ch);
      }
    } else if (ch == '"' && cell.isEmpty) {
      quoted = true;
    } else if (ch == delimiter) {
      endCell();
    } else if (ch == '\n') {
      endRow();
    } else if (ch == '\r') {
      // \r\n → \n өңдейді; жалғыз \r (ескі Mac) — жол соңы.
      if (!(i + 1 < text.length && text[i + 1] == '\n')) endRow();
    } else {
      cell.write(ch);
    }
    i++;
  }
  if (cell.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}

String _detectDelimiter(String text) {
  final head = text.length > 4000 ? text.substring(0, 4000) : text;
  var best = ';';
  var bestCount = -1;
  for (final d in const [';', '\t', ',']) {
    var n = 0;
    var quoted = false;
    for (var i = 0; i < head.length; i++) {
      final ch = head[i];
      if (ch == '"') quoted = !quoted;
      if (!quoted && ch == d) n++;
    }
    if (n > bestCount) {
      best = d;
      bestCount = n;
    }
  }
  return best;
}

// ── XLSX (zip + xml) ─────────────────────────────────────────────────────────

List<List<String>> _readXlsx(Uint8List bytes) {
  final Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const ImportFormatException('broken');
  }
  String? read(String path) {
    final f = zip.findFile(path);
    if (f == null) return null;
    return utf8.decode(f.content, allowMalformed: true);
  }

  try {
    // Ортақ жолдар кестесі.
    final shared = <String>[];
    final sst = read('xl/sharedStrings.xml');
    if (sst != null) {
      for (final si in XmlDocument.parse(sst).rootElement.childElements) {
        if (si.localName == 'si') shared.add(_richText(si));
      }
    }

    final sheetXml = read(_firstSheetPath(read)) ??
        (throw const ImportFormatException('broken'));
    final doc = XmlDocument.parse(sheetXml);
    final rows = <List<String>>[];
    for (final row in doc.descendantElements.where((e) => e.localName == 'row')) {
      if (rows.length > _kMaxRows + 40) break;
      final cells = <String>[];
      var next = 0;
      for (final c in row.childElements.where((e) => e.localName == 'c')) {
        final ref = c.getAttribute('r');
        final col = ref == null ? next : _columnIndex(ref);
        next = col + 1;
        if (col >= _kMaxCols) continue;
        while (cells.length <= col) {
          cells.add('');
        }
        cells[col] = _cellText(c, shared);
      }
      rows.add(cells);
    }
    return rows;
  } on ImportFormatException {
    rethrow;
  } catch (_) {
    throw const ImportFormatException('broken');
  }
}

/// Бірінші парақтың жолы: workbook.xml → rels. Табылмаса — sheet1.xml.
String _firstSheetPath(String? Function(String) read) {
  const fallback = 'xl/worksheets/sheet1.xml';
  try {
    final wb = read('xl/workbook.xml');
    final rels = read('xl/_rels/workbook.xml.rels');
    if (wb == null || rels == null) return fallback;
    final sheet = XmlDocument.parse(wb)
        .descendantElements
        .firstWhere((e) => e.localName == 'sheet');
    String? rid;
    for (final a in sheet.attributes) {
      if (a.name.local == 'id' && a.name.prefix != null) rid = a.value;
    }
    if (rid == null) return fallback;
    for (final r in XmlDocument.parse(rels).descendantElements) {
      if (r.localName == 'Relationship' && r.getAttribute('Id') == rid) {
        var target = r.getAttribute('Target') ?? '';
        if (target.isEmpty) return fallback;
        if (target.startsWith('/')) return target.substring(1);
        return 'xl/$target';
      }
    }
  } catch (_) {}
  return fallback;
}

String _richText(XmlElement el) {
  final sb = StringBuffer();
  for (final t in el.descendantElements.where((e) => e.localName == 't')) {
    // rPh — фонетикалық нұсқау (жапон т.б.), мәтінге жатпайды.
    if (t.ancestorElements.any((a) => a.localName == 'rPh')) continue;
    sb.write(t.innerText);
  }
  return sb.toString();
}

int _columnIndex(String ref) {
  var n = 0;
  for (var i = 0; i < ref.length; i++) {
    final c = ref.codeUnitAt(i);
    if (c >= 65 && c <= 90) {
      n = n * 26 + (c - 64);
    } else if (c >= 97 && c <= 122) {
      n = n * 26 + (c - 96);
    } else {
      break;
    }
  }
  return n - 1;
}

String _cellText(XmlElement c, List<String> shared) {
  final type = c.getAttribute('t') ?? 'n';
  if (type == 'inlineStr') {
    final isEl = c.childElements.where((e) => e.localName == 'is');
    return isEl.isEmpty ? '' : _richText(isEl.first);
  }
  final vEl = c.childElements.where((e) => e.localName == 'v');
  if (vEl.isEmpty) return '';
  final v = vEl.first.innerText;
  switch (type) {
    case 's':
      final i = int.tryParse(v) ?? -1;
      return i >= 0 && i < shared.length ? shared[i] : '';
    case 'b':
      return v == '1' ? '1' : '0';
    case 'str':
    case 'e':
      return v;
    default:
      return _plainNumber(v);
  }
}

/// Excel санды `4.60123E12` не `25000.0` түрінде сақтауы мүмкін — штрих-код
/// пен код бүлінбеуі үшін бүтін санды экспонентасыз жазамыз.
String _plainNumber(String v) {
  if (!v.contains('E') && !v.contains('e') && !v.contains('.')) return v;
  final d = double.tryParse(v);
  if (d == null) return v;
  if (d == d.roundToDouble() && d.abs() < 1e15) return d.toStringAsFixed(0);
  // Қалқымалы қате: 24999.999999999996 → 25000
  final r = double.parse(d.toStringAsFixed(4));
  var s = r.toString();
  if (s.endsWith('.0')) s = s.substring(0, s.length - 2);
  return s;
}

// ── Баған мағынасын тану ─────────────────────────────────────────────────────

String _norm(String s) => s
    .toLowerCase()
    .replaceAll('ё', 'е')
    .replaceAll(RegExp(r'[\s _]+'), ' ')
    .replaceAll(RegExp(r'[.:,()№#"]'), '')
    .trim();

// Реті маңызды: нақтырағы бұрын («цена закупки» → cost, «штрихкод» → barcode,
// «группа товаров» → category; жалпы «товар/наименование» — ең соңында).
const List<(ImportField, List<String>)> _headerRules = [
  (ImportField.barcode, ['штрихкод', 'штрих-код', 'штрих код', 'barcode', 'ean', 'шк']),
  (
    ImportField.cost,
    ['себестоимость', 'закуп', 'цена прихода', 'приходная', 'өзіндік', 'сатып алу', 'cost']
  ),
  (ImportField.price, ['цена', 'баға', 'бағасы', 'price', 'стоимость']),
  (
    ImportField.quantity,
    ['количеств', 'кол-во', 'колво', 'остаток', 'остатки', 'в наличии', 'саны', 'қалдық', 'qty', 'quantity', 'stock']
  ),
  (ImportField.size, ['размер', 'характеристик', 'өлшем', 'size']),
  (ImportField.articul, ['артикул', 'articul', 'sku', 'article']),
  (ImportField.code, ['код', 'code', 'guid', 'идентификатор']),
  (ImportField.brand, ['бренд', 'производитель', 'марка', 'brand']),
  (ImportField.color, ['цвет', 'түс', 'түсі', 'color']),
  (
    ImportField.category,
    ['категория', 'группа', 'вид номенклатуры', 'санат', 'category']
  ),
  (
    ImportField.name,
    ['наименован', 'номенклатур', 'название', 'товар', 'атауы', 'тауар', 'name', 'title']
  ),
];

/// Бір тақырып мәтінінің мағынасы (танылмаса null).
ImportField? fieldForHeader(String header) {
  final h = _norm(header);
  if (h.isEmpty || h.length > 40) return null;
  for (final (field, words) in _headerRules) {
    for (final w in words) {
      // Қысқа сөздер («шк», «код», «ean») — тек жеке сөз ретінде.
      if (w.length <= 3) {
        if (h == w || h.startsWith('$w ') || h.endsWith(' $w')) return field;
      } else if (h.contains(w)) {
        return field;
      }
    }
  }
  return null;
}

/// Тақырыптар бойынша автоматты сәйкестендіру: өріс → баған нөмірі.
/// Бір өріске бірінші сәйкес баған беріледі.
Map<ImportField, int> guessMapping(List<String> headers) {
  final map = <ImportField, int>{};
  for (var i = 0; i < headers.length; i++) {
    final f = fieldForHeader(headers[i]);
    if (f != null && !map.containsKey(f)) map[f] = i;
  }
  return map;
}

// ── Жолдардан тауар жинау ────────────────────────────────────────────────────

/// «25 000,50 ₸» → 25000.5. Бос/жарамсыз → null.
double? parseImportNumber(String raw) {
  var s = raw
      .replaceAll(RegExp(r'[\s  ]'), '')
      .replaceAll(RegExp(r'(₸|тг|тенге|kzt|шт|pcs|дана)\.?$', caseSensitive: false), '');
  if (s.isEmpty) return null;
  final lastComma = s.lastIndexOf(',');
  final lastDot = s.lastIndexOf('.');
  if (lastComma >= 0 && lastDot >= 0) {
    // Соңғысы — ондық бөлгіш, екіншісі — мыңдық.
    if (lastComma > lastDot) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else {
      s = s.replaceAll(',', '');
    }
  } else if (lastComma >= 0) {
    s = s.replaceAll(',', '.');
  }
  return double.tryParse(s);
}

String _cleanSize(String raw) {
  var s = raw.trim();
  if (RegExp(r'^\d+[.,]0+$').hasMatch(s)) {
    s = s.split(RegExp('[.,]')).first; // «42.0» → «42»
  }
  return s.length > 20 ? s.substring(0, 20) : s;
}

final RegExp _barcodeOk = RegExp(r'^[0-9A-Za-z._-]{3,64}$');
final RegExp _totalRow =
    RegExp(r'^(итого|всего|барлығы|жиыны|total)\b', caseSensitive: false);

/// Кесте жолдарын тауарларға топтайды. Бір тауардың белгісі: код → артикул →
/// аты+түсі. Қайталанған размердің саны қосылады.
ImportBuildResult buildImportItems(
    ImportTable table, Map<ImportField, int> mapping) {
  String cell(List<String> row, ImportField f) {
    final i = mapping[f];
    return (i == null || i >= row.length) ? '' : row[i].trim();
  }

  final hasQty = mapping.containsKey(ImportField.quantity);
  final hasSize = mapping.containsKey(ImportField.size);
  final byKey = <String, ImportItem>{};
  var skipped = 0;

  for (final row in table.rows) {
    final name = cell(row, ImportField.name);
    final code = cell(row, ImportField.code);
    final articul = cell(row, ImportField.articul);
    final barcodeRaw = cell(row, ImportField.barcode);
    final qtyRaw = cell(row, ImportField.quantity);
    final priceRaw = cell(row, ImportField.price);

    if (name.isEmpty || _totalRow.hasMatch(name)) {
      skipped++;
      continue;
    }
    // Топ тақырыбы («Обувь», «Склад №1»): аты ғана бар, басқа дерегі жоқ.
    final bare = code.isEmpty &&
        articul.isEmpty &&
        barcodeRaw.isEmpty &&
        qtyRaw.isEmpty &&
        priceRaw.isEmpty;
    if (bare &&
        (hasQty || mapping.containsKey(ImportField.price))) {
      skipped++;
      continue;
    }

    final color = cell(row, ImportField.color);
    final key = code.isNotEmpty
        ? 'c:$code'
        : articul.isNotEmpty
            ? 'a:$articul'
            : 'n:${name.toLowerCase()}|${color.toLowerCase()}';
    final item = byKey.putIfAbsent(
        key,
        () => ImportItem(
              externalId: code,
              name: name.length > 200 ? name.substring(0, 200) : name,
              articul: articul,
              brand: cell(row, ImportField.brand),
              color: color,
              category: cell(row, ImportField.category),
              sizes: hasQty ? <String, int>{} : null,
            ));

    final size = hasSize ? _cleanSize(cell(row, ImportField.size)) : '';
    final sizeKey = size.isEmpty ? kImportOneSize : size;

    if (hasQty) {
      final q = parseImportNumber(qtyRaw) ?? 0;
      final qty = q.isFinite && q > 0 ? q.round().clamp(0, 1000000) : 0;
      item.sizes![sizeKey] = (item.sizes![sizeKey] ?? 0) + qty;
    }

    final price = parseImportNumber(priceRaw);
    if (item.price == null && price != null && price > 0) item.price = price;
    final cost = parseImportNumber(cell(row, ImportField.cost));
    if (item.cost == null && cost != null && cost > 0) item.cost = cost;

    final barcode = barcodeRaw.replaceAll(RegExp(r'\s'), '');
    if (_barcodeOk.hasMatch(barcode)) {
      if (size.isNotEmpty) {
        item.barcodes[size] = barcode;
      } else if (item.barcode.isEmpty) {
        item.barcode = barcode;
      }
    }
  }
  return ImportBuildResult(byKey.values.toList(), skipped);
}
