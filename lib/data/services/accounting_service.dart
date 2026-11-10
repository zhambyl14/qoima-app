import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_user.dart';
import '../models/accounting_models.dart';
import '../models/sale_model.dart';

/// Дүкен иесінің есебі (0092): жеткізушілер, шығындар, касса ауысымы,
/// сатушы комиссиясы. Қолжетімділік RLS-пен шектелген; ауысым сомаларын
/// сервер есептейді (`shift_close`).
class AccountingService {
  final SupabaseClient _sb = Supabase.instance.client;

  String get _uid => _sb.auth.currentUser?.id ?? '';
  String get _ownerUid =>
      AppUser.current.ownerUid.isNotEmpty ? AppUser.current.ownerUid : _uid;

  // ── Жеткізушілер ───────────────────────────────────────────────────────────

  Future<List<Supplier>> suppliers() async {
    final results = await Future.wait([
      _sb.from('suppliers').select().eq('owner_uid', _uid).order('name'),
      _sb.from('supplier_balances').select().eq('owner_uid', _uid),
    ]);
    final balances = {
      for (final b in results[1]) b['supplier_id'] as String: b,
    };
    return [
      for (final s in results[0]) Supplier.fromMap(s, balances[s['id']]),
    ];
  }

  Future<void> addSupplier(
          {required String name, String phone = '', String note = ''}) =>
      _sb.from('suppliers').insert({
        'owner_uid': _uid,
        'name': name.trim(),
        'phone': phone.trim(),
        'note': note.trim(),
      });

  Future<void> updateSupplier(String id,
          {required String name, String phone = '', String note = ''}) =>
      _sb.from('suppliers').update({
        'name': name.trim(),
        'phone': phone.trim(),
        'note': note.trim(),
      }).eq('id', id);

  Future<void> setSupplierArchived(String id, bool archived) =>
      _sb.from('suppliers').update({'archived': archived}).eq('id', id);

