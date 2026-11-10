import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/error_text.dart';
import '../../../core/lang.dart';
import '../../../data/models/accounting_models.dart';
import '../../../data/services/accounting_service.dart';
import '../../../theme/qoima_design.dart';

/// Есеп экрандарының ортақ бөлшектері: сома енгізу парағы, ай ауыстырғыш,
/// қате мәтіні.

/// Есеп қатесі → аударылған түсінікті мәтін.
String accountingError(Object e) {
  switch (accountingErrorCode(e)) {
    case 'shift_already_open':
      return tr('У вас уже есть открытая смена.', 'Сізде ашық ауысым бар.');
    case 'shift_already_closed':
      return tr('Смена уже закрыта.', 'Ауысым жабылып қойған.');
    case 'shift_not_found':
      return tr('Смена не найдена.', 'Ауысым табылмады.');
    case 'invalid_amount':
      return tr('Некорректная сумма.', 'Сома қате.');
    case 'warehouse_not_found':
      return tr('Склад не найден.', 'Қойма табылмады.');
    case 'not_authorized':
      return tr('Нет доступа.', 'Рұқсат жоқ.');
    case 'not_deployed':
      return tr(
          'Раздел ещё не включён на сервере. Обратитесь в поддержку Qoima.',
          'Бөлім серверде әлі қосылмаған. Qoima қолдауына жазыңыз.');
  }
  return friendlyError(e);
}

/// «25 000,50» / «25000.5» → 25000.5. Бос/теріс/жарамсыз → null.
double? parseAmount(String raw) {
  final s = raw.replaceAll(RegExp(r'[\s ₸]'), '').replaceAll(',', '.');
  if (s.isEmpty) return null;
  final v = double.tryParse(s);
  if (v == null || !v.isFinite || v < 0 || v > 1e11) return null;
  return double.parse(v.toStringAsFixed(2));
}

String shortDate(DateTime d) => DateFormat('dd.MM.yyyy').format(d);
String shortDateTime(DateTime d) => DateFormat('dd.MM HH:mm').format(d);

/// Айдың атауы: «Қараша 2026».
String monthTitle(DateTime m) {
  const ru = [
    'Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь', //
    'Июль', 'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь',
  ];
  const kk = [
    'Қаңтар', 'Ақпан', 'Наурыз', 'Сәуір', 'Мамыр', 'Маусым', //
    'Шілде', 'Тамыз', 'Қыркүйек', 'Қазан', 'Қараша', 'Желтоқсан',
  ];
  return '${tr(ru[m.month - 1], kk[m.month - 1])} ${m.year}';
}

class AmountEntry {
  final double amount;
  final String note;
  final DateTime date;
  final String category;
  final bool fromCash;
  const AmountEntry({
    required this.amount,
    required this.note,
    required this.date,
    this.category = '',
    this.fromCash = false,
  });
}

/// Сома енгізу парағы. [categories] берілсе — шығын категориясын таңдау;
/// [askCash] — «кассадан төленді» қосқышы; [allowZero] — 0-ге рұқсат
/// (ауысым ашқандағы касса бос болуы мүмкін).
Future<AmountEntry?> askAmount(
  BuildContext context, {
  required String title,
  String? subtitle,
  String? amountLabel,
  String? noteHint,
  String? confirmLabel,
  List<String>? categories,
  bool askCash = false,
  bool cashDefault = false,
  bool showDate = true,
  bool showNote = true,
  bool allowZero = false,
}) =>
    showModalBottomSheet<AmountEntry>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cSurface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => _AmountSheet(
        title: title,
        subtitle: subtitle,
        amountLabel: amountLabel,
        noteHint: noteHint,
        confirmLabel: confirmLabel,
        categories: categories,
        askCash: askCash,
        cashDefault: cashDefault,
        showDate: showDate,
        showNote: showNote,
        allowZero: allowZero,
      ),
    );

class _AmountSheet extends StatefulWidget {
  final String title;
  final String? subtitle;
  final String? amountLabel;
  final String? noteHint;
  final String? confirmLabel;
  final List<String>? categories;
  final bool askCash;
  final bool cashDefault;
  final bool showDate;
  final bool showNote;
  final bool allowZero;

  const _AmountSheet({
    required this.title,
    this.subtitle,
    this.amountLabel,
    this.noteHint,
    this.confirmLabel,
    this.categories,
    required this.askCash,
    required this.cashDefault,
    required this.showDate,
    required this.showNote,
    required this.allowZero,
  });

