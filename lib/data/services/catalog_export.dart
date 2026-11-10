import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_user.dart';

/// Каталогты CSV-ге экспорттау (Excel ашады). Импортпен ЖҰП: баған атаулары
/// import_parser танитындай таңдалған, сондықтан «экспорт → Excel-де түзету →
/// импорт» арқылы бағаны/қалдықты жаппай өзгертуге болады.
///
/// Бір экспорт — БІР қойма: бірнеше қойманы бір файлға жазсақ, оны бір
/// қоймаға кері импорттағанда қалдықтар қосылып, екі еселеніп кетер еді.

class ExportRow {
  final String code;
  final String articul;
  final String name;
  final String brand;
  final String color;
  final String category;
  final String size;
  final int quantity;
  final double price;
  final double cost;
  final String barcode;

  const ExportRow({
    this.code = '',
    this.articul = '',
    required this.name,
    this.brand = '',
    this.color = '',
    this.category = '',
    this.size = '',
    this.quantity = 0,
    this.price = 0,
    this.cost = 0,
    this.barcode = '',
  });
}

/// Импорт танитын тақырыптар (import_parser `_headerRules`).
const List<String> kExportHeaders = [
  'Код',
  'Артикул',
  'Наименование',
  'Бренд',
  'Цвет',
  'Категория',
  'Размер',
  'Количество',
  'Цена',
  'Себестоимость',
  'Штрихкод',
];

const String _oneSize = 'Один размер';

String _num(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

/// CSV ұяшығы: бөлгіш/тырнақша/жол үзілімі болса тырнақшаға алынады.
/// `=`, `+`, `@` не табпен басталатын мәтін Excel-де ФОРМУЛА болып орындалмауы
/// үшін алдына апостроф қойылады (CSV injection қорғанысы).
String csvCell(String raw) {
  var s = raw;
  if (s.isNotEmpty && '=+@\t\r'.contains(s[0])) s = "'$s";
  if (s.contains(';') || s.contains('"') || s.contains('\n') || s.contains('\r')) {
    s = '"${s.replaceAll('"', '""')}"';
  }
  return s;
}

/// UTF-8 BOM + `;` бөлгіш + CRLF — Excel (орыс/қазақ локалі) дұрыс ашады.
Uint8List buildCatalogCsv(List<ExportRow> rows) {
  final sb = StringBuffer()..write(kExportHeaders.join(';'))..write('\r\n');
  for (final r in rows) {
    sb
      ..write([
        csvCell(r.code),
        csvCell(r.articul),
        csvCell(r.name),
        csvCell(r.brand),
        csvCell(r.color),
        csvCell(r.category),
        // «Один размер» бос қалдырылады: импорт оны өзі қалпына келтіреді.
        csvCell(r.size == _oneSize ? '' : r.size),
        '${r.quantity}',
        _num(r.price),
        _num(r.cost),
        csvCell(r.barcode),
      ].join(';'))
      ..write('\r\n');
  }
  return Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(sb.toString())]);
}

int _sizeOrder(String a, String b) {
  final na = double.tryParse(a), nb = double.tryParse(b);
  if (na != null && nb != null) return na.compareTo(nb);
  return a.compareTo(b);
}

