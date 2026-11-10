import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/lang.dart';
import '../../core/size_guide.dart';
import '../../theme/qoima_design.dart';

/// Тауар бетіндегі «Өлшем кестесі» жолы + «сізге 42 сәйкес келеді» ұсынысы.
///
/// Клиент дене өлшемін (см) бір рет енгізеді — ол құрылғыда сақталып, осы
/// түрдегі барлық тауарда өлшемі автоматты ұсынылады. Серверге ештеңе
/// жіберілмейді.
class SizeGuideHint extends StatefulWidget {
  final String categoryKey;

  /// Тауардың өлшемдері: өлшем → қолжетімді саны.
  final Map<String, int> sizes;

  /// Ұсынылған өлшемді басқанда (қолжетімді болса ғана шақырылады).
  final ValueChanged<String> onPick;

  const SizeGuideHint({
    super.key,
    required this.categoryKey,
    required this.sizes,
    required this.onPick,
  });

  @override
  State<SizeGuideHint> createState() => _SizeGuideHintState();
}

class _SizeGuideHintState extends State<SizeGuideHint> {
  double? _myCm;

  SizeGuide? get _guide {
    final g = sizeGuideFor(widget.categoryKey);
    return g != null && sizeGuideApplies(g, widget.sizes.keys) ? g : null;
  }

  @override
  void initState() {
    super.initState();
    _loadMine();
  }

  @override
  void didUpdateWidget(SizeGuideHint old) {
    super.didUpdateWidget(old);
    if (old.categoryKey != widget.categoryKey) _loadMine();
  }

  Future<void> _loadMine() async {
    final g = sizeGuideFor(widget.categoryKey);
    if (g == null) return;
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getDouble(sizeGuidePrefKey(g.kind));
    if (mounted) setState(() => _myCm = v);
  }

  Future<void> _open(SizeGuide guide) async {
    final saved = await showModalBottomSheet<double>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cSurface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => _SizeGuideSheet(guide: guide, initialCm: _myCm),
    );
    if (saved == null || !mounted) return;
    setState(() => _myCm = saved);
    final rec = guide.recommend(saved);
    if (rec != null && (widget.sizes[rec] ?? 0) > 0) widget.onPick(rec);
  }

  @override
  Widget build(BuildContext context) {
    final guide = _guide;
    if (guide == null) return const SizedBox.shrink();
    final rec = _myCm == null ? null : guide.recommend(_myCm!);
    final inProduct = rec != null && widget.sizes.containsKey(rec);
    final available = inProduct && (widget.sizes[rec] ?? 0) > 0;

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(children: [
        InkWell(
          onTap: () => _open(guide),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.straighten_rounded, size: 16, color: cGreen),
              const SizedBox(width: 6),
              Text(
                  rec == null
                      ? tr('Подобрать размер', 'Өлшемді таңдап беру')
                      : tr('Таблица размеров', 'Өлшем кестесі'),
                  style: manrope(13, FontWeight.w700, color: cGreen)),
            ]),
          ),
        ),
        if (rec != null) ...[
          const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
              onTap: available ? () => widget.onPick(rec) : null,
              child: Text(
                  !inProduct
                      ? tr('Ваш размер $rec — такого нет',
                          'Сіздің өлшеміңіз $rec — мұнда жоқ')
                      : available
                          ? tr('Вам подойдёт $rec', 'Сізге $rec сәйкес келеді')
                          : tr('Ваш размер $rec закончился',
                              'Сіздің $rec өлшеміңіз бітіп қалған'),
                  textAlign: TextAlign.end,
                  style: manrope(12.5, FontWeight.w700,
                      color: available ? cInk : cInk3)),
            ),
          ),
        ],
      ]),
    );
  }
}

class _SizeGuideSheet extends StatefulWidget {
  final SizeGuide guide;
  final double? initialCm;
  const _SizeGuideSheet({required this.guide, this.initialCm});

  @override
  State<_SizeGuideSheet> createState() => _SizeGuideSheetState();
}

