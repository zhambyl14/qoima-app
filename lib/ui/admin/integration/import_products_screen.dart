import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/error_text.dart';
import '../../../core/lang.dart';
import '../../../core/warehouse_context.dart';
import '../../../data/models/category_data.dart';
import '../../../data/services/import_parser.dart';
import '../../../data/services/integration_service.dart';
import '../../../theme/qoima_design.dart';
import 'import_labels.dart';
import 'intg_widgets.dart';

/// Тауарларды Excel/CSV файлынан импорттау (1С, МойСклад, кез келген кесте).
///
/// Ағым: файл таңдау → бағандарды сәйкестендіру (автоматты, түзетуге болады)
/// → режим мен қойма → серверге бөліктеп жіберу → нәтиже.
/// Қойма жазуы толығымен серверде (`integration_apply_items`, 0091).
class ImportProductsScreen extends StatefulWidget {
  const ImportProductsScreen({super.key});

  @override
  State<ImportProductsScreen> createState() => _ImportProductsScreenState();
}

class _ImportProductsScreenState extends State<ImportProductsScreen> {
  final _service = IntegrationService();

  String _fileName = '';
  ImportTable? _table;
  Map<ImportField, int> _mapping = {};
  ImportBuildResult? _built;

  String _warehouseId = '';
  String _categoryKey = kDefaultCategoryKey;
  String _target = '';
  String _stockMode = 'set';
  bool _updatePrice = true;
  bool _createMissing = true;
  bool _showOnStorefront = false;

  bool _picking = false;
  bool _running = false;
  int _done = 0;
  ImportOutcome? _outcome;

  @override
  void initState() {
    super.initState();
    final wCtx = context.read<WarehouseContext>();
    _warehouseId = wCtx.current?.id ??
        (wCtx.all.isNotEmpty ? wCtx.all.first.id : '');
  }

