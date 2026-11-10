import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_user.dart';
import '../../core/supabase_config.dart';
import 'import_parser.dart';

/// Сыртқы есеп жүйесімен байланыс (1С т.б.) және тауар импорты — 0091.
///
/// Барлық жазу серверде (`integration_apply_items`) бір транзакцияда, жол
/// құлпымен жүреді: клиент қалдықты оқып-есептеп-жазбайды.
class IntegrationService {
  final SupabaseClient _sb = Supabase.instance.client;

  String get _uid => _sb.auth.currentUser?.id ?? '';

  /// 1С баптауына жазылатын API мекенжайы.
  static String get apiBaseUrl =>
      '${SupabaseConfig.url}/functions/v1/integration-api';

  // ── Күй ────────────────────────────────────────────────────────────────────

  Future<IntegrationStatus> status() async {
    final res = await _sb.rpc('integration_status');
    return IntegrationStatus.fromMap(Map<String, dynamic>.from(res as Map));
  }

  Future<List<IntegrationLogEntry>> recentLog({int limit = 30}) async {
    final rows = await _sb
        .from('integration_log')
        .select()
        .order('created_at', ascending: false)
        .limit(limit);
    return rows.map(IntegrationLogEntry.fromMap).toList();
  }

  // ── API кілттері ───────────────────────────────────────────────────────────

