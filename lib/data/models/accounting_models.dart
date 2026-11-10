import '../../core/lang.dart';

/// Дүкен иесінің есеп модельдері (0092): жеткізушілер, шығындар, касса
/// ауысымы, сатушы комиссиясы.

DateTime? _dt(dynamic v) =>
    v is String ? DateTime.tryParse(v)?.toLocal() : null;
double _num(dynamic v) => (v as num?)?.toDouble() ?? 0;

/// Күнді (уақытсыз) `YYYY-MM-DD` етіп жазу — Postgres `date` бағанына.
String dateOnly(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime _date(dynamic v) {
  // `date` бағаны уақыт белдеуінсіз келеді — жергілікті күн ретінде оқимыз
  // (UTC деп оқысақ, күн бір күнге жылжып кетуі мүмкін).
  final p = (v as String? ?? '').split('-');
  if (p.length == 3) {
    final y = int.tryParse(p[0]), m = int.tryParse(p[1]), d = int.tryParse(p[2]);
    if (y != null && m != null && d != null) return DateTime(y, m, d);
  }
  return DateTime.now();
}

class Supplier {
  final String id;
  final String name;
  final String phone;
  final String note;
  final bool archived;

  /// supplier_balances көрінісінен (журнал бойынша есептелген).
  final double purchased;
  final double paid;
  final double debt;

  const Supplier({
    required this.id,
    required this.name,
    this.phone = '',
    this.note = '',
    this.archived = false,
    this.purchased = 0,
    this.paid = 0,
    this.debt = 0,
  });

  factory Supplier.fromMap(Map<String, dynamic> m,
          [Map<String, dynamic>? balance]) =>
      Supplier(
        id: m['id'] as String,
        name: m['name'] as String? ?? '',
        phone: m['phone'] as String? ?? '',
        note: m['note'] as String? ?? '',
        archived: m['archived'] as bool? ?? false,
        purchased: _num(balance?['purchased']),
        paid: _num(balance?['paid']),
        debt: _num(balance?['debt']),
      );
}

class SupplierOp {
  final String id;

  /// `purchase` — тауар алынды (қарыз өседі); `payment` — төленді.
  final String kind;
  final double amount;
  final String note;
  final DateTime date;

  const SupplierOp({
    required this.id,
    required this.kind,
    required this.amount,
    required this.note,
    required this.date,
  });

  bool get isPurchase => kind == 'purchase';

  factory SupplierOp.fromMap(Map<String, dynamic> m) => SupplierOp(
        id: m['id'] as String,
        kind: m['kind'] as String? ?? 'purchase',
        amount: _num(m['amount']),
        note: m['note'] as String? ?? '',
        date: _date(m['op_date']),
      );
}

/// Шығын категориялары. ⚠️ Кілттер БД-дағы `expenses.category` check
/// шектеуімен бірдей (0092) — өзгертсеңіз, екеуін бір коммитте өзгертіңіз.
const List<String> kExpenseCategories = [
  'rent',
  'salary',
  'utilities',
  'ads',
  'delivery',
  'tax',
  'supplies',
  'other',
];

/// Сатушы жаза алатын категориялар (кассадан шыққан ұсақ шығын) —
/// `expenses_insert` саясатымен бірдей (0092).
const List<String> kSellerExpenseCategories = ['supplies', 'delivery', 'other'];

String expenseCategoryLabel(String key) {
  switch (key) {
    case 'rent':
      return tr('Аренда', 'Жалға алу');
    case 'salary':
      return tr('Зарплата', 'Жалақы');
    case 'utilities':
      return tr('Коммунальные', 'Коммуналдық');
    case 'ads':
      return tr('Реклама', 'Жарнама');
    case 'delivery':
      return tr('Доставка', 'Жеткізу');
    case 'tax':
      return tr('Налоги', 'Салық');
    case 'supplies':
      return tr('Расходники', 'Шығын материалдар');
    default:
      return tr('Прочее', 'Басқа');
  }
}

class Expense {
  final String id;
  final String category;
  final double amount;
  final String note;
  final DateTime date;

  /// `cash` — кассадан шықты; `other` — басқа жолмен төленді.
  final String paymentMethod;
  final String createdBy;

  const Expense({
    required this.id,
    required this.category,
    required this.amount,
    required this.note,
    required this.date,
    this.paymentMethod = 'other',
    this.createdBy = '',
  });

  factory Expense.fromMap(Map<String, dynamic> m) => Expense(
        id: m['id'] as String,
        category: m['category'] as String? ?? 'other',
        amount: _num(m['amount']),
        note: m['note'] as String? ?? '',
        date: _date(m['expense_date']),
        paymentMethod: m['payment_method'] as String? ?? 'other',
        createdBy: m['created_by'] as String? ?? '',
      );
}

class CashShift {
  final String id;
  final String sellerId;
  final String sellerName;
  final String warehouseId;
  final DateTime openedAt;
  final DateTime? closedAt;
  final double openingCash;
  final double cashSales;
  final double otherSales;
  final double cashExpenses;
  final double expectedCash;
  final double countedCash;
  final String note;

  const CashShift({
    required this.id,
    required this.sellerId,
    required this.sellerName,
    required this.warehouseId,
    required this.openedAt,
    this.closedAt,
    this.openingCash = 0,
    this.cashSales = 0,
    this.otherSales = 0,
    this.cashExpenses = 0,
    this.expectedCash = 0,
    this.countedCash = 0,
    this.note = '',
  });

  bool get isOpen => closedAt == null;

  /// Санаған − күтілген: теріс — жетіспеушілік, оң — артық.
  double get diff => countedCash - expectedCash;

  factory CashShift.fromMap(Map<String, dynamic> m) => CashShift(
        id: m['id'] as String,
        sellerId: m['seller_id'] as String? ?? '',
        sellerName: m['seller_name'] as String? ?? '',
        warehouseId: m['warehouse_id'] as String? ?? '',
        openedAt: _dt(m['opened_at']) ?? DateTime.now(),
        closedAt: _dt(m['closed_at']),
        openingCash: _num(m['opening_cash']),
        cashSales: _num(m['cash_sales']),
        otherSales: _num(m['other_sales']),
        cashExpenses: _num(m['cash_expenses']),
        expectedCash: _num(m['expected_cash']),
        countedCash: _num(m['counted_cash']),
        note: m['note'] as String? ?? '',
      );
}

/// Ашық ауысымның сервер есептеген ағымдағы күйі (`shift_preview`).
class ShiftPreview {
  final double cashSales;
  final double otherSales;
  final double cashExpenses;
  final double expectedCash;

  const ShiftPreview({
    this.cashSales = 0,
    this.otherSales = 0,
    this.cashExpenses = 0,
    this.expectedCash = 0,
  });

  factory ShiftPreview.fromMap(Map<String, dynamic> m) => ShiftPreview(
        cashSales: _num(m['cash_sales']),
        otherSales: _num(m['other_sales']),
        cashExpenses: _num(m['cash_expenses']),
        expectedCash: _num(m['expected_cash']),
      );
}
