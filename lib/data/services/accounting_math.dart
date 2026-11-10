import '../models/accounting_models.dart';
import '../models/batch_model.dart';
import '../models/sale_model.dart';

/// Есеп формулалары — таза функциялар (желі де, UI де жоқ; тесттеледі).

/// Айлық пайда-шығын. Формулалар аналитика экранымен бірдей:
/// түсім = Σ total_price (қайтару теріс → өзі шегеріледі);
/// өзіндік құн = Σ purchase_price × quantity (қайтаруда теріс).
class ProfitAndLoss {
  final double revenue;
  final double cost;
  final double expenses;
  final Map<String, double> expensesByCategory;

  const ProfitAndLoss({
    required this.revenue,
    required this.cost,
    required this.expenses,
    required this.expensesByCategory,
  });

  /// Жалпы пайда (сатылым − тауардың өзіндік құны).
  double get gross => revenue - cost;

  /// Таза пайда (жалпы пайда − шығындар).
  double get net => gross - expenses;

  /// Таза пайданың түсімдегі үлесі, % (түсім жоқ болса 0).
  double get netMarginPercent => revenue <= 0 ? 0 : net / revenue * 100;
}

ProfitAndLoss computeProfitAndLoss(
    Iterable<SaleModel> sales, Iterable<Expense> expenses) {
  var revenue = 0.0;
  var cost = 0.0;
  for (final s in sales) {
    revenue += s.totalPrice;
    cost += (s.isReturn ? -1 : 1) * s.purchasePrice * s.quantity;
  }
  final byCat = <String, double>{};
  var total = 0.0;
  for (final e in expenses) {
    byCat[e.category] = (byCat[e.category] ?? 0) + e.amount;
    total += e.amount;
  }
  return ProfitAndLoss(
      revenue: revenue, cost: cost, expenses: total, expensesByCategory: byCat);
}

/// Сатушының айлық нәтижесі мен комиссиясы.
class SellerEarning {
  final String sellerId;
  final String sellerName;

  /// Таза сатылым (қайтарулар шегерілген), ₸.
  final double sales;
  final double percent;

  const SellerEarning({
    required this.sellerId,
    required this.sellerName,
    required this.sales,
    required this.percent,
  });

  /// Комиссия: теріс сатылымнан (айда тек қайтару болса) комиссия алынбайды.
  double get commission => sales <= 0 ? 0 : sales * percent / 100;
}

/// Сатушылар бойынша комиссия. Тек кассадағы сатылым мен қайтару есептеледі:
/// онлайн тапсырыс (`isOnline`), есептен шығару (`writeoff`) кірмейді.
List<SellerEarning> computeSellerEarnings({
  required Iterable<SaleModel> sales,
  required Map<String, String> sellerNames,
  required Map<String, double> percents,
}) {
  final totals = <String, double>{for (final id in sellerNames.keys) id: 0};
  for (final s in sales) {
    if (s.isOnline || s.isWriteOff) continue;
    if (!totals.containsKey(s.sellerId)) continue;
    totals[s.sellerId] = totals[s.sellerId]! + s.totalPrice;
  }
  final out = [
    for (final e in totals.entries)
      SellerEarning(
        sellerId: e.key,
        sellerName: sellerNames[e.key] ?? '',
        sales: e.value,
        percent: percents[e.key] ?? 0,
      ),
  ]..sort((a, b) => b.sales.compareTo(a.sales));
  return out;
}

/// Қоры азайған тауар.
class LowStockEntry {
  final String productId;

  /// Қолжетімді дана (брондалғандар шегерілген).
  final int available;

  /// Соңғы [periodDays] күнде сатылған дана (қайтарулар шегерілген).
  final int sold;
  final int periodDays;

  /// Бітіп қалған размерлер (қоймада бұрын болған, қазір 0).
  final List<String> emptySizes;

  const LowStockEntry({
    required this.productId,
    required this.available,
    required this.sold,
    required this.periodDays,
    this.emptySizes = const [],
  });

  /// Осы қарқынмен қор неше күнге жетеді. Сатылым жоқ болса — null.
  double? get daysLeft => sold <= 0 ? null : available / (sold / periodDays);
}

/// Қайта әкелу керек тауарлар: қоры [threshold]-тан аз/тең НЕ [soonDays]
/// күнде бітетіндер. Сатылымы да, қоры да жоқ (өлі) тауар кірмейді.
/// Нәтиже — ең шұғылы бірінші.
List<LowStockEntry> computeLowStock({
  required Map<String, List<BatchModel>> batchesByProduct,
  required Iterable<SaleModel> recentSales,
  int periodDays = 30,
  int threshold = 3,
  int soonDays = 7,
}) {
  final sold = <String, int>{};
  for (final s in recentSales) {
    if (s.isWriteOff || s.isService || s.productId.isEmpty) continue;
    sold[s.productId] =
        (sold[s.productId] ?? 0) + (s.isReturn ? -s.quantity : s.quantity);
  }
  final out = <LowStockEntry>[];
  batchesByProduct.forEach((productId, batches) {
    var available = 0;
    final perSize = <String, int>{};
    for (final b in batches) {
      available += b.totalAvailable;
      for (final size in b.sizesQuantity.keys) {
        perSize[size] = (perSize[size] ?? 0) + b.availableForSize(size);
      }
    }
    final soldQty = sold[productId] ?? 0;
    final entry = LowStockEntry(
      productId: productId,
      available: available,
      sold: soldQty < 0 ? 0 : soldQty,
      periodDays: periodDays,
      emptySizes: [
        for (final e in perSize.entries)
          if (e.value <= 0) e.key
      ]..sort(),
    );
    if (available <= 0 && entry.sold <= 0) return; // өлі тауар
    final days = entry.daysLeft;
    final low = available <= threshold;
    final soon = days != null && days <= soonDays;
    if (low || soon) out.add(entry);
  });
  out.sort((a, b) {
    final da = a.daysLeft ?? double.infinity;
    final db = b.daysLeft ?? double.infinity;
    final c = da.compareTo(db);
    return c != 0 ? c : a.available.compareTo(b.available);
  });
  return out;
}
