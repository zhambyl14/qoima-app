import 'package:flutter/material.dart';

import '../../../core/lang.dart';
import '../../../data/models/batch_model.dart';
import '../../../data/services/accounting_math.dart';
import '../../../data/services/accounting_service.dart';
import '../../../data/services/firestore_service.dart';
import '../../../theme/qoima_design.dart';
import '../products/product_detail_screen.dart';
import 'accounting_widgets.dart';

/// «Қайта әкелу керек» — қоры азайған және жақын күндері бітетін тауарлар.
///
/// Соңғы 30 күндегі сату қарқыны бойынша «қор неше күнге жетеді» есептеледі
/// (accounting_math.computeLowStock). «Сұраныс сигналынан» айырмашылығы:
/// ол клиенттің қызығушылығын (таңдаулы) көрсетеді, бұл — нақты сатылымды.
class LowStockScreen extends StatefulWidget {
  const LowStockScreen({super.key});

  @override
  State<LowStockScreen> createState() => _LowStockScreenState();
}

class _LowStockScreenState extends State<LowStockScreen> {
  static const _periodDays = 30;
  final _service = FirestoreService();
  final _accounting = AccountingService();
  bool _loading = true;
  Object? _error;
  List<LowStockEntry> _entries = const [];
  Map<String, String> _names = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final now = DateTime.now();
      final grouped = _service.getAllBatchesGrouped();
      final sales = _accounting.salesBetween(
          now.subtract(const Duration(days: _periodDays)), now);
      final (Map<String, List<BatchModel>> batches, Map<String, String> names) =
          await grouped;
      final entries = computeLowStock(
        batchesByProduct: batches,
        recentSales: await sales,
        periodDays: _periodDays,
      );
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _names = names;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  Future<void> _openProduct(String id) async {
    final product = await _service.getProduct(id);
    if (product == null || !mounted) return;
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => ProductDetailScreen(product: product)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cBg,
      body: Column(children: [
        QGradientHeader(
          title: tr('Пора довезти', 'Қайта әкелу керек'),
          subtitle: tr('${_entries.length} товаров на исходе',
              '${_entries.length} тауар бітуге жақын'),
          showBack: true,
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
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                children: [
                  if (_entries.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 60),
                      child: Column(children: [
                        Icon(Icons.inventory_rounded,
                            size: 48, color: cGreen.withValues(alpha: 0.5)),
                        const SizedBox(height: 12),
                        Text(
                            tr('Запасов достаточно — довозить пока нечего.',
                                'Қор жеткілікті — әзірге әкелетін ештеңе жоқ.'),
                            textAlign: TextAlign.center,
                            style: manrope(13.5, FontWeight.w600,
                                color: cInk2, height: 1.4)),
                      ]),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                          tr('Считаем по продажам за последние $_periodDays дней. Сверху — самое срочное.',
                              'Соңғы $_periodDays күндегі сатылым бойынша есептелген. Жоғарыда — ең шұғылы.'),
                          style: manrope(12, FontWeight.w500,
                              color: cInk3, height: 1.4)),
                    ),
                  for (final e in _entries) ...[
                    InkWell(
                      onTap: () => _openProduct(e.productId),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cSurface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: cLine),
                        ),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Expanded(
                                  child: Text(_names[e.productId] ?? '',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: manrope(14, FontWeight.w700,
                                          color: cInk)),
                                ),
                                const SizedBox(width: 8),
                                QPill(lowStockUrgencyLabel(e),
                                    tone: lowStockTone(e)),
                              ]),
                              const SizedBox(height: 6),
                              Text(
                                  tr('Осталось ${e.available} шт. · продано за $_periodDays дн.: ${e.sold}',
                                      '${e.available} дана қалды · $_periodDays күнде сатылды: ${e.sold}'),
                                  style: manrope(12, FontWeight.w500,
                                      color: cInk2)),
                              if (e.emptySizes.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Text(
                                      tr('Закончились размеры: ${e.emptySizes.join(', ')}',
                                          'Біткен өлшемдер: ${e.emptySizes.join(', ')}'),
                                      style: manrope(12, FontWeight.w600,
                                          color: cRedInk)),
                                ),
                            ]),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// «Бітті» / «≈3 күнге жетеді» / «Аз қалды».
String lowStockUrgencyLabel(LowStockEntry e) {
  if (e.available <= 0) return tr('Закончился', 'Бітті');
  final days = e.daysLeft;
  if (days == null) return tr('Мало', 'Аз қалды');
  final d = days < 1 ? 1 : days.round();
  return tr('≈ на $d дн.', '≈ $d күнге');
}

String lowStockTone(LowStockEntry e) {
  if (e.available <= 0) return 'red';
  final days = e.daysLeft;
  if (days != null && days <= 3) return 'red';
  return 'amber';
}