class _SizeGuideSheetState extends State<_SizeGuideSheet> {
  late final _ctrl = TextEditingController(
      text: widget.initialCm == null ? '' : _fmt(widget.initialCm!));
  double? _cm;

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  @override
  void initState() {
    super.initState();
    _cm = widget.initialCm;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String raw) {
    final v = double.tryParse(raw.trim().replaceAll(',', '.'));
    final (min, max) = widget.guide.inputRange;
    setState(() => _cm = (v != null && v >= min && v <= max) ? v : null);
  }

  Future<void> _save() async {
    final cm = _cm;
    if (cm == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(sizeGuidePrefKey(widget.guide.kind), cm);
    HapticFeedback.selectionClick();
    if (mounted) Navigator.pop(context, cm);
  }

  @override
  Widget build(BuildContext context) {
    final guide = widget.guide;
    final rec = _cm == null ? null : guide.recommend(_cm!);
    final hasAlt = guide.altLabel.isNotEmpty;

    Widget cell(String text, {bool head = false, bool hit = false}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Text(text,
                textAlign: TextAlign.center,
                style: manrope(head ? 11.5 : 13.5,
                    head || hit ? FontWeight.w800 : FontWeight.w600,
                    color: head
                        ? cInk3
                        : hit
                            ? cGreen
                            : cInk)),
          ),
        );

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
                Text(tr('Таблица размеров', 'Өлшем кестесі'),
                    style: manrope(16, FontWeight.w800, color: cInk)),
                const SizedBox(height: 6),
                Text(guide.howTo,
                    style: manrope(12.5, FontWeight.w500,
                        color: cInk2, height: 1.45)),
                const SizedBox(height: 12),
                TextField(
                  controller: _ctrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    LengthLimitingTextInputFormatter(5),
                  ],
                  style: manrope(18, FontWeight.w800, color: cInk),
                  onChanged: _onChanged,
                  decoration: InputDecoration(
                    labelText: '${guide.measureLabel}, ${tr('см', 'см')}',
                    helperText: _ctrl.text.trim().isEmpty
                        ? null
                        : _cm == null
                            ? tr('Проверьте значение', 'Мәнді тексеріңіз')
                            : rec == null
                                ? tr('Такого размера нет в таблице',
                                    'Кестеде мұндай өлшем жоқ')
                                : tr('Ваш размер: $rec', 'Сіздің өлшеміңіз: $rec'),
                    helperStyle: manrope(12.5, FontWeight.w700,
                        color: rec != null ? cGreen : cAmberInk),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: cBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: cLine),
                  ),
                  child: Column(children: [
                    Row(children: [
                      cell(tr('Размер', 'Өлшем'), head: true),
                      if (hasAlt) cell(guide.altLabel, head: true),
                      cell('${guide.measureLabel}, ${tr('см', 'см')}',
                          head: true),
                    ]),
                    for (final r in guide.rows) ...[
                      Divider(color: cLine, height: 1),
                      Container(
                        color: r.size == rec ? cGreenTint : null,
                        child: Row(children: [
                          cell(r.size, hit: r.size == rec),
                          if (hasAlt) cell(r.alt, hit: r.size == rec),
                          cell(r.rangeLabel, hit: r.size == rec),
                        ]),
                      ),
                    ],
                  ]),
                ),
                const SizedBox(height: 10),
                Text(
                    tr('Значения средние: у отдельных брендов модель может маломерить или большемерить. Если сомневаетесь — спросите продавца в вопросах к товару.',
                        'Мәндер орташа: кейбір брендте модель кіші не үлкен келуі мүмкін. Күмәндансаңыз — тауарға сұрақ бөлімінде сатушыдан сұраңыз.'),
                    style: manrope(11.5, FontWeight.w500,
                        color: cInk3, height: 1.4)),
                const SizedBox(height: 14),
                QPrimaryButton(
                  label: tr('Запомнить мой размер', 'Өлшемімді есте сақтау'),
                  onPressed: rec == null ? null : _save,
                ),
              ]),
        ),
      ),
    );
  }
}
