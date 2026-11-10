import 'package:flutter/material.dart';

import '../../../core/lang.dart';
import '../../../data/models/accounting_models.dart';
import '../../../data/services/accounting_service.dart';
import '../../../theme/qoima_design.dart';
import 'accounting_widgets.dart';

/// Жеткізушілер: кімнен тауар аламын, кімге қанша қарызбын (0092).
class SuppliersScreen extends StatefulWidget {
  const SuppliersScreen({super.key});

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  final _service = AccountingService();
  bool _loading = true;
  Object? _error;
  List<Supplier> _suppliers = const [];
  bool _showArchived = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await _service.suppliers();
      if (!mounted) return;
      setState(() {
        _suppliers = list;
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

  Future<void> _add() async {
    final data = await showSupplierForm(context);
    if (data == null) return;
    try {
      await _service.addSupplier(
          name: data.name, phone: data.phone, note: data.note);
      await _load();
    } catch (e) {
      if (mounted) showAccSnack(context, accountingError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible =
        _suppliers.where((s) => _showArchived || !s.archived).toList();
    final totalDebt = _suppliers
        .where((s) => !s.archived)
        .fold<double>(0, (a, s) => a + (s.debt > 0 ? s.debt : 0));
    final hasArchived = _suppliers.any((s) => s.archived);

    return Scaffold(
      backgroundColor: cBg,
      floatingActionButton: _loading || _error != null
          ? null
          : FloatingActionButton.extended(
              backgroundColor: cGreenFill,
              onPressed: _add,
              icon: const Icon(Icons.add_rounded, color: Colors.white),
              label: Text(tr('Поставщик', 'Жеткізуші'),
                  style: manrope(14, FontWeight.w800, color: Colors.white)),
            ),
      body: Column(children: [
        QGradientHeader(
          title: tr('Поставщики', 'Жеткізушілер'),
          subtitle: totalDebt > 0
              ? tr('Ваш долг: ${money(totalDebt)}', 'Қарызыңыз: ${money(totalDebt)}')
              : tr('Долгов нет', 'Қарыз жоқ'),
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
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                children: [
                  if (visible.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 60),
                      child: Column(children: [
                        Icon(Icons.local_shipping_outlined,
                            size: 48, color: cInk3.withValues(alpha: 0.5)),
                        const SizedBox(height: 12),
                        Text(
                            tr('Добавьте поставщиков, чтобы видеть, кому и сколько вы должны.',
                                'Кімге қанша қарыз екеніңізді көру үшін жеткізушілерді қосыңыз.'),
                            textAlign: TextAlign.center,
                            style: manrope(13.5, FontWeight.w600,
                                color: cInk2, height: 1.4)),
                      ]),
                    ),
                  for (final s in visible) ...[
                    _SupplierTile(
                      supplier: s,
                      onTap: () async {
                        await Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    SupplierDetailScreen(supplier: s)));
                        _load();
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (hasArchived)
                    TextButton(
                      onPressed: () =>
                          setState(() => _showArchived = !_showArchived),
                      child: Text(
                          _showArchived
                              ? tr('Скрыть архивных', 'Мұрағаттағыларды жасыру')
                              : tr('Показать архивных',
                                  'Мұрағаттағыларды көрсету'),
                          style: manrope(13, FontWeight.w700, color: cInk3)),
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

class _SupplierTile extends StatelessWidget {
  final Supplier supplier;
  final VoidCallback onTap;
  const _SupplierTile({required this.supplier, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = supplier;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        decoration: BoxDecoration(
          color: cSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cLine),
        ),
        child: Row(children: [
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.name,
                      style: manrope(14.5, FontWeight.w700,
                          color: s.archived ? cInk3 : cInk)),
                  if (s.phone.isNotEmpty || s.archived)
                    Text(
                        s.archived
                            ? tr('в архиве', 'мұрағатта')
                            : s.phone,
                        style: manrope(12, FontWeight.w500, color: cInk3)),
                ]),
          ),
          Text(supplierDebtLabel(s.debt),
              style: manrope(13.5, FontWeight.w800,
                  color: s.debt > 0
                      ? cRed
                      : s.debt < 0
                          ? cBlue
                          : cInk3)),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, color: cInk3, size: 20),
        ]),
      ),
    );
  }
}

/// Қарыз белгісі: оң — біз қарызбыз, теріс — артық төлегенбіз (аванс).
String supplierDebtLabel(double debt) => debt > 0
    ? tr('долг ${money(debt)}', 'қарыз ${money(debt)}')
    : debt < 0
        ? tr('аванс ${money(-debt)}', 'аванс ${money(-debt)}')
        : tr('нет долга', 'қарыз жоқ');

class SupplierFormData {
  final String name;
  final String phone;
  final String note;
  const SupplierFormData(this.name, this.phone, this.note);
}

Future<SupplierFormData?> showSupplierForm(BuildContext context,
    {Supplier? initial}) {
  final name = TextEditingController(text: initial?.name ?? '');
  final phone = TextEditingController(text: initial?.phone ?? '');
  final note = TextEditingController(text: initial?.note ?? '');
  return showDialog<SupplierFormData>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: cSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
          initial == null
              ? tr('Новый поставщик', 'Жаңа жеткізуші')
              : tr('Поставщик', 'Жеткізуші'),
          style: manrope(17, FontWeight.w800, color: cInk)),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: name,
            autofocus: initial == null,
            maxLength: 80,
            style: manrope(14.5, FontWeight.w600, color: cInk),
            decoration: InputDecoration(
                labelText: tr('Название / имя', 'Атауы / аты'),
                counterText: ''),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: phone,
            maxLength: 30,
            keyboardType: TextInputType.phone,
            style: manrope(14.5, FontWeight.w600, color: cInk),
            decoration: InputDecoration(
                labelText: tr('Телефон', 'Телефон'), counterText: ''),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: note,
            maxLength: 300,
            maxLines: 2,
            style: manrope(14, FontWeight.w600, color: cInk),
            decoration: InputDecoration(
                labelText: tr('Заметка', 'Жазба'), counterText: ''),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Отмена', 'Болдырмау'),
                style: manrope(14, FontWeight.w700, color: cInk3))),
        TextButton(
            onPressed: () {
              if (name.text.trim().isEmpty) return;
              Navigator.pop(
                  ctx,
                  SupplierFormData(
                      name.text.trim(), phone.text.trim(), note.text.trim()));
            },
            child: Text(tr('Сохранить', 'Сақтау'),
                style: manrope(14, FontWeight.w800, color: cGreen))),
      ],
    ),
  );
}

