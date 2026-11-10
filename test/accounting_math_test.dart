import 'package:flutter_test/flutter_test.dart';
import 'package:qoima/data/models/accounting_models.dart';
import 'package:qoima/data/models/batch_model.dart';
import 'package:qoima/data/models/sale_model.dart';
import 'package:qoima/data/services/accounting_math.dart';
import 'package:qoima/data/services/accounting_service.dart';

SaleModel _sale({
  String productId = 'p1',
  int qty = 1,
  double total = 0,
  double cost = 0,
  String seller = 's1',
  String type = 'sale',
  bool online = false,
}) =>
    SaleModel(
      id: 'x',
      productId: productId,
      batchId: 'b',
      saleDate: DateTime(2026, 11, 10),
      sizesSold: const {},
      selectedSize: '',
      quantity: qty,
      basePrice: total,
      totalPrice: total,
      discountPercent: 0,
      discountAmount: 0,
      sellerId: seller,
      sellerName: '',
      purchasePrice: cost,
      isOnline: online,
      saleType: type,
    );

Expense _exp(String category, double amount) => Expense(
    id: 'e', category: category, amount: amount, note: '', date: DateTime(2026, 11, 1));

BatchModel _batch(Map<String, int> sizes, {Map<String, int> reserved = const {}}) =>
    BatchModel(
      id: 'b',
      dateArrived: DateTime(2026, 10, 1),
      purchasePrice: 0,
      sellingPrice: 100,
      sizesQuantity: sizes,
      reservedSizes: reserved,
    );

