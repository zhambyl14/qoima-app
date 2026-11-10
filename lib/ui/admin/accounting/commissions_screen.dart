import 'package:flutter/material.dart';

import '../../../core/lang.dart';
import '../../../data/models/sale_model.dart';
import '../../../data/services/accounting_math.dart';
import '../../../data/services/accounting_service.dart';
import '../../../theme/qoima_design.dart';
import 'accounting_widgets.dart';

/// Сатушылардың сатылымнан алатын пайызы және айлық есебі (0092).
class CommissionsScreen extends StatefulWidget {
  const CommissionsScreen({super.key});

  @override
  State<CommissionsScreen> createState() => _CommissionsScreenState();
}

class _CommissionsScreenState extends State<CommissionsScreen> {
  final _service = AccountingService();
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _loading = true;
  Object? _error;
  Map<String, String> _sellers = const {};
  Map<String, double> _percents = const {};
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
        _service.activeSellers(),
        _service.commissions(),
        _service.salesForMonth(_month),
      ]);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _sellers = results[0] as Map<String, String>;
        _percents = results[1] as Map<String, double>;
        _sales = results[2] as List<SaleModel>;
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

  Future<void> _editPercent(SellerEarning e) async {
    final ctrl = TextEditingController(
        text: e.percent == 0 ? '' : _fmtPercent(e.percent));
    final value = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(e.sellerName,
            style: manrope(17, FontWeight.w800, color: cInk)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: manrope(18, FontWeight.w800, color: cInk),
          decoration: InputDecoration(
            labelText: tr('Процент от продаж', 'Сатылымнан пайыз'),
            helperText: tr('От 0 до 50. 0 — без комиссии.',
                '0-ден 50-ге дейін. 0 — комиссиясыз.'),
            suffixText: '%',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Отмена', 'Болдырмау'),
                  style: manrope(14, FontWeight.w700, color: cInk3))),
          TextButton(
              onPressed: () {
                final v = parseCommissionPercent(ctrl.text);
                if (v == null) return;
                Navigator.pop(ctx, v);
              },
              child: Text(tr('Сохранить', 'Сақтау'),
                  style: manrope(14, FontWeight.w800, color: cGreen))),
        ],
      ),
    );
    if (value == null) return;
    try {
      await _service.setCommission(e.sellerId, value);
      await _load();
    } catch (err) {
      if (mounted) showAccSnack(context, accountingError(err), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final earnings = computeSellerEarnings(
        sales: _sales, sellerNames: _sellers, percents: _percents);
    final total = earnings.fold<double>(0, (a, e) => a + e.commission);

    return Scaffold(
      backgroundColor: cBg,
      body: Column(children: [
        QGradientHeader(
          title: tr('Зарплата продавцов', 'Сатушылар жалақысы'),
          subtitle: tr('К выплате: ${money(total)}', 'Төленетіні: ${money(total)}'),
          showBack: true,
        ),
        MonthSwitcher(
          month: _month,
          onChanged: (m) {
            setState(() {
              _month = m;
              _loading = true;
            });
            _load();
          },
        ),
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
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                children: [
                  if (earnings.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 60),
                      child: Text(
                          tr('У вас пока нет продавцов.',
                              'Сізде әзірге сатушы жоқ.'),
                          textAlign: TextAlign.center,
                          style: manrope(13.5, FontWeight.w600, color: cInk2)),
                    ),
                  for (final e in earnings) ...[
                    InkWell(
                      onTap: () => _editPercent(e),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cSurface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: cLine),
                        ),
                        child: Column(children: [
                          Row(children: [
                            Expanded(
                              child: Text(
                                  e.sellerName.isEmpty
                                      ? tr('Продавец', 'Сатушы')
                                      : e.sellerName,
                                  style: manrope(14.5, FontWeight.w700,
                                      color: cInk)),
                            ),
                            QPill('${_fmtPercent(e.percent)}%',
                                tone: e.percent > 0 ? 'green' : 'gray'),
                            const SizedBox(width: 4),
                            Icon(Icons.edit_outlined, size: 16, color: cInk3),
                          ]),
                          const SizedBox(height: 8),
                          AccRow(tr('Продажи за месяц', 'Айлық сатылым'),
                              money(e.sales)),
                          AccRow(tr('Комиссия', 'Комиссия'),
                              money(e.commission),
                              bold: true, color: cGreen),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (earnings.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                          tr('Считаются продажи на кассе за вычетом возвратов. Онлайн-заказы в комиссию не входят.',
                              'Қайтарулар шегерілген кассадағы сатылым есептеледі. Онлайн тапсырыстар комиссияға кірмейді.'),
                          style: manrope(11.5, FontWeight.w500,
                              color: cInk3, height: 1.4)),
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

String _fmtPercent(double p) =>
    p == p.roundToDouble() ? p.toStringAsFixed(0) : p.toString();

/// «3», «2,5» → пайыз (0..50, сервердегі check-пен бірдей). Жарамсыз → null;
/// бос жол → 0.
double? parseCommissionPercent(String raw) {
  final s = raw.trim().replaceAll(',', '.').replaceAll('%', '');
  if (s.isEmpty) return 0;
  final v = double.tryParse(s);
  if (v == null || v < 0 || v > 50) return null;
  return double.parse(v.toStringAsFixed(2));
}