  @override
  State<_AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends State<_AmountSheet> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  DateTime _date = DateTime.now();
  late String _category = widget.categories?.first ?? '';
  late bool _fromCash = widget.cashDefault;
  bool _invalid = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final amount = parseAmount(_amountCtrl.text);
    if (amount == null || (amount == 0 && !widget.allowZero)) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.pop(
        context,
        AmountEntry(
          amount: amount,
          note: _noteCtrl.text.trim(),
          date: _date,
          category: _category,
          fromCash: _fromCash,
        ));
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year - 3),
      lastDate: now,
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  @override
  Widget build(BuildContext context) {
    final cats = widget.categories;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            18, 14, 18, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                          color: cLine,
                          borderRadius: BorderRadius.circular(2))),
                ),
                const SizedBox(height: 14),
                Text(widget.title,
                    style: manrope(16, FontWeight.w800, color: cInk)),
                if (widget.subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(widget.subtitle!,
                      style: manrope(12, FontWeight.w500,
                          color: cInk3, height: 1.4)),
                ],
                const SizedBox(height: 14),
                if (cats != null && cats.length > 1) ...[
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final c in cats)
                      ChoiceChip(
                        label: Text(expenseCategoryLabel(c)),
                        selected: _category == c,
                        selectedColor: cGreenTint,
                        labelStyle: manrope(12.5, FontWeight.w700,
                            color: _category == c ? cGreen : cInk2),
                        onSelected: (_) => setState(() => _category = c),
                      ),
                  ]),
                  const SizedBox(height: 14),
                ],
                TextField(
                  controller: _amountCtrl,
                  autofocus: true,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9 .,]')),
                    LengthLimitingTextInputFormatter(15),
                  ],
                  style: manrope(20, FontWeight.w800, color: cInk),
                  onChanged: (_) {
                    if (_invalid) setState(() => _invalid = false);
                  },
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: widget.amountLabel ?? tr('Сумма, ₸', 'Сома, ₸'),
                    errorText: _invalid
                        ? tr('Введите сумму', 'Соманы енгізіңіз')
                        : null,
                  ),
                ),
                if (widget.showNote) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: _noteCtrl,
                    maxLength: 300,
                    style: manrope(14, FontWeight.w600, color: cInk),
                    decoration: InputDecoration(
                      labelText: widget.noteHint ??
                          tr('Комментарий (необязательно)',
                              'Түсініктеме (міндетті емес)'),
                      counterText: '',
                    ),
                  ),
                ],
                if (widget.showDate) ...[
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: _pickDate,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(children: [
                        Icon(Icons.calendar_today_outlined,
                            size: 16, color: cGreen),
                        const SizedBox(width: 8),
                        Text(shortDate(_date),
                            style: manrope(13.5, FontWeight.w700, color: cInk)),
                      ]),
                    ),
                  ),
                ],
                if (widget.askCash)
                  Row(children: [
                    Expanded(
                      child: Text(
                          tr('Оплачено наличными из кассы',
                              'Кассадан қолма-қол төленді'),
                          style: manrope(13.5, FontWeight.w600, color: cInk)),
                    ),
                    Switch.adaptive(
                      value: _fromCash,
                      activeTrackColor: cGreen,
                      onChanged: (v) => setState(() => _fromCash = v),
                    ),
                  ]),
                const SizedBox(height: 14),
                QPrimaryButton(
                  label: widget.confirmLabel ?? tr('Сохранить', 'Сақтау'),
                  onPressed: _submit,
                ),
              ]),
        ),
      ),
    );
  }
}

/// ‹ Қараша 2026 › — ай ауыстырғыш (болашақ айға өтпейді).
class MonthSwitcher extends StatelessWidget {
  final DateTime month;
  final ValueChanged<DateTime> onChanged;
  const MonthSwitcher({super.key, required this.month, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isCurrent = month.year == now.year && month.month == now.month;
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      IconButton(
        tooltip: tr('Предыдущий месяц', 'Алдыңғы ай'),
        icon: Icon(Icons.chevron_left_rounded, color: cInk2),
        onPressed: () => onChanged(DateTime(month.year, month.month - 1)),
      ),
      SizedBox(
        width: 150,
        child: Text(monthTitle(month),
            textAlign: TextAlign.center,
            style: manrope(15, FontWeight.w800, color: cInk)),
      ),
      IconButton(
        tooltip: tr('Следующий месяц', 'Келесі ай'),
        icon: Icon(Icons.chevron_right_rounded,
            color: isCurrent ? cLine : cInk2),
        onPressed: isCurrent
            ? null
            : () => onChanged(DateTime(month.year, month.month + 1)),
      ),
    ]);
  }
}

/// «Атауы ........ 25 000 ₸» жолы.
class AccRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  final bool bold;
  const AccRow(this.label, this.value, {super.key, this.color, this.bold = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(
            child: Text(label,
                style: manrope(bold ? 14 : 13,
                    bold ? FontWeight.w800 : FontWeight.w500,
                    color: bold ? cInk : cInk2)),
          ),
          Text(value,
              style: manrope(bold ? 15 : 13.5, FontWeight.w800,
                  color: color ?? cInk)),
        ]),
      );
}

/// Жүктеу / қате / бос күйлерінің ортақ көрінісі.
class AccStateView extends StatelessWidget {
  final bool loading;
  final Object? error;
  final VoidCallback onRetry;
  final Widget child;
  const AccStateView({
    super.key,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Center(child: CircularProgressIndicator(color: cGreen));
    }
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off_rounded, color: cInk3, size: 40),
            const SizedBox(height: 12),
            Text(accountingError(error!),
                textAlign: TextAlign.center,
                style:
                    manrope(13.5, FontWeight.w600, color: cInk2, height: 1.4)),
            const SizedBox(height: 16),
            QSoftButton(label: tr('Повторить', 'Қайталау'), onPressed: onRetry),
          ]),
        ),
      );
    }
    return child;
  }
}

void showAccSnack(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(text),
    backgroundColor: error ? cRed : cGreenFill,
    behavior: SnackBarBehavior.floating,
  ));
}

/// Өшіруді растау диалогы.
Future<bool> confirmDelete(BuildContext context, String text) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: cSurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      content: Text(text,
          style: manrope(14, FontWeight.w600, color: cInk, height: 1.4)),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Отмена', 'Болдырмау'),
                style: manrope(14, FontWeight.w700, color: cInk3))),
        TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Удалить', 'Өшіру'),
                style: manrope(14, FontWeight.w800, color: cRed))),
      ],
    ),
  );
  return ok == true;
}