/// Шикі жолдардан экспорт жолдарын жинайды (таза — тесттеледі).
/// Бір тауардың бір қоймадағы партиялары қосылады; баға мен өзіндік құн —
/// соңғы (ең жаңа) партиядан.
List<ExportRow> buildExportRows({
  required List<Map<String, dynamic>> products,
  required List<Map<String, dynamic>> batches,
  required Map<String, double> costByBatch,
  required List<Map<String, dynamic>> barcodes,
  required String Function(String categoryKey) categoryName,
}) {
  // тауар → өлшем → саны; тауар → соңғы партия
  final qty = <String, Map<String, int>>{};
  final latest = <String, Map<String, dynamic>>{};
  for (final b in batches) {
    final pid = b['product_id'] as String?;
    if (pid == null) continue;
    final sizes = qty.putIfAbsent(pid, () => {});
    final sq = b['sizes_quantity'];
    if (sq is Map) {
      sq.forEach((k, v) {
        final n = (v as num?)?.toInt() ?? 0;
        sizes['$k'] = (sizes['$k'] ?? 0) + n;
      });
    }
    final cur = latest[pid];
    if (cur == null ||
        '${b['date_arrived']}'.compareTo('${cur['date_arrived']}') > 0) {
      latest[pid] = b;
    }
  }
  // тауар → өлшем → штрих-код ('' = бүкіл тауар)
  final codes = <String, Map<String, String>>{};
  for (final c in barcodes) {
    final pid = c['product_id'] as String?;
    if (pid == null) continue;
    codes.putIfAbsent(pid, () => {})[(c['size'] as String?) ?? ''] =
        (c['barcode'] as String?) ?? '';
  }

  final out = <ExportRow>[];
  for (final p in products) {
    final pid = p['id'] as String;
    final sizes = qty[pid];
    if (sizes == null) continue; // бұл қоймада партиясы жоқ
    final last = latest[pid]!;
    final price = (last['selling_price'] as num?)?.toDouble() ?? 0;
    final cost = costByBatch[last['id']] ?? 0;
    final key = (p['category_key'] as String?) ?? '';
    final keys = sizes.keys.toList()..sort(_sizeOrder);
    final own = codes[pid] ?? const <String, String>{};
    for (final size in keys) {
      out.add(ExportRow(
        code: (p['external_id'] as String?) ?? '',
        articul: (p['articul'] as String?) ?? '',
        name: (p['name'] as String?) ?? '',
        brand: (p['brand'] as String?) ?? '',
        color: (p['color'] as String?) ?? '',
        category: categoryName(key.isEmpty ? 'shoes' : key),
        size: size,
        quantity: sizes[size] ?? 0,
        price: price,
        cost: cost,
        // Тауардың жалпы коды тек размерсіз жолға жазылады: әйтпесе кері
        // импортта ол әр өлшемге «жабысып», мағынасын өзгертер еді.
        barcode: own[size] ?? (size == _oneSize ? own[''] ?? '' : ''),
      ));
    }
  }
  return out;
}

class CatalogExportService {
  final SupabaseClient _sb = Supabase.instance.client;

  String get _ownerUid => AppUser.current.ownerUid.isNotEmpty
      ? AppUser.current.ownerUid
      : (_sb.auth.currentUser?.id ?? '');

  /// Бір қойманың каталогы CSV байттары ретінде.
  Future<({Uint8List bytes, int rows})> exportWarehouse(
    String warehouseId, {
    required String Function(String categoryKey) categoryName,
  }) async {
    final owner = _ownerUid;
    final batches = await _sb
        .from('batches')
        .select('id,product_id,date_arrived,selling_price,sizes_quantity')
        .eq('owner_uid', owner)
        .eq('warehouse_id', warehouseId);
    final results = await Future.wait([
      _sb.from('products').select().eq('owner_uid', owner).order('name'),
      _sb.from('batch_costs').select('batch_id,purchase_price').eq('owner_uid', owner),
    ]);
    // 0091 қолданылмаған БД-да external_id бағаны мен штрих-код кестесі жоқ —
    // экспорт оларсыз да жұмыс істейді.
    List<Map<String, dynamic>> barcodes = const [];
    try {
      barcodes = await _sb
          .from('product_barcodes')
          .select('product_id,size,barcode')
          .eq('owner_uid', owner);
    } on PostgrestException catch (_) {}

    final rows = buildExportRows(
      products: results[0],
      batches: batches,
      costByBatch: {
        for (final c in results[1])
          c['batch_id'] as String:
              (c['purchase_price'] as num?)?.toDouble() ?? 0,
      },
      barcodes: barcodes,
      categoryName: categoryName,
    );
    return (bytes: buildCatalogCsv(rows), rows: rows.length);
  }
}
