import 'package:flutter/material.dart';

import '../../../core/lang.dart';
import '../../../data/models/accounting_models.dart';
import '../../../data/models/sale_model.dart';
import '../../../data/services/accounting_math.dart';
import '../../../data/services/accounting_service.dart';
import '../../../theme/qoima_design.dart';
import 'accounting_widgets.dart';

/// «Шығындар мен таза пайда» (0092): айлық пайда-шығын есебі + шығын журналы.
///
/// Аналитика экраны жалпы пайданы (сатылым − тауар құны) көрсетеді; мұнда одан
/// жалға алу, жалақы, жарнама сияқты шығындар шегеріліп, НАҚТЫ қалған ақша
/// шығады.
class FinanceScreen extends StatefulWidget {
  const FinanceScreen({super.key});

  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  final _service = AccountingService();
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _loading = true;
  Object? _error;
  List<Expense> _expenses = const [];
  List<SaleModel> _sales = const [];
  int _loadSeq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final seq = ++_loadSeq;
    try {
      final results = await Future.wait([
        _service.expensesForMonth(_month),
        _service.salesForMonth(_month),
      ]);
      // Ай тез ауыстырылса, ескі сұраудың жауабы жаңасын баспасын.
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _expenses = results[0] as List<Expense>;
        _sales = results[1] as List<SaleModel>;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  void _setMonth(DateTime m) {
    setState(() {
      _month = m;
      _loading = true;
    });
    _load();
  }

  Future<void> _addExpense() async {
    final entry = await askAmount(
      context,
      title: tr('Новый расход', 'Жаңа шығын'),
      categories: kExpenseCategories,
      askCash: true,
    );
    if (entry == null) return;
    try {
      await _service.addExpense(
        category: entry.category,
        amount: entry.amount,
        note: entry.note,
        date: entry.date,
        fromCash: entry.fromCash,
      );
      // Басқа айға жазылса — сол айға өтеміз (жазба «жоғалып» кетпесін).
      final m = DateTime(entry.date.year, entry.date.month);
      if (m != _month) {
        _setMonth(m);
      } else {
        await _load();
      }
    } catch (e) {
      if (mounted) showAccSnack(context, accountingError(e), error: true);
    }
  }

  Future<void> _delete(Expense e) async {
    setState(() => _expenses = _expenses.where((x) => x.id != e.id).toList());
    try {
      await _service.deleteExpense(e.id);
    } catch (err) {
      if (mounted) showAccSnack(context, accountingError(err), error: true);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pl = computeProfitAndLoss(_sales, _expenses);
    final categories = pl.expensesByCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      backgroundColor: cBg,
      floatingActionButton: _error != null
          ? null
          : FloatingActionButton.extended(
              backgroundColor: cGreenFill,
              onPressed: _addExpense,
              icon: const Icon(Icons.add_rounded, color: Colors.white),
              label: Text(tr('Расход', 'Шығын'),
                  style: manrope(14, FontWeight.w800, color: Colors.white)),
            ),
      body: Column(children: [
        QGradientHeader(
          title: tr('Расходы и прибыль', 'Шығын мен пайда'),
          subtitle: tr('Сколько реально осталось', 'Нақты қанша қалды'),
          showBack: true,
        ),
        MonthSwitcher(month: _month, onChanged: _setMonth),
        Expanded(
          child: AccStateView(
            loading: _loading,
            error: _error,
            onRetry: () {
              setState(() => _loading = true);
              _load();
            },
            child: RefreshIndicator(
              color: cGreen,
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                children: [
                  QCard(
                    child: Column(children: [
                      AccRow(tr('Выручка', 'Түсім'), money(pl.revenue)),
                      AccRow(tr('Себестоимость товара', 'Тауардың өзіндік құны'),
                          '−${money(pl.cost)}'),
                      AccRow(tr('Валовая прибыль', 'Жалпы пайда'),
                          money(pl.gross)),
                      AccRow(tr('Расходы', 'Шығындар'),
                          '−${money(pl.expenses)}'),
                      Divider(color: cLine, height: 18),
                      AccRow(tr('Чистая прибыль', 'Таза пайда'), money(pl.net),
                          bold: true, color: pl.net >= 0 ? cGreen : cRed),
                      if (pl.revenue > 0)
                        Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                              tr('${pl.netMarginPercent.toStringAsFixed(1)}% от выручки',
                                  'түсімнің ${pl.netMarginPercent.toStringAsFixed(1)}%-ы'),
                              style:
                                  manrope(11.5, FontWeight.w600, color: cInk3)),
                        ),
                    ]),
                  ),
                  if (categories.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    QSecLabel(tr('Расходы по статьям', 'Шығын баптары')),
                    QCard(
                      child: Column(children: [
                        for (final c in categories)
                          _CategoryBar(
                            label: expenseCategoryLabel(c.key),
                            amount: c.value,
                            share: pl.expenses <= 0 ? 0 : c.value / pl.expenses,
                          ),
                      ]),
                    ),
                  ],
                  const SizedBox(height: 18),
                  QSecLabel(tr('Журнал расходов', 'Шығын журналы')),
                  if (_expenses.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                          tr('В этом месяце расходов нет. Добавьте аренду, зарплату и другие траты — увидите чистую прибыль.',
                              'Бұл айда шығын жоқ. Жалға алу, жалақы және басқа шығындарды қосыңыз — таза пайданы көресіз.'),
                          textAlign: TextAlign.center,
                          style: manrope(13, FontWeight.w600,
                              color: cInk3, height: 1.4)),
                    ),
                  for (final e in _expenses)
                    Dismissible(
                      key: ValueKey(e.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 18),
                        child: Icon(Icons.delete_outline_rounded, color: cRed),
                      ),
                      confirmDismiss: (_) => confirmDelete(
                          context,
                          tr('Удалить расход на ${money(e.amount)}?',
                              '${money(e.amount)} шығынды өшіру керек пе?')),
                      onDismissed: (_) => _delete(e),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 11),
                        decoration: BoxDecoration(
                          color: cSurface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: cLine),
                        ),
                        child: Row(children: [
                          Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(expenseCategoryLabel(e.category),
                                      style: manrope(13.5, FontWeight.w700,
                                          color: cInk)),
                                  Text(
                                      [
                                        shortDate(e.date),
                                        if (e.paymentMethod == 'cash')
                                          tr('из кассы', 'кассадан'),
                                        if (e.note.isNotEmpty) e.note,
                                      ].join(' · '),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: manrope(11.5, FontWeight.w500,
                                          color: cInk3)),
                                ]),
                          ),
                          Text('−${money(e.amount)}',
                              style:
                                  manrope(13.5, FontWeight.w800, color: cInk)),
                        ]),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _CategoryBar extends StatelessWidget {
  final String label;
  final double amount;
  final double share;
  const _CategoryBar(
      {required this.label, required this.amount, required this.share});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(children: [
          Row(children: [
            Expanded(
                child: Text(label,
                    style: manrope(13, FontWeight.w600, color: cInk2))),
            Text(money(amount),
                style: manrope(13, FontWeight.w800, color: cInk)),
          ]),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: share.clamp(0, 1).toDouble(),
              minHeight: 6,
              color: cAmber,
              backgroundColor: cLine2,
            ),
          ),
        ]),
      );
}