  void _snack(String text, {bool error = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? cRed : cGreenFill,
      behavior: SnackBarBehavior.floating,
    ));
  }

  Future<void> _pickFile() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'csv', 'txt'],
        withData: true,
      );
      final file = (res != null && res.files.isNotEmpty) ? res.files.first : null;
      if (file == null || file.bytes == null) return;
      final table = parseImportFile(file.bytes!);
      final mapping = guessMapping(table.headers);
      if (!mounted) return;
      setState(() {
        _fileName = file.name;
        _table = table;
        _mapping = mapping;
        _outcome = null;
        _rebuild();
      });
    } on ImportFormatException catch (e) {
      _snack(importFormatError(e.code));
    } catch (e) {
      _snack(friendlyError(e));
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _rebuild() {
    final t = _table;
    _built = (t == null || !_mapping.containsKey(ImportField.name))
        ? null
        : buildImportItems(t, _mapping);
  }

  void _setColumn(ImportField field, int? column) {
    setState(() {
      // Бір баған — бір мағына: бұрынғы иесінен аламыз.
      if (column != null) {
        _mapping.removeWhere((_, c) => c == column);
      }
      if (column == null) {
        _mapping.remove(field);
      } else {
        _mapping[field] = column;
      }
      _rebuild();
    });
  }

  bool get _hasQuantity => _mapping.containsKey(ImportField.quantity);

  Future<void> _run() async {
    final built = _built;
    if (built == null || built.items.isEmpty || _running) return;
    if (_hasQuantity && _warehouseId.isEmpty) {
      _snack(tr('Выберите склад', 'Қойманы таңдаңыз'));
      return;
    }
    final ok = await _confirm(built);
    if (ok != true || !mounted) return;

    setState(() {
      _running = true;
      _done = 0;
    });
    try {
      final names = {
        for (final c in kCategories)
          c.key: [c.nameRu, c.nameKk, c.shortRu, c.shortKk],
      };
      final outcome = await _service.importItems(
        importItemsToJson(built.items, names),
        options: ImportOptions(
          stockMode: _stockMode,
          createMissing: _createMissing,
          updatePrice: _updatePrice,
          updateStock: _hasQuantity,
          showOnStorefront: _showOnStorefront,
          warehouseId: _warehouseId,
          categoryKey: _categoryKey,
          category: categoryByKey(_categoryKey).hasAudience ? _target : '',
        ),
        onProgress: (done, _) {
          if (mounted) setState(() => _done = done);
        },
      );
      if (!mounted) return;
      setState(() => _outcome = outcome);
      // Қоймалардың жиынтық саны өзгерді — контексті жаңартамыз.
      context.read<WarehouseContext>().reload();
    } catch (e) {
      _snack(friendlyError(e));
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<bool?> _confirm(ImportBuildResult built) => showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: cSurface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(tr('Импортировать?', 'Импорттау керек пе?'),
              style: manrope(17, FontWeight.w800, color: cInk)),
          content: Text(
              _hasQuantity && _stockMode == 'set'
                  ? tr(
                      '${built.items.length} товаров. Остаток на складе станет таким, как в файле — для товаров из файла он будет ПЕРЕЗАПИСАН.',
                      '${built.items.length} тауар. Қоймадағы қалдық файлдағыдай болады — файлдағы тауарлар үшін ол ҚАЙТА ЖАЗЫЛАДЫ.')
                  : _hasQuantity
                      ? tr(
                          '${built.items.length} товаров, ${built.totalQuantity} шт. будут ДОБАВЛЕНЫ к остатку как новый приход.',
                          '${built.items.length} тауар, ${built.totalQuantity} дана қалдыққа жаңа кіріс ретінде ҚОСЫЛАДЫ.')
                      : tr(
                          '${built.items.length} товаров. Остатки не меняются — в файле нет колонки количества.',
                          '${built.items.length} тауар. Қалдық өзгермейді — файлда саны бағаны жоқ.'),
              style: manrope(13.5, FontWeight.w500, color: cInk2, height: 1.45)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(tr('Отмена', 'Болдырмау'),
                    style: manrope(14, FontWeight.w700, color: cInk3))),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(tr('Импортировать', 'Импорттау'),
                    style: manrope(14, FontWeight.w800, color: cGreen))),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final built = _built;
    return Scaffold(
      backgroundColor: cBg,
      body: Column(children: [
        QGradientHeader(
          title: tr('Импорт товаров', 'Тауар импорты'),
          subtitle: _fileName.isEmpty
              ? tr('Excel или CSV', 'Excel не CSV')
              : _fileName,
          showBack: true,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              if (_outcome != null)
                _ResultCard(outcome: _outcome!, onAgain: _pickFile)
              else if (_table == null)
                _IntroCard(picking: _picking, onPick: _pickFile)
              else ...[
                _mappingCard(_table!),
                const SizedBox(height: 16),
                _previewCard(built),
                const SizedBox(height: 16),
                _optionsCard(),
                const SizedBox(height: 20),
                if (_running) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: built == null || built.items.isEmpty
                          ? null
                          : _done / built.items.length,
                      minHeight: 8,
                      color: cGreen,
                      backgroundColor: cLine2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                      tr('Отправлено $_done из ${built?.items.length ?? 0}…',
                          '${built?.items.length ?? 0} ішінен $_done жіберілді…'),
                      textAlign: TextAlign.center,
                      style: manrope(12.5, FontWeight.w600, color: cInk3)),
                  const SizedBox(height: 12),
                ],
                QPrimaryButton(
                  label: built == null
                      ? tr('Укажите колонку с названием',
                          'Атауы бар бағанды көрсетіңіз')
                      : tr('Импортировать · ${built.items.length}',
                          'Импорттау · ${built.items.length}'),
                  isLoading: _running,
                  onPressed: built == null || built.items.isEmpty || _running
                      ? null
                      : _run,
                ),
                const SizedBox(height: 10),
                QSoftButton(
                  label: tr('Выбрать другой файл', 'Басқа файл таңдау'),
                  tone: 'gray',
                  onPressed: _running ? null : _pickFile,
                ),
              ],
            ],
          ),
        ),
      ]),
    );
  }

  // ── Бағандар ───────────────────────────────────────────────────────────────

  Widget _mappingCard(ImportTable table) {
    return QCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        QSecLabel(tr('Колонки файла', 'Файл бағандары')),
        Text(
            tr('Мы определили колонки автоматически. Проверьте и поправьте, если нужно.',
                'Бағандарды автоматты анықтадық. Тексеріп, керек болса түзетіңіз.'),
            style: manrope(12, FontWeight.w500, color: cInk3, height: 1.4)),
        const SizedBox(height: 8),
        for (final f in ImportField.values)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              SizedBox(
                width: 118,
                child: Text(
                    importFieldLabel(f) +
                        (f == ImportField.name ? ' *' : ''),
                    style: manrope(13, FontWeight.w700, color: cInk)),
              ),
              Expanded(
                child: _ColumnDropdown(
                  headers: table.headers,
                  value: _mapping[f],
                  onChanged: _running ? null : (c) => _setColumn(f, c),
                ),
              ),
            ]),
          ),
      ]),
    );
  }

  // ── Алдын ала қарау ────────────────────────────────────────────────────────

  Widget _previewCard(ImportBuildResult? built) {
    if (built == null) {
      return IntgNotice(
        tone: 'amber',
        text: tr('Выберите колонку «Название» — без неё импорт невозможен.',
            '«Атауы» бағанын таңдаңыз — онсыз импорт мүмкін емес.'),
      );
    }
    final sample = built.items.take(4).toList();
    return QCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        QSecLabel(tr('Что будет загружено', 'Не жүктеледі')),
        Wrap(spacing: 8, runSpacing: 8, children: [
          QPill(tr('${built.items.length} товаров', '${built.items.length} тауар')),
          if (_hasQuantity)
            QPill(tr('${built.totalQuantity} шт.', '${built.totalQuantity} дана'),
                tone: 'blue'),
          if (built.skippedRows > 0)
            QPill(
                tr('пропущено строк: ${built.skippedRows}',
                    'өткізілген жол: ${built.skippedRows}'),
                tone: 'gray'),
        ]),
        const SizedBox(height: 10),
        for (final item in sample)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: manrope(13.5, FontWeight.w700, color: cInk)),
                  Text(importItemSummary(item),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: manrope(12, FontWeight.w500, color: cInk3)),
                ]),
          ),
        if (built.items.length > sample.length)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
                tr('…и ещё ${built.items.length - sample.length}',
                    '…және тағы ${built.items.length - sample.length}'),
                style: manrope(12, FontWeight.w600, color: cInk3)),
          ),
      ]),
    );
  }

  // ── Баптаулар ──────────────────────────────────────────────────────────────

  Widget _optionsCard() {
    final warehouses = context.watch<WarehouseContext>().all;
    final category = categoryByKey(_categoryKey);
    return QCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        QSecLabel(tr('Настройки', 'Баптаулар')),
        if (_hasQuantity) ...[
          _label(tr('Склад', 'Қойма')),
          IntgDropdown<String>(
            value: warehouses.any((w) => w.id == _warehouseId)
                ? _warehouseId
                : null,
            items: {for (final w in warehouses) w.id: w.name},
            onChanged: _running
                ? null
                : (v) => setState(() => _warehouseId = v ?? ''),
          ),
          const SizedBox(height: 12),
          _label(tr('Количество из файла — это', 'Файлдағы сан — бұл')),
          _ModeChoice(
            selected: _stockMode == 'set',
            title: tr('Текущий остаток', 'Қазіргі қалдық'),
            subtitle: tr(
                'Остаток станет ровно таким. Повторный импорт безопасен.',
                'Қалдық дәл осындай болады. Қайта импорттау қауіпсіз.'),
            onTap: _running ? null : () => setState(() => _stockMode = 'set'),
          ),
          const SizedBox(height: 8),
          _ModeChoice(
            selected: _stockMode == 'add',
            title: tr('Новый приход', 'Жаңа кіріс'),
            subtitle: tr(
                'Количество прибавится к остатку отдельной партией.',
                'Сан қалдыққа бөлек партия болып қосылады.'),
            onTap: _running ? null : () => setState(() => _stockMode = 'add'),
          ),
          const SizedBox(height: 12),
        ],
        _label(tr('Категория для новых товаров',
            'Жаңа тауарлардың категориясы')),
        IntgDropdown<String>(
          value: _categoryKey,
          items: {for (final c in kCategories) c.key: c.name},
          onChanged: _running
              ? null
              : (v) => setState(() {
                    _categoryKey = v ?? kDefaultCategoryKey;
                    _target = '';
                  }),
        ),
        if (category.hasAudience) ...[
          const SizedBox(height: 12),
          _label(tr('Для кого', 'Кімге арналған')),
          IntgDropdown<String>(
            value: _target.isEmpty ? null : _target,
            hint: tr('Не указано', 'Көрсетілмеген'),
            items: {for (final g in kTargetGroups) g: trValue(g)},
            onChanged:
                _running ? null : (v) => setState(() => _target = v ?? ''),
          ),
        ],
        const SizedBox(height: 6),
        IntgToggle(
          value: _createMissing,
          title: tr('Создавать новые товары', 'Жаңа тауарларды ашу'),
          subtitle: tr('Если выключить — обновятся только существующие',
              'Өшірсеңіз — тек бар тауарлар жаңарады'),
          onChanged:
              _running ? null : (v) => setState(() => _createMissing = v),
        ),
        IntgToggle(
          value: _updatePrice,
          title: tr('Обновлять цены', 'Бағаларды жаңарту'),
          subtitle: tr('Цена и себестоимость из файла',
              'Файлдағы баға мен өзіндік құн'),
          onChanged: _running ? null : (v) => setState(() => _updatePrice = v),
        ),
        IntgToggle(
          value: _showOnStorefront,
          title: tr('Сразу показывать на витрине',
              'Бірден витринада көрсету'),
          subtitle: tr(
              'Новые товары без фото лучше сначала скрыть и добавить фото',
              'Фотосыз жаңа тауарды алдымен жасырып, фото қосқан дұрыс'),
          onChanged:
              _running ? null : (v) => setState(() => _showOnStorefront = v),
        ),
      ]),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: manrope(12.5, FontWeight.w700, color: cInk2)),
      );
}