/// Бір жеткізушімен есеп айырысу журналы.
class SupplierDetailScreen extends StatefulWidget {
  final Supplier supplier;
  const SupplierDetailScreen({super.key, required this.supplier});

  @override
  State<SupplierDetailScreen> createState() => _SupplierDetailScreenState();
}

class _SupplierDetailScreenState extends State<SupplierDetailScreen> {
  final _service = AccountingService();
  late Supplier _supplier = widget.supplier;
  bool _loading = true;
  Object? _error;
  List<SupplierOp> _ops = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait(
          [_service.supplierOps(_supplier.id), _service.suppliers()]);
      if (!mounted) return;
      final all = results[1] as List<Supplier>;
      setState(() {
        _ops = results[0] as List<SupplierOp>;
        _supplier = all.firstWhere((s) => s.id == _supplier.id,
            orElse: () => _supplier);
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

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) showAccSnack(context, accountingError(e), error: true);
    }
  }

  Future<void> _addOp(String kind) async {
    final entry = await askAmount(
      context,
      title: kind == 'purchase'
          ? tr('Получен товар', 'Тауар алынды')
          : tr('Оплата поставщику', 'Жеткізушіге төлем'),
      subtitle: kind == 'purchase'
          ? tr('Сумма прихода увеличит ваш долг перед поставщиком.',
              'Кіріс сомасы жеткізуші алдындағы қарызыңызды арттырады.')
          : tr('Оплата уменьшит долг.', 'Төлем қарызды азайтады.'),
      noteHint: kind == 'purchase'
          ? tr('Что привезли (необязательно)', 'Не әкелінді (міндетті емес)')
          : null,
    );
    if (entry == null) return;
    await _run(() => _service.addSupplierOp(
          supplierId: _supplier.id,
          kind: kind,
          amount: entry.amount,
          note: entry.note,
          date: entry.date,
        ));
  }

  Future<void> _edit() async {
    final data = await showSupplierForm(context, initial: _supplier);
    if (data == null) return;
    await _run(() => _service.updateSupplier(_supplier.id,
        name: data.name, phone: data.phone, note: data.note));
  }

  @override
  Widget build(BuildContext context) {
    final s = _supplier;
    return Scaffold(
      backgroundColor: cBg,
      body: Column(children: [
        QGradientHeader(
          title: s.name,
          subtitle: supplierDebtLabel(s.debt),
          showBack: true,
          action: QHeaderBtn(Icons.edit_outlined, onTap: _edit),
        ),
        Expanded(
          child: AccStateView(
            loading: _loading,
            error: _error,
            onRetry: () {
              setState(() => _loading = true);
              _load();
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              children: [
                QCard(
                  child: Column(children: [
                    AccRow(tr('Получено товара', 'Алынған тауар'),
                        money(s.purchased)),
                    AccRow(tr('Оплачено', 'Төленді'), money(s.paid)),
                    Divider(color: cLine, height: 16),
                    AccRow(
                        s.debt < 0
                            ? tr('Аванс у поставщика', 'Жеткізушідегі аванс')
                            : tr('Ваш долг', 'Қарызыңыз'),
                        money(s.debt.abs()),
                        bold: true,
                        color: s.debt > 0 ? cRed : cInk),
                    if (s.phone.isNotEmpty || s.note.isNotEmpty) ...[
                      Divider(color: cLine, height: 16),
                      if (s.phone.isNotEmpty)
                        AccRow(tr('Телефон', 'Телефон'), s.phone),
                      if (s.note.isNotEmpty)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(s.note,
                              style: manrope(12.5, FontWeight.w500,
                                  color: cInk3, height: 1.4)),
                        ),
                    ],
                  ]),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: QSoftButton(
                      label: tr('Приход', 'Кіріс'),
                      tone: 'amber',
                      icon: Icon(Icons.south_west_rounded,
                          color: cAmberInk, size: 18),
                      onPressed: () => _addOp('purchase'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: QSoftButton(
                      label: tr('Оплата', 'Төлем'),
                      icon: Icon(Icons.north_east_rounded,
                          color: cGreen, size: 18),
                      onPressed: () => _addOp('payment'),
                    ),
                  ),
                ]),
                const SizedBox(height: 20),
                QSecLabel(tr('История', 'Тарих')),
                if (_ops.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(tr('Операций пока нет', 'Әзірге операция жоқ'),
                        textAlign: TextAlign.center,
                        style: manrope(13, FontWeight.w600, color: cInk3)),
                  ),
                for (final op in _ops)
                  Dismissible(
                    key: ValueKey(op.id),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 18),
                      child: Icon(Icons.delete_outline_rounded, color: cRed),
                    ),
                    confirmDismiss: (_) => confirmDelete(
                        context,
                        tr('Удалить запись на ${money(op.amount)}?',
                            '${money(op.amount)} жазбасын өшіру керек пе?')),
                    onDismissed: (_) {
                      setState(() => _ops =
                          _ops.where((o) => o.id != op.id).toList());
                      _run(() => _service.deleteSupplierOp(op.id));
                    },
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
                        Icon(
                            op.isPurchase
                                ? Icons.south_west_rounded
                                : Icons.north_east_rounded,
                            size: 18,
                            color: op.isPurchase ? cAmber : cGreen),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    op.isPurchase
                                        ? tr('Приход товара', 'Тауар кірісі')
                                        : tr('Оплата', 'Төлем'),
                                    style: manrope(13.5, FontWeight.w700,
                                        color: cInk)),
                                Text(
                                    op.note.isEmpty
                                        ? shortDate(op.date)
                                        : '${shortDate(op.date)} · ${op.note}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: manrope(11.5, FontWeight.w500,
                                        color: cInk3)),
                              ]),
                        ),
                        Text(
                            '${op.isPurchase ? '+' : '−'}${money(op.amount)}',
                            style: manrope(13.5, FontWeight.w800,
                                color: op.isPurchase ? cAmberInk : cGreen)),
                      ]),
                    ),
                  ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: () => _run(() => _service.setSupplierArchived(
                      s.id, !s.archived)),
                  child: Text(
                      s.archived
                          ? tr('Вернуть из архива', 'Мұрағаттан қайтару')
                          : tr('Убрать в архив', 'Мұрағатқа жіберу'),
                      style: manrope(13, FontWeight.w700, color: cInk3)),
                ),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}