  Future<List<SupplierOp>> supplierOps(String supplierId) async {
    final rows = await _sb
        .from('supplier_ops')
        .select()
        .eq('supplier_id', supplierId)
        .order('op_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(300);
    return rows.map(SupplierOp.fromMap).toList();
  }

  Future<void> addSupplierOp({
    required String supplierId,
    required String kind,
    required double amount,
    String note = '',
    DateTime? date,
  }) =>
      _sb.from('supplier_ops').insert({
        'owner_uid': _uid,
        'supplier_id': supplierId,
        'kind': kind,
        'amount': amount,
        'note': note.trim(),
        'op_date': dateOnly(date ?? DateTime.now()),
      });

  Future<void> deleteSupplierOp(String id) =>
      _sb.from('supplier_ops').delete().eq('id', id);

  // ── Шығындар ───────────────────────────────────────────────────────────────

  /// Берілген айдың шығындары (RLS: иесі — бәрін, сатушы — өзінікін).
  Future<List<Expense>> expensesForMonth(DateTime month) async {
    final from = DateTime(month.year, month.month, 1);
    final to = DateTime(month.year, month.month + 1, 1);
    final rows = await _sb
        .from('expenses')
        .select()
        .eq('owner_uid', _ownerUid)
        .gte('expense_date', dateOnly(from))
        .lt('expense_date', dateOnly(to))
        .order('expense_date', ascending: false)
        .order('created_at', ascending: false);
    return rows.map(Expense.fromMap).toList();
  }

  Future<void> addExpense({
    required String category,
    required double amount,
    String note = '',
    DateTime? date,
    bool fromCash = false,
    String warehouseId = '',
  }) =>
      _sb.from('expenses').insert({
        'owner_uid': _ownerUid,
        'created_by': _uid,
        'category': category,
        'amount': amount,
        'note': note.trim(),
        'expense_date': dateOnly(date ?? DateTime.now()),
        'payment_method': fromCash ? 'cash' : 'other',
        if (warehouseId.isNotEmpty) 'warehouse_id': warehouseId,
      });

  Future<void> deleteExpense(String id) =>
      _sb.from('expenses').delete().eq('id', id);

  /// Айдың сатылымдары (бір реттік оқу — пайда-шығын есебі үшін).
  Future<List<SaleModel>> salesForMonth(DateTime month) =>
      salesBetween(DateTime(month.year, month.month, 1),
          DateTime(month.year, month.month + 1, 1));

  Future<List<SaleModel>> salesBetween(DateTime from, DateTime to) async {
    final rows = await _sb
        .from('sales_history')
        .select()
        .eq('owner_uid', _ownerUid)
        .gte('sale_date', from.toUtc().toIso8601String())
        .lt('sale_date', to.toUtc().toIso8601String())
        .order('sale_date', ascending: false)
        .limit(10000);
    return rows.map(SaleModel.fromMap).toList();
  }

  // ── Сатушы комиссиясы ──────────────────────────────────────────────────────

  /// сатушы id → пайыз.
  Future<Map<String, double>> commissions() async {
    final rows = await _sb
        .from('seller_commissions')
        .select('seller_id,percent')
        .eq('owner_uid', _ownerUid);
    return {
      for (final r in rows)
        r['seller_id'] as String: (r['percent'] as num?)?.toDouble() ?? 0,
    };
  }

  Future<void> setCommission(String sellerId, double percent) =>
      _sb.from('seller_commissions').upsert({
        'owner_uid': _uid,
        'seller_id': sellerId,
        'percent': percent,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });

  /// Иенің белсенді сатушылары: id → аты.
  Future<Map<String, String>> activeSellers() async {
    final rows = await _sb
        .from('users')
        .select('id,name,role,join_status')
        .eq('owner_id', _uid);
    return {
      for (final r in rows)
        if (r['role'] == 'seller' && r['join_status'] == 'active')
          r['id'] as String: (r['name'] as String?) ?? '',
    };
  }

  // ── Касса ауысымы ──────────────────────────────────────────────────────────

  /// Менің ашық ауысымым (жоқ болса null).
  Future<CashShift?> myOpenShift() async {
    final row = await _sb
        .from('cash_shifts')
        .select()
        .eq('seller_id', _uid)
        .isFilter('closed_at', null)
        .maybeSingle();
    return row == null ? null : CashShift.fromMap(row);
  }

  /// Соңғы ауысымдар: иесіне — бүкіл дүкендікі, сатушыға — өзінікі (RLS).
  Future<List<CashShift>> recentShifts({int limit = 40}) async {
    final rows = await _sb
        .from('cash_shifts')
        .select()
        .eq('owner_uid', _ownerUid)
        .order('opened_at', ascending: false)
        .limit(limit);
    return rows.map(CashShift.fromMap).toList();
  }

  Future<void> openShift({required double openingCash, String warehouseId = ''}) =>
      _sb.rpc('shift_open', params: {
        'p_warehouse': warehouseId.isEmpty ? null : warehouseId,
        'p_opening_cash': openingCash,
      });

  Future<ShiftPreview> previewShift(String shiftId) async {
    final res = await _sb.rpc('shift_preview', params: {'p_shift': shiftId});
    return ShiftPreview.fromMap(Map<String, dynamic>.from(res as Map));
  }

  /// Ауысымды жабады; айырманы қайтарады (санаған − күтілген).
  Future<double> closeShift(String shiftId,
      {required double countedCash, String note = ''}) async {
    final res = await _sb.rpc('shift_close', params: {
      'p_shift': shiftId,
      'p_counted_cash': countedCash,
      'p_note': note,
    });
    return ((res as Map)['diff'] as num?)?.toDouble() ?? 0;
  }
}

/// Есеп RPC/RLS қателерінің коды (экрандар аударылған мәтінге айналдырады).
String accountingErrorCode(Object e) {
  final s = e.toString();
  for (final code in const [
    'shift_already_open',
    'shift_already_closed',
    'shift_not_found',
    'invalid_amount',
    'warehouse_not_found',
    'not_authorized',
  ]) {
    if (s.contains(code)) return code;
  }
  // Кесте/функция жоқ — 0092 миграциясы әлі қолданылмаған.
  if (s.contains('PGRST202') || s.contains('PGRST205') || s.contains('42P01')) {
    return 'not_deployed';
  }
  return '';
}