// ── Бөлшектер ────────────────────────────────────────────────────────────────

class _IntroCard extends StatelessWidget {
  final bool picking;
  final VoidCallback onPick;
  const _IntroCard({required this.picking, required this.onPick});

  @override
  Widget build(BuildContext context) {
    Widget step(String n, String text) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration:
                  BoxDecoration(color: cGreenTint, shape: BoxShape.circle),
              child: Text(n, style: manrope(11.5, FontWeight.w800, color: cGreen)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text,
                  style: manrope(13, FontWeight.w500, color: cInk2, height: 1.4)),
            ),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      QCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.table_view_rounded, color: cGreen, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                  tr('Перенесите товары из 1С или Excel',
                      'Тауарларды 1С не Excel-ден көшіріңіз'),
                  style: manrope(15, FontWeight.w800, color: cInk)),
            ),
          ]),
          step(
              '1',
              tr('В 1С откройте отчёт остатков или прайс → «Сохранить как» → Excel (.xlsx).',
                  '1С-те қалдық есебін не прайсты ашыңыз → «Сохранить как» → Excel (.xlsx).')),
          step(
              '2',
              tr('Нужны колонки: название, количество, цена. Код, штрихкод и размер — по желанию.',
                  'Керек бағандар: атауы, саны, бағасы. Код, штрих-код және өлшем — қалауыңызша.')),
          step(
              '3',
              tr('Каждый размер — отдельной строкой: мы сами соберём их в один товар.',
                  'Әр өлшем — бөлек жолда: оларды бір тауарға өзіміз жинаймыз.')),
        ]),
      ),
      const SizedBox(height: 12),
      IntgNotice(
        tone: 'blue',
        text: tr(
            'Старый формат .xls не читается — сохраните файл как .xlsx или .csv.',
            'Ескі .xls пішімі оқылмайды — файлды .xlsx не .csv етіп сақтаңыз.'),
      ),
      const SizedBox(height: 18),
      QPrimaryButton(
        label: tr('Выбрать файл', 'Файл таңдау'),
        isLoading: picking,
        icon: const Icon(Icons.upload_file_rounded, color: Colors.white, size: 20),
        onPressed: picking ? null : onPick,
      ),
    ]);
  }
}

