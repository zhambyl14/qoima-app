import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_user.dart';
import '../../core/lang.dart';
import '../../core/warehouse_context.dart';
import '../../data/models/accounting_models.dart';
import '../../data/services/accounting_service.dart';
import '../../theme/qoima_design.dart';
import '../admin/accounting/accounting_widgets.dart';

/// Касса ауысымы (0092) — сатушы мен иеге ортақ экран.
///
/// Ашу: кассадағы бастапқы қолма-қол ақша. Жабу: сатушы санаған соманы
/// енгізеді, ал күтілетін соманы СЕРВЕР есептейді (ашылғандағы + қолма-қол
/// сатылым − қайтару − кассадан шыққан шығын). Айырма бірден көрінеді.
/// Иесі барлық сатушының ауысым тарихын көреді.
class CashShiftScreen extends StatefulWidget {
  const CashShiftScreen({super.key});

  @override
  State<CashShiftScreen> createState() => _CashShiftScreenState();
}

class _CashShiftScreenState extends State<CashShiftScreen> {
  final _service = AccountingService();
  bool _loading = true;
  Object? _error;
  CashShift? _open;
  ShiftPreview _preview = const ShiftPreview();
  List<CashShift> _history = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final open = await _service.myOpenShift();
      final results = await Future.wait([
        _service.recentShifts(),
        if (open != null) _service.previewShift(open.id),
      ]);
      if (!mounted) return;
      setState(() {
        _open = open;
        _history = results[0] as List<CashShift>;
        _preview = open != null && results.length > 1
            ? results[1] as ShiftPreview
            : const ShiftPreview();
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

  Future<void> _guard(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) showAccSnack(context, accountingError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openShift() async {
    final wCtx = context.read<WarehouseContext>();
    final user = context.read<AppUser>();
    final warehouseId = wCtx.current?.id ?? user.assignedWarehouseId;
    final entry = await askAmount(
      context,
      title: tr('Открыть смену', 'Ауысымды ашу'),
      subtitle: tr('Сколько наличных сейчас в кассе?',
          'Қазір кассада қанша қолма-қол ақша бар?'),
      amountLabel: tr('Наличные в кассе, ₸', 'Кассадағы қолма-қол, ₸'),
      confirmLabel: tr('Открыть', 'Ашу'),
      showDate: false,
      showNote: false,
      allowZero: true,
    );
    if (entry == null) return;
    await _guard(() => _service.openShift(
        openingCash: entry.amount, warehouseId: warehouseId));
  }

  Future<void> _addCashExpense() async {
    final isOwner = context.read<AppUser>().isAdmin;
    final entry = await askAmount(
      context,
      title: tr('Расход из кассы', 'Кассадан шығын'),
      subtitle: tr('Например: вода, пакеты, доставка. Сумма вычтется из кассы.',
          'Мысалы: су, пакет, жеткізу. Сома кассадан шегеріледі.'),
      categories:
          isOwner ? kExpenseCategories : kSellerExpenseCategories,
      showDate: false,
    );
    if (entry == null) return;
    await _guard(() => _service.addExpense(
          category: entry.category,
          amount: entry.amount,
          note: entry.note,
          fromCash: true,
          warehouseId: _open?.warehouseId ?? '',
        ));
  }

  Future<void> _closeShift() async {
    final shift = _open;
    if (shift == null) return;
    final entry = await askAmount(
      context,
      title: tr('Закрыть смену', 'Ауысымды жабу'),
      subtitle: tr(
          'Пересчитайте наличные в кассе и введите сумму. По расчёту должно быть ${money(_preview.expectedCash)}.',
          'Кассадағы қолма-қол ақшаны санап, соманы енгізіңіз. Есеп бойынша ${money(_preview.expectedCash)} болуы керек.'),
      amountLabel: tr('Наличные по факту, ₸', 'Нақты қолма-қол, ₸'),
      noteHint: tr('Комментарий (если есть расхождение)',
          'Түсініктеме (айырма болса)'),
      confirmLabel: tr('Закрыть смену', 'Ауысымды жабу'),
      showDate: false,
      allowZero: true,
    );
    if (entry == null) return;
    await _guard(() async {
      final diff = await _service.closeShift(shift.id,
          countedCash: entry.amount, note: entry.note);
      if (mounted) showAccSnack(context, shiftDiffLabel(diff), error: diff < 0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isOwner = context.watch<AppUser>().isAdmin;
    final open = _open;
    final closed = _history.where((s) => !s.isOpen).toList();
    final othersOpen =
        _history.where((s) => s.isOpen && s.id != open?.id).toList();

    return Scaffold(
      backgroundColor: cBg,
      body: Column(children: [
        QGradientHeader(
          title: tr('Кассовая смена', 'Касса ауысымы'),
          subtitle: open == null
              ? tr('Смена закрыта', 'Ауысым жабық')
              : tr('Открыта с ${shortDateTime(open.openedAt)}',
                  '${shortDateTime(open.openedAt)} бастап ашық'),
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
                  if (open == null) ...[
                    QCard(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                tr('Начните день с открытия смены',
                                    'Күнді ауысым ашудан бастаңыз'),
                                style:
                                    manrope(15, FontWeight.w800, color: cInk)),
                            const SizedBox(height: 6),
                            Text(
                                tr('В конце дня вы пересчитаете кассу, а приложение само покажет, сходится ли сумма с продажами.',
                                    'Күн соңында кассаны санайсыз, ал қосымша сома сатылыммен сәйкес пе — өзі көрсетеді.'),
                                style: manrope(12.5, FontWeight.w500,
                                    color: cInk2, height: 1.45)),
                          ]),
                    ),
                    const SizedBox(height: 14),
                    QPrimaryButton(
                      label: tr('Открыть смену', 'Ауысымды ашу'),
                      isLoading: _busy,
                      onPressed: _busy ? null : _openShift,
                    ),
                  ] else ...[
                    QCard(
                      child: Column(children: [
                        AccRow(tr('В кассе на начало', 'Басында кассада'),
                            money(open.openingCash)),
                        AccRow(tr('Продажи наличными', 'Қолма-қол сатылым'),
                            '+${money(_preview.cashSales)}'),
                        AccRow(tr('Расходы из кассы', 'Кассадан шығын'),
                            '−${money(_preview.cashExpenses)}'),
                        Divider(color: cLine, height: 18),
                        AccRow(tr('Должно быть в кассе', 'Кассада болуы керек'),
                            money(_preview.expectedCash),
                            bold: true, color: cGreen),
                        const SizedBox(height: 4),
                        AccRow(tr('Безналичные продажи', 'Қолма-қолсыз сатылым'),
                            money(_preview.otherSales)),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    QSoftButton(
                      label: tr('Расход из кассы', 'Кассадан шығын'),
                      tone: 'amber',
                      icon: Icon(Icons.remove_circle_outline_rounded,
                          color: cAmberInk, size: 18),
                      onPressed: _busy ? null : _addCashExpense,
                    ),
                    const SizedBox(height: 10),
                    QPrimaryButton(
                      label: tr('Закрыть смену', 'Ауысымды жабу'),
                      isLoading: _busy,
                      onPressed: _busy ? null : _closeShift,
                    ),
                  ],
                  if (isOwner && othersOpen.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    QSecLabel(tr('Сейчас работают', 'Қазір жұмыста')),
                    for (final s in othersOpen)
                      _ShiftTile(shift: s, showSeller: true),
                  ],
                  if (closed.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    QSecLabel(tr('Закрытые смены', 'Жабылған ауысымдар')),
                    for (final s in closed)
                      _ShiftTile(shift: s, showSeller: isOwner),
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

/// Айырма мәтіні: «Касса сәйкес» / «Жетіспейді 500 ₸» / «Артық 200 ₸».
String shiftDiffLabel(double diff) {
  if (diff.abs() < 0.5) return tr('Касса сошлась', 'Касса сәйкес');
  return diff < 0
      ? tr('Недостача ${money(-diff)}', 'Жетіспейді ${money(-diff)}')
      : tr('Излишек ${money(diff)}', 'Артық ${money(diff)}');
}

class _ShiftTile extends StatelessWidget {
  final CashShift shift;
  final bool showSeller;
  const _ShiftTile({required this.shift, required this.showSeller});

  @override
  Widget build(BuildContext context) {
    final s = shift;
    final ok = s.diff.abs() < 0.5;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: cSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cLine),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(
                showSeller && s.sellerName.isNotEmpty
                    ? s.sellerName
                    : shortDateTime(s.openedAt),
                style: manrope(13.5, FontWeight.w700, color: cInk)),
          ),
          if (s.isOpen)
            QPill(tr('открыта', 'ашық'), tone: 'blue')
          else
            QPill(shiftDiffLabel(s.diff),
                tone: ok ? 'green' : (s.diff < 0 ? 'red' : 'amber')),
        ]),
        const SizedBox(height: 3),
        Text(
            s.isOpen
                ? tr('с ${shortDateTime(s.openedAt)} · в кассе было ${money(s.openingCash)}',
                    '${shortDateTime(s.openedAt)} бастап · кассада ${money(s.openingCash)} болған')
                : '${shortDateTime(s.openedAt)} – ${shortDateTime(s.closedAt!)} · '
                    '${tr('наличные', 'қолма-қол')} ${money(s.cashSales)} · '
                    '${tr('безнал', 'қолма-қолсыз')} ${money(s.otherSales)}',
            style: manrope(11.5, FontWeight.w500, color: cInk3, height: 1.35)),
        if (s.note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(s.note,
                style: manrope(11.5, FontWeight.w600, color: cInk2)),
          ),
      ]),
    );
  }
}