  Future<List<IntegrationKey>> listKeys() async {
    final rows = await _sb.rpc('integration_key_list') as List;
    return rows
        .map((r) => IntegrationKey.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList();
  }

  /// Жаңа кілт. Толық мәні тек ОСЫ жауапта болады — сервер оны сақтамайды.
  Future<String> createKey(String name) async {
    final res = await _sb.rpc('integration_key_create', params: {'p_name': name});
    return (res as Map)['key'] as String;
  }

  Future<void> revokeKey(String id) =>
      _sb.rpc('integration_key_revoke', params: {'p_id': id});

  // ── Баптаулар ──────────────────────────────────────────────────────────────

  Future<IntegrationSettings> getSettings() async {
    final row = await _sb
        .from('integration_settings')
        .select()
        .eq('owner_uid', _uid)
        .maybeSingle();
    return row == null
        ? const IntegrationSettings()
        : IntegrationSettings.fromMap(row);
  }

  Future<void> saveSettings(IntegrationSettings s) =>
      _sb.from('integration_settings').upsert({
        'owner_uid': _uid,
        ...s.toMap(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });

  /// Қойманың сыртқы жүйедегі коды (1С «Склад» коды). Бос — байланыс жоқ.
  Future<void> setWarehouseExternalId(String warehouseId, String externalId) =>
      _sb
          .from('warehouses')
          .update({'external_id': externalId.trim()}).eq('id', warehouseId);

  Future<Map<String, String>> warehouseExternalIds() async {
    final rows = await _sb
        .from('warehouses')
        .select('id,external_id')
        .eq('owner_uid', _uid);
    return {
      for (final r in rows)
        r['id'] as String: (r['external_id'] as String?) ?? '',
    };
  }

  // ── Импорт ─────────────────────────────────────────────────────────────────

  static const int chunkSize = 200;

  /// Тауарларды бөліктеп (≤[chunkSize]) серверге жібереді. Әр бөлік — бөлек
  /// транзакция: ортасында желі үзілсе, жіберілгені сақталады, ал қайта
  /// жіберу қауіпсіз (set режимі идемпотентті; add режимінде [onProgress]
  /// арқылы қай бөлікке жеткені көрінеді).
  Future<ImportOutcome> importItems(
    List<Map<String, dynamic>> items, {
    required ImportOptions options,
    void Function(int done, int total)? onProgress,
  }) async {
    final out = ImportOutcome();
    for (var i = 0; i < items.length; i += chunkSize) {
      final end = i + chunkSize > items.length ? items.length : i + chunkSize;
      final res = await _sb.rpc('integration_apply_items', params: {
        'p_owner': _uid,
        'p_items': items.sublist(i, end),
        'p_source': 'excel',
        'p_opts': options.toMap(),
      });
      out.absorb(Map<String, dynamic>.from(res as Map), offset: i);
      onProgress?.call(end, items.length);
    }
    return out;
  }

  // ── Штрих-код ──────────────────────────────────────────────────────────────

  /// Сканерленген код бойынша тауар: штрих-код → жылдам код → артикул.
  /// Табылмаса null. RLS тек өз дүкеніңнің жолдарын береді.
  Future<BarcodeHit?> findByCode(String rawCode) async {
    final code = rawCode.trim();
    if (code.isEmpty) return null;
    // 0091 әлі қолданылмаған БД-да кесте жоқ — онда жылдам код/артикулмен
    // іздеуге үнсіз түсеміз (касса тоқтамасын).
    try {
      final bar = await _sb
          .from('product_barcodes')
          .select('product_id,size')
          .eq('barcode', code)
          .maybeSingle();
      if (bar != null) {
        return BarcodeHit(
            bar['product_id'] as String, bar['size'] as String? ?? '');
      }
    } on PostgrestException catch (_) {}
    final owner = _ownerUid;
    if (owner.isEmpty) return null;
    // Екі бөлек `eq` сұрауы: `or=` сүзгісіне пайдаланушы мәтінін қоспаймыз.
    for (final column in const ['quick_code', 'articul']) {
      final prod = await _sb
          .from('products')
          .select('id')
          .eq('owner_uid', owner)
          .eq(column, code)
          .limit(1)
          .maybeSingle();
      if (prod != null) return BarcodeHit(prod['id'] as String, '');
    }
    return null;
  }

  /// Дүкен иесінің uid-і (сатушы үшін — иесінікі), FirestoreService үлгісімен.
  String get _ownerUid => AppUser.current.ownerUid.isNotEmpty
      ? AppUser.current.ownerUid
      : _uid;

  Future<List<ProductBarcode>> barcodesOf(String productId) async {
    final rows = await _sb
        .from('product_barcodes')
        .select('barcode,size')
        .eq('product_id', productId)
        .order('size');
    return rows
        .map((r) => ProductBarcode(
            r['barcode'] as String, r['size'] as String? ?? ''))
        .toList();
  }

  /// Кодты тауарға (не размерге) байлайды. Код басқа тауарда болса —
  /// [BarcodeTakenException] (үнсіз көшірмейміз: кассада қате тауар шығар еді).
  Future<void> attachBarcode({
    required String productId,
    required String barcode,
    String size = '',
  }) async {
    final code = barcode.trim();
    if (!isValidBarcode(code)) throw const BarcodeFormatException();
    final owner = _ownerUid;
    final existing = await _sb
        .from('product_barcodes')
        .select('product_id')
        .eq('barcode', code)
        .maybeSingle();
    if (existing != null && existing['product_id'] != productId) {
      throw BarcodeTakenException(existing['product_id'] as String);
    }
    await _sb.from('product_barcodes').upsert({
      'owner_uid': owner,
      'barcode': code,
      'product_id': productId,
      'size': size,
    });
  }

  Future<void> detachBarcode(String barcode) =>
      _sb.from('product_barcodes').delete().eq('barcode', barcode);

  /// Сервердегі `product_barcodes_format` шектеуімен бірдей (0091).
  static bool isValidBarcode(String s) =>
      RegExp(r'^[0-9A-Za-z._-]{3,64}$').hasMatch(s);
}

class BarcodeFormatException implements Exception {
  const BarcodeFormatException();
}

class BarcodeTakenException implements Exception {
  final String productId;
  const BarcodeTakenException(this.productId);
}

class BarcodeHit {
  final String productId;

  /// Бос — код бүкіл тауарға; әйтпесе нақты размер.
  final String size;
  const BarcodeHit(this.productId, this.size);
}

class ProductBarcode {
  final String barcode;
  final String size;
  const ProductBarcode(this.barcode, this.size);
}

class IntegrationStatus {
  final int activeKeys;
  final DateTime? lastUsedAt;
  final int pendingEvents;
  final int linkedProducts;
  final int totalProducts;
  final int hiddenNoPhoto;

  const IntegrationStatus({
    this.activeKeys = 0,
    this.lastUsedAt,
    this.pendingEvents = 0,
    this.linkedProducts = 0,
    this.totalProducts = 0,
    this.hiddenNoPhoto = 0,
  });

  factory IntegrationStatus.fromMap(Map<String, dynamic> m) => IntegrationStatus(
        activeKeys: (m['active_keys'] as num?)?.toInt() ?? 0,
        lastUsedAt: DateTime.tryParse(m['last_used_at'] as String? ?? '')?.toLocal(),
        pendingEvents: (m['pending_events'] as num?)?.toInt() ?? 0,
        linkedProducts: (m['linked_products'] as num?)?.toInt() ?? 0,
        totalProducts: (m['total_products'] as num?)?.toInt() ?? 0,
        hiddenNoPhoto: (m['hidden_no_photo'] as num?)?.toInt() ?? 0,
      );
}

class IntegrationKey {
  final String id;
  final String name;
  final String prefix;
  final DateTime? createdAt;
  final DateTime? lastUsedAt;
  final DateTime? revokedAt;

  const IntegrationKey({
    required this.id,
    required this.name,
    required this.prefix,
    this.createdAt,
    this.lastUsedAt,
    this.revokedAt,
  });

  bool get active => revokedAt == null;

  factory IntegrationKey.fromMap(Map<String, dynamic> m) => IntegrationKey(
        id: m['id'] as String,
        name: m['name'] as String? ?? '',
        prefix: m['key_prefix'] as String? ?? '',
        createdAt: DateTime.tryParse(m['created_at'] as String? ?? '')?.toLocal(),
        lastUsedAt: DateTime.tryParse(m['last_used_at'] as String? ?? '')?.toLocal(),
        revokedAt: DateTime.tryParse(m['revoked_at'] as String? ?? '')?.toLocal(),
      );
}

class IntegrationSettings {
  final String defaultWarehouseId;
  final String defaultCategoryKey;
  final String defaultCategory;
  final bool showOnStorefront;

  const IntegrationSettings({
    this.defaultWarehouseId = '',
    this.defaultCategoryKey = '',
    this.defaultCategory = '',
    this.showOnStorefront = false,
  });

  factory IntegrationSettings.fromMap(Map<String, dynamic> m) =>
      IntegrationSettings(
        defaultWarehouseId: m['default_warehouse_id'] as String? ?? '',
        defaultCategoryKey: m['default_category_key'] as String? ?? '',
        defaultCategory: m['default_category'] as String? ?? '',
        showOnStorefront: m['show_on_storefront'] as bool? ?? false,
      );

  Map<String, dynamic> toMap() => {
        'default_warehouse_id':
            defaultWarehouseId.isEmpty ? null : defaultWarehouseId,
        'default_category_key': defaultCategoryKey,
        'default_category': defaultCategory,
        'show_on_storefront': showOnStorefront,
      };

  IntegrationSettings copyWith({
    String? defaultWarehouseId,
    String? defaultCategoryKey,
    String? defaultCategory,
    bool? showOnStorefront,
  }) =>
      IntegrationSettings(
        defaultWarehouseId: defaultWarehouseId ?? this.defaultWarehouseId,
        defaultCategoryKey: defaultCategoryKey ?? this.defaultCategoryKey,
        defaultCategory: defaultCategory ?? this.defaultCategory,
        showOnStorefront: showOnStorefront ?? this.showOnStorefront,
      );
}

class IntegrationLogEntry {
  final String source;
  final String kind;
  final int total;
  final int created;
  final int updated;
  final int failed;
  final DateTime? at;

  const IntegrationLogEntry({
    required this.source,
    required this.kind,
    required this.total,
    required this.created,
    required this.updated,
    required this.failed,
    this.at,
  });

  factory IntegrationLogEntry.fromMap(Map<String, dynamic> m) =>
      IntegrationLogEntry(
        source: m['source'] as String? ?? '',
        kind: m['kind'] as String? ?? '',
        total: (m['total'] as num?)?.toInt() ?? 0,
        created: (m['created'] as num?)?.toInt() ?? 0,
        updated: (m['updated'] as num?)?.toInt() ?? 0,
        failed: (m['failed'] as num?)?.toInt() ?? 0,
        at: DateTime.tryParse(m['created_at'] as String? ?? '')?.toLocal(),
      );
}

/// Импорт режимі (сервердегі `p_opts`, 0091).
class ImportOptions {
  /// `set` — файлдағы сан = нақты қалдық; `add` — кіріс (жаңа партия қосылады).
  final String stockMode;
  final bool createMissing;
  final bool updateInfo;
  final bool updatePrice;
  final bool updateStock;
  final bool showOnStorefront;
  final String warehouseId;
  final String categoryKey;
  final String category;

  /// Кодсыз файл: аты+түсі бойынша бар тауармен сәйкестендіру.
  final bool matchName;

  const ImportOptions({
    this.stockMode = 'set',
    this.createMissing = true,
    this.updateInfo = false,
    this.updatePrice = true,
    this.updateStock = true,
    this.showOnStorefront = false,
    this.warehouseId = '',
    this.categoryKey = '',
    this.category = '',
    this.matchName = true,
  });

  Map<String, dynamic> toMap() => {
        'stock_mode': stockMode,
        'create_missing': createMissing,
        'update_info': updateInfo,
        'update_price': updatePrice,
        'update_cost': updatePrice,
        'update_stock': updateStock,
        'show_on_storefront': showOnStorefront,
        'match_name': matchName,
        // Қолмен импортта расталмаған оқиға түзетуі қолданылмайды: иесі
        // «қазір қоймада осынша» деп өзі санап берген сан — соңғы шындық.
        'adjust_pending': false,
        if (warehouseId.isNotEmpty) 'default_warehouse_id': warehouseId,
        if (categoryKey.isNotEmpty) 'default_category_key': categoryKey,
        if (category.isNotEmpty) 'default_category': category,
      };
}

class ImportRowError {
  final int index;
  final String name;
  final String externalId;
  final String error;
  const ImportRowError(this.index, this.name, this.externalId, this.error);
}

/// Бірнеше бөліктің жиынтық нәтижесі.
class ImportOutcome {
  int total = 0;
  int created = 0;
  int updated = 0;
  int skipped = 0;
  int failed = 0;
  int reservedWarnings = 0;
  final List<ImportRowError> errors = [];

  void absorb(Map<String, dynamic> res, {int offset = 0}) {
    total += (res['total'] as num?)?.toInt() ?? 0;
    created += (res['created'] as num?)?.toInt() ?? 0;
    updated += (res['updated'] as num?)?.toInt() ?? 0;
    skipped += (res['skipped'] as num?)?.toInt() ?? 0;
    failed += (res['failed'] as num?)?.toInt() ?? 0;
    reservedWarnings += (res['warnings'] as List?)?.length ?? 0;
    for (final e in (res['errors'] as List? ?? const [])) {
      final m = Map<String, dynamic>.from(e as Map);
      errors.add(ImportRowError(
        ((m['index'] as num?)?.toInt() ?? 0) + offset,
        m['name'] as String? ?? '',
        m['external_id'] as String? ?? '',
        m['error'] as String? ?? '',
      ));
    }
  }
}

/// Файлдағы категория мәтіні → Qoima категория кілті (дәл атау сәйкестігі).
/// [names] — кілт → [орысша, қазақша, қысқа…] атаулар.
String matchCategoryKey(String text, Map<String, List<String>> names) {
  final t = text.trim().toLowerCase();
  if (t.isEmpty) return '';
  for (final e in names.entries) {
    if (e.key == t) return e.key;
    for (final n in e.value) {
      if (n.toLowerCase() == t) return e.key;
    }
  }
  return '';
}

/// [ImportItem] тізімін сервер күтетін JSON-ға айналдырады.
List<Map<String, dynamic>> importItemsToJson(
        List<ImportItem> items, Map<String, List<String>> categoryNames) =>
    [
      for (final i in items)
        i.toJson(categoryKey: matchCategoryKey(i.category, categoryNames)),
    ];