class _ResultCard extends StatelessWidget {
  final ImportOutcome outcome;
  final VoidCallback onAgain;
  const _ResultCard({required this.outcome, required this.onAgain});

  @override
  Widget build(BuildContext context) {
    final clean = outcome.failed == 0;
    Widget stat(String label, int value, Color color) => Expanded(
          child: Column(children: [
            Text('$value', style: manrope(22, FontWeight.w800, color: color)),
            Text(label,
                textAlign: TextAlign.center,
                style: manrope(11.5, FontWeight.w600, color: cInk3)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      QCard(
        child: Column(children: [
          Icon(clean ? Icons.check_circle_rounded : Icons.error_outline_rounded,
              color: clean ? cGreen : cAmber, size: 40),
          const SizedBox(height: 8),
          Text(
              clean
                  ? tr('Импорт завершён', 'Импорт аяқталды')
                  : tr('Импорт завершён с ошибками',
                      'Импорт қателермен аяқталды'),
              style: manrope(16, FontWeight.w800, color: cInk)),
          const SizedBox(height: 14),
          Row(children: [
            stat(tr('создано', 'ашылды'), outcome.created, cGreen),
            stat(tr('обновлено', 'жаңарды'), outcome.updated, cBlue),
            stat(tr('не найдено', 'табылмады'), outcome.skipped, cInk3),
            stat(tr('ошибок', 'қате'), outcome.failed,
                outcome.failed > 0 ? cRed : cInk3),
          ]),
        ]),
      ),
      if (outcome.created > 0) ...[
        const SizedBox(height: 12),
        IntgNotice(
          tone: 'blue',
          text: tr(
              'Новые товары без фото скрыты с витрины. Добавьте фото и включите показ в карточке товара.',
              'Фотосыз жаңа тауарлар витринадан жасырылған. Фото қосып, тауар карточкасында көрсетуді қосыңыз.'),
        ),
      ],
      if (outcome.reservedWarnings > 0) ...[
        const SizedBox(height: 12),
        IntgNotice(
          tone: 'amber',
          text: tr(
              'У ${outcome.reservedWarnings} позиций остаток не уменьшен до конца: товар забронирован в онлайн-заказах.',
              '${outcome.reservedWarnings} позицияда қалдық соңына дейін азайтылмады: тауар онлайн тапсырыста брондалған.'),
        ),
      ],
      if (outcome.errors.isNotEmpty) ...[
        const SizedBox(height: 12),
        QCard(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                QSecLabel(tr('Строки с ошибками', 'Қатесі бар жолдар')),
                for (final e in outcome.errors.take(20))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                        '${e.name.isNotEmpty ? e.name : e.externalId} — ${importRowError(e.error)}',
                        style: manrope(12.5, FontWeight.w500,
                            color: cInk2, height: 1.35)),
                  ),
                if (outcome.errors.length > 20)
                  Text(
                      tr('…и ещё ${outcome.errors.length - 20}',
                          '…және тағы ${outcome.errors.length - 20}'),
                      style: manrope(12, FontWeight.w600, color: cInk3)),
              ]),
        ),
      ],
      const SizedBox(height: 18),
      QPrimaryButton(
        label: tr('Готово', 'Дайын'),
        onPressed: () => Navigator.pop(context),
      ),
      const SizedBox(height: 10),
      QSoftButton(
        label: tr('Импортировать ещё файл', 'Тағы файл импорттау'),
        tone: 'gray',
        onPressed: onAgain,
      ),
    ]);
  }
}

class _ColumnDropdown extends StatelessWidget {
  final List<String> headers;
  final int? value;
  final ValueChanged<int?>? onChanged;
  const _ColumnDropdown(
      {required this.headers, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => IntgDropdown<int>(
        value: value,
        hint: tr('— нет —', '— жоқ —'),
        clearable: true,
        items: {
          for (var i = 0; i < headers.length; i++)
            i: headers[i].isEmpty
                ? tr('Колонка ${i + 1}', '${i + 1}-баған')
                : headers[i],
        },
        onChanged: onChanged,
      );
}

class _ModeChoice extends StatelessWidget {
  final bool selected;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  const _ModeChoice({
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? cGreenTint : cSurface,
            borderRadius: BorderRadius.circular(12),
            border:
                Border.all(color: selected ? cGreen : cLine, width: 1.4),
          ),
          child: Row(children: [
            Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: selected ? cGreen : cInk3,
                size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: manrope(13.5, FontWeight.w700, color: cInk)),
                    Text(subtitle,
                        style: manrope(11.5, FontWeight.w500,
                            color: cInk3, height: 1.35)),
                  ]),
            ),
          ]),
        ),
      );
}