void main() {
  group('пайда-шығын', () {
    test('қайтару түсім мен өзіндік құнды шегереді, шығын таза пайданы азайтады', () {
      final pl = computeProfitAndLoss([
        _sale(qty: 2, total: 50000, cost: 15000), // +50000, құны 30000
        _sale(qty: 1, total: 20000, cost: 12000),
        _sale(qty: 1, total: -25000, cost: 15000, type: 'return'),
      ], [
        _exp('rent', 10000),
        _exp('ads', 2500),
        _exp('rent', 500),
      ]);
      expect(pl.revenue, 45000);
      expect(pl.cost, 27000);
      expect(pl.gross, 18000);
      expect(pl.expenses, 13000);
      expect(pl.net, 5000);
      expect(pl.expensesByCategory, {'rent': 10500, 'ads': 2500});
      expect(pl.netMarginPercent, closeTo(11.11, 0.01));
    });

    test('сатылым жоқ ай: бөлу қатесі жоқ', () {
      final pl = computeProfitAndLoss(const [], [_exp('rent', 1000)]);
      expect(pl.net, -1000);
      expect(pl.netMarginPercent, 0);
    });
  });

  group('сатушы комиссиясы', () {
    test('онлайн мен есептен шығару кірмейді, қайтару шегеріледі', () {
      final list = computeSellerEarnings(
        sales: [
          _sale(total: 100000, seller: 's1'),
          _sale(total: -20000, seller: 's1', type: 'return'),
          _sale(total: 50000, seller: 's1', online: true),
          _sale(total: 9000, seller: 's1', type: 'writeoff'),
          _sale(total: 30000, seller: 's2'),
          _sale(total: 70000, seller: 'бөтен'),
        ],
        sellerNames: {'s1': 'Айгүл', 's2': 'Дана', 's3': 'Жаңа'},
        percents: {'s1': 3, 's2': 5},
      );
      expect(list.map((e) => e.sellerId), ['s1', 's2', 's3']);
      expect(list[0].sales, 80000);
      expect(list[0].commission, 2400);
      expect(list[1].commission, 1500);
      expect(list[2].sales, 0);
      expect(list[2].commission, 0);
    });

    test('айда тек қайтару болса комиссия теріс болмайды', () {
      final e = computeSellerEarnings(
        sales: [_sale(total: -5000, seller: 's1', type: 'return')],
        sellerNames: {'s1': 'A'},
        percents: {'s1': 10},
      ).single;
      expect(e.sales, -5000);
      expect(e.commission, 0);
    });
  });

  group('азайған тауар', () {
    test('шекті мөлшер, жақында бітетін, өлі тауар', () {
      final list = computeLowStock(
        batchesByProduct: {
          'az': [_batch({'42': 2, '43': 0})], // қоры аз
          'tez': [_batch({'M': 10})], // 30 күнде 60 сатылды → 5 күнге жетеді
          'kop': [_batch({'M': 50})], // жеткілікті
          'bitti': [_batch({'L': 0})], // бітті, бірақ сатылып тұр
          'oli': [_batch({'L': 0})], // бітті, сатылым жоқ → кірмейді
          'bron': [_batch({'S': 5}, reserved: {'S': 4})], // қолжетімдісі 1
        },
        recentSales: [
          _sale(productId: 'tez', qty: 60),
          _sale(productId: 'kop', qty: 10),
          _sale(productId: 'bitti', qty: 4),
          _sale(productId: 'az', qty: 3),
          _sale(productId: 'az', qty: 1, type: 'return'),
        ],
      );
      final ids = list.map((e) => e.productId).toList();
      expect(ids, containsAll(['az', 'tez', 'bitti', 'bron']));
      expect(ids, isNot(contains('kop')));
      expect(ids, isNot(contains('oli')));
      // Ең шұғылы бірінші: бітіп қалған (0 күн).
      expect(ids.first, 'bitti');
      final tez = list.firstWhere((e) => e.productId == 'tez');
      expect(tez.daysLeft, closeTo(5, 0.001));
      final az = list.firstWhere((e) => e.productId == 'az');
      expect(az.sold, 2);
      expect(az.emptySizes, ['43']);
      expect(list.firstWhere((e) => e.productId == 'bron').available, 1);
      // Сатылымы жоқ тауардың «күні» белгісіз — тізім соңында.
      expect(list.last.daysLeft, isNull);
    });
  });

  group('модельдер', () {
    test('date бағаны жергілікті күн ретінде оқылады (бір күнге жылжымайды)', () {
      final e = Expense.fromMap({
        'id': '1',
        'category': 'rent',
        'amount': 1000,
        'expense_date': '2026-11-01',
      });
      expect(e.date, DateTime(2026, 11, 1));
      expect(dateOnly(DateTime(2026, 3, 5, 23, 59)), '2026-03-05');
    });

    test('ауысым айырмасы: санаған − күтілген', () {
      final s = CashShift.fromMap({
        'id': '1',
        'seller_id': 's',
        'opened_at': '2026-11-10T04:00:00Z',
        'closed_at': '2026-11-10T13:00:00Z',
        'expected_cash': 38500,
        'counted_cash': 38000,
      });
      expect(s.isOpen, isFalse);
      expect(s.diff, -500);
    });

    test('жеткізуші қарызы көріністен алынады', () {
      final s = Supplier.fromMap({'id': '1', 'name': 'Базар'},
          {'purchased': 500000, 'paid': 200000, 'debt': 300000});
      expect(s.debt, 300000);
      expect(Supplier.fromMap({'id': '2', 'name': 'Жаңа'}).debt, 0);
    });

    test('әр шығын категориясының атауы бар; сатушынікі — ішкі жиын', () {
      for (final c in kExpenseCategories) {
        expect(expenseCategoryLabel(c), isNotEmpty);
      }
      expect(kExpenseCategories.toSet().containsAll(kSellerExpenseCategories), isTrue);
    });

    test('қате кодтары', () {
      expect(accountingErrorCode(Exception('P0001 shift_already_open')), 'shift_already_open');
      expect(accountingErrorCode(Exception('PGRST205 table not found')), 'not_deployed');
      expect(accountingErrorCode(Exception('boom')), '');
    });
  });
}
