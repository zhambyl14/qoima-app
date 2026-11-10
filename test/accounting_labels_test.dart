import 'package:flutter_test/flutter_test.dart';
import 'package:qoima/data/services/accounting_math.dart';
import 'package:qoima/ui/admin/accounting/accounting_widgets.dart';
import 'package:qoima/ui/admin/accounting/commissions_screen.dart';
import 'package:qoima/ui/admin/accounting/low_stock_screen.dart';
import 'package:qoima/ui/admin/accounting/suppliers_screen.dart';
import 'package:qoima/ui/shared/cash_shift_screen.dart';

void main() {
  group('сома оқу', () {
    test('бос орын, үтір, теңге белгісі', () {
      expect(parseAmount('25 000'), 25000);
      expect(parseAmount('1500,50'), 1500.5);
      expect(parseAmount('3000 ₸'), 3000);
      expect(parseAmount('0'), 0);
    });
    test('жарамсыз → null', () {
      expect(parseAmount(''), isNull);
      expect(parseAmount('abc'), isNull);
      expect(parseAmount('-5'), isNull);
      expect(parseAmount('999999999999999'), isNull);
    });
  });

  group('комиссия пайызы (сервердегі 0..50 шегімен бірдей)', () {
    test('жарамды', () {
      expect(parseCommissionPercent('3'), 3);
      expect(parseCommissionPercent('2,5%'), 2.5);
      expect(parseCommissionPercent(''), 0);
      expect(parseCommissionPercent('50'), 50);
    });
    test('жарамсыз', () {
      expect(parseCommissionPercent('51'), isNull);
      expect(parseCommissionPercent('-1'), isNull);
      expect(parseCommissionPercent('көп'), isNull);
    });
  });

  group('ауысым айырмасы', () {
    test('сәйкес / жетіспейді / артық', () {
      expect(shiftDiffLabel(0), contains('сошлась'));
      expect(shiftDiffLabel(0.3), contains('сошлась'));
      expect(shiftDiffLabel(-500), allOf(contains('Недостача'), contains('500')));
      expect(shiftDiffLabel(200), allOf(contains('Излишек'), contains('200')));
    });
  });

  group('жеткізуші қарызы', () {
    test('қарыз / аванс / жоқ', () {
      expect(supplierDebtLabel(300000), contains('долг'));
      expect(supplierDebtLabel(-1000), contains('аванс'));
      expect(supplierDebtLabel(0), contains('нет'));
    });
  });

  group('азайған тауар белгісі', () {
    const done = LowStockEntry(productId: 'a', available: 0, sold: 4, periodDays: 30);
    const fast = LowStockEntry(productId: 'b', available: 2, sold: 30, periodDays: 30);
    const week = LowStockEntry(productId: 'c', available: 6, sold: 30, periodDays: 30);
    const idle = LowStockEntry(productId: 'd', available: 2, sold: 0, periodDays: 30);
    test('мәтін', () {
      expect(lowStockUrgencyLabel(done), contains('Закончился'));
      expect(lowStockUrgencyLabel(fast), contains('2'));
      expect(lowStockUrgencyLabel(week), contains('6'));
      expect(lowStockUrgencyLabel(idle), contains('Мало'));
    });
    test('түс: бітті/≤3 күн — қызыл, қалғаны — сары', () {
      expect(lowStockTone(done), 'red');
      expect(lowStockTone(fast), 'red');
      expect(lowStockTone(week), 'amber');
      expect(lowStockTone(idle), 'amber');
    });
  });

  test('ай атауы екі тілде бар', () {
    for (var m = 1; m <= 12; m++) {
      expect(monthTitle(DateTime(2026, m)), contains('2026'));
    }
  });
}
