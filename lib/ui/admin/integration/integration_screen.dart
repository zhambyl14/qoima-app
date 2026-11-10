import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/error_text.dart';
import '../../../core/lang.dart';
import '../../../core/warehouse_context.dart';
import '../../../data/models/category_data.dart';
import '../../../data/services/integration_service.dart';
import '../../../theme/qoima_design.dart';
import 'import_labels.dart';
import 'intg_widgets.dart';

/// «1С-пен байланыс» — сыртқы есеп жүйесін Qoima қоймасымен жалғау (0091).
///
/// Иесі мұнда: API кілтін жасайды (1С бағдарламашысына береді), қоймалардың
/// 1С-тегі кодтарын көрсетеді, жаңа тауарлардың әдепкі категориясын таңдайды
/// және синхрондау журналын көреді. Алмасудың өзі `integration-api` edge
/// функциясы арқылы жүреді.
class IntegrationScreen extends StatefulWidget {
  const IntegrationScreen({super.key});

  @override
  State<IntegrationScreen> createState() => _IntegrationScreenState();
}

class _IntegrationScreenState extends State<IntegrationScreen> {
  final _service = IntegrationService();

  bool _loading = true;
  Object? _error;
  IntegrationStatus _status = const IntegrationStatus();
  List<IntegrationKey> _keys = const [];
  IntegrationSettings _settings = const IntegrationSettings();
  Map<String, String> _whCodes = const {};
  List<IntegrationLogEntry> _log = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _service.status(),
        _service.listKeys(),
        _service.getSettings(),
        _service.warehouseExternalIds(),
        _service.recentLog(),
      ]);
      if (!mounted) return;
      setState(() {
        _status = results[0] as IntegrationStatus;
        _keys = results[1] as List<IntegrationKey>;
        _settings = results[2] as IntegrationSettings;
        _whCodes = results[3] as Map<String, String>;
        _log = results[4] as List<IntegrationLogEntry>;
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

  void _snack(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? cRed : cGreenFill,
      behavior: SnackBarBehavior.floating,
    ));
  }

  Future<void> _guard(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      _snack(integrationError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _copy(String text, String done) {
    Clipboard.setData(ClipboardData(text: text));
    HapticFeedback.selectionClick();
    _snack(done);
  }

  // ── Кілттер ────────────────────────────────────────────────────────────────

  Future<void> _createKey() async {
    final name = await _askText(
      title: tr('Новый ключ', 'Жаңа кілт'),
      hint: tr('Например: 1С Розница', 'Мысалы: 1С Розница'),
      initial: '1С',
    );
    if (name == null) return;
    await _guard(() async {
      final key = await _service.createKey(name);
      await _load();
      if (mounted) await _showNewKey(key);
    });
  }

  Future<void> _showNewKey(String key) => showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: cSurface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(tr('Ключ создан', 'Кілт жасалды'),
              style: manrope(17, FontWeight.w800, color: cInk)),
          content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    tr('Скопируйте ключ сейчас и передайте программисту 1С. Больше мы его не покажем — в базе хранится только отпечаток.',
                        'Кілтті қазір көшіріп, 1С бағдарламашысына беріңіз. Оны қайта көрсетпейміз — базада тек ізі сақталады.'),
                    style: manrope(13, FontWeight.w500,
                        color: cInk2, height: 1.45)),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: cLine),
                  ),
                  child: SelectableText(key,
                      style: const TextStyle(
                          fontFamily: 'monospace', fontSize: 12.5, height: 1.4)),
                ),
              ]),
          actions: [
            TextButton(
                onPressed: () => _copy(key, tr('Ключ скопирован', 'Кілт көшірілді')),
                child: Text(tr('Скопировать', 'Көшіру'),
                    style: manrope(14, FontWeight.w800, color: cGreen))),
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(tr('Я сохранил(а)', 'Сақтап алдым'),
                    style: manrope(14, FontWeight.w700, color: cInk2))),
          ],
        ),
      );

  Future<void> _revokeKey(IntegrationKey key) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(tr('Отключить ключ?', 'Кілтті өшіру керек пе?'),
            style: manrope(17, FontWeight.w800, color: cInk)),
        content: Text(
            tr('Обмен с системой, которая использует ключ «${key.name}», сразу остановится. Вернуть ключ нельзя — только создать новый.',
                '«${key.name}» кілтін қолданатын жүйемен алмасу бірден тоқтайды. Кілтті қайтару мүмкін емес — тек жаңасын жасауға болады.'),
            style: manrope(13.5, FontWeight.w500, color: cInk2, height: 1.45)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr('Отмена', 'Болдырмау'),
                  style: manrope(14, FontWeight.w700, color: cInk3))),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('Отключить', 'Өшіру'),
                  style: manrope(14, FontWeight.w800, color: cRed))),
        ],
      ),
    );
    if (ok != true) return;
    await _guard(() async {
      await _service.revokeKey(key.id);
      await _load();
    });
  }

  // ── Қойма кодтары мен әдепкілер ────────────────────────────────────────────

  Future<void> _editWarehouseCode(String warehouseId, String name) async {
    final code = await _askText(
      title: tr('Код склада в 1С', '1С-тегі қойма коды'),
      hint: tr('Например: 000000001', 'Мысалы: 000000001'),
      initial: _whCodes[warehouseId] ?? '',
      helper: tr('«$name». Оставьте пустым, чтобы отвязать.',
          '«$name». Ажырату үшін бос қалдырыңыз.'),
      allowEmpty: true,
    );
    if (code == null) return;
    await _guard(() async {
      await _service.setWarehouseExternalId(warehouseId, code);
      await _load();
    });
  }

  Future<void> _saveSettings(IntegrationSettings next) async {
    final prev = _settings;
    setState(() => _settings = next);
    try {
      await _service.saveSettings(next);
    } catch (e) {
      if (!mounted) return;
      setState(() => _settings = prev);
      _snack(integrationError(e), error: true);
    }
  }

  Future<String?> _askText({
    required String title,
    required String hint,
    String initial = '',
    String? helper,
    bool allowEmpty = false,
  }) {
    final ctrl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(title, style: manrope(17, FontWeight.w800, color: cInk)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 60,
          style: manrope(14.5, FontWeight.w600, color: cInk),
          decoration: InputDecoration(
            hintText: hint,
            helperText: helper,
            helperMaxLines: 3,
            counterText: '',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Отмена', 'Болдырмау'),
                  style: manrope(14, FontWeight.w700, color: cInk3))),
          TextButton(
              onPressed: () {
                final v = ctrl.text.trim();
                if (v.isEmpty && !allowEmpty) return;
                Navigator.pop(ctx, v);
              },
              child: Text(tr('Сохранить', 'Сақтау'),
                  style: manrope(14, FontWeight.w800, color: cGreen))),
        ],
      ),
    );
  }

  Future<void> _shareGuide(BuildContext ctx) async {
    final box = ctx.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    await Share.share(integrationGuideText(IntegrationService.apiBaseUrl),
        subject: 'Qoima API', sharePositionOrigin: origin);
  }

  // ── UI ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cBg,
      body: Column(children: [
        QGradientHeader(
          title: tr('Связь с 1С', '1С-пен байланыс'),
          subtitle: _status.activeKeys > 0
              ? tr('Подключено', 'Қосылған')
              : tr('Не подключено', 'Қосылмаған'),
          showBack: true,
        ),
        Expanded(
          child: _loading
              ? Center(child: CircularProgressIndicator(color: cGreen))
              : _error != null
                  ? _ErrorView(
                      text: integrationError(_error!),
                      onRetry: () {
                        setState(() => _loading = true);
                        _load();
                      })
                  : RefreshIndicator(
                      color: cGreen,
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                        children: [
                          _howItWorks(),
                          const SizedBox(height: 16),
                          _statusCard(),
                          const SizedBox(height: 20),
                          _keysSection(),
                          const SizedBox(height: 20),
                          _warehousesSection(),
                          const SizedBox(height: 20),
                          _defaultsSection(),
                          if (_log.isNotEmpty) ...[
                            const SizedBox(height: 20),
                            _logSection(),
                          ],
                        ],
                      ),
                    ),
        ),
      ]),
    );
  }

  Widget _howItWorks() => QCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.sync_alt_rounded, color: cGreen, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                  tr('Один склад — в двух программах',
                      'Бір қойма — екі бағдарламада'),
                  style: manrope(15, FontWeight.w800, color: cInk)),
            ),
          ]),
          const SizedBox(height: 8),
          Text(
              tr('1С передаёт сюда товары, цены и остатки. Продажи из 1С уменьшают остаток в Qoima, а продажи и онлайн-заказы Qoima уходят в 1С. Настройку на стороне 1С делает ваш программист — отправьте ему инструкцию и ключ.',
                  '1С мұнда тауар, баға және қалдықты жібереді. 1С-тегі сатылым Qoima қалдығын азайтады, ал Qoima-дағы сатылым мен онлайн тапсырыс 1С-ке кетеді. 1С жағындағы баптауды бағдарламашыңыз жасайды — оған нұсқаулық пен кілтті жіберіңіз.'),
              style: manrope(12.5, FontWeight.w500, color: cInk2, height: 1.45)),
          const SizedBox(height: 12),
          Builder(
            builder: (ctx) => QSoftButton(
              label: tr('Отправить инструкцию программисту',
                  'Бағдарламашыға нұсқаулық жіберу'),
              icon: Icon(Icons.ios_share_rounded, color: cGreen, size: 18),
              onPressed: () => _shareGuide(ctx),
            ),
          ),
        ]),
      );

  Widget _statusCard() {
    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            Expanded(
                child: Text(label,
                    style: manrope(13, FontWeight.w500, color: cInk2))),
            Text(value, style: manrope(13, FontWeight.w800, color: cInk)),
          ]),
        );
    return QCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        QSecLabel(tr('Состояние', 'Күйі')),
        row(tr('Связано товаров', 'Байланған тауар'),
            '${_status.linkedProducts} / ${_status.totalProducts}'),
        row(tr('Последний обмен', 'Соңғы алмасу'), _dateOrDash(_status.lastUsedAt)),
        row(tr('Продаж ждут отправки в 1С', '1С-ке жіберілуін күтетін сатылым'),
            '${_status.pendingEvents}'),
        if (_status.hiddenNoPhoto > 0) ...[
          const SizedBox(height: 10),
          IntgNotice(
            tone: 'blue',
            text: tr(
                '${_status.hiddenNoPhoto} товаров без фото скрыты с витрины. Добавьте фото, чтобы их увидели покупатели.',
                'Фотосыз ${_status.hiddenNoPhoto} тауар витринадан жасырылған. Сатып алушылар көруі үшін фото қосыңыз.'),
          ),
        ],
        if (_status.pendingEvents > 50) ...[
          const SizedBox(height: 10),
          IntgNotice(
            text: tr(
                '1С давно не забирала продажи. Проверьте, что обмен в 1С запущен.',
                '1С сатылымдарды көптен бері алмаған. 1С-те алмасу іске қосылғанын тексеріңіз.'),
          ),
        ],
      ]),
    );
  }

  Widget _keysSection() {
    final active = _keys.where((k) => k.active).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      QSecLabel(tr('Ключи доступа', 'Қолжетімділік кілттері')),
      QCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Адрес API', 'API мекенжайы'),
              style: manrope(12, FontWeight.w700, color: cInk3)),
          const SizedBox(height: 4),
          Row(children: [
            Expanded(
              child: Text(IntegrationService.apiBaseUrl,
                  style: manrope(12.5, FontWeight.w600, color: cInk)),
            ),
            IconButton(
              tooltip: tr('Скопировать адрес', 'Мекенжайды көшіру'),
              icon: Icon(Icons.copy_rounded, size: 18, color: cGreen),
              onPressed: () => _copy(IntegrationService.apiBaseUrl,
                  tr('Адрес скопирован', 'Мекенжай көшірілді')),
            ),
          ]),
          if (active.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                  tr('Ключей пока нет. Создайте ключ, чтобы подключить 1С.',
                      'Әзірге кілт жоқ. 1С-ті қосу үшін кілт жасаңыз.'),
                  style: manrope(12.5, FontWeight.w500, color: cInk3)),
            ),
          for (final k in active) ...[
            Divider(color: cLine, height: 20),
            Row(children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(k.name.isEmpty ? tr('Без названия', 'Атаусыз') : k.name,
                          style: manrope(13.5, FontWeight.w700, color: cInk)),
                      Text(
                          '${k.prefix}… · ${k.lastUsedAt == null ? tr('ещё не использовался', 'әлі қолданылмаған') : tr('обмен ${_dateOrDash(k.lastUsedAt)}', 'алмасу ${_dateOrDash(k.lastUsedAt)}')}',
                          style: manrope(11.5, FontWeight.w500, color: cInk3)),
                    ]),
              ),
              TextButton(
                onPressed: _busy ? null : () => _revokeKey(k),
                child: Text(tr('Отключить', 'Өшіру'),
                    style: manrope(13, FontWeight.w700, color: cRed)),
              ),
            ]),
          ],
          const SizedBox(height: 12),
          QSoftButton(
            label: tr('Создать ключ', 'Кілт жасау'),
            icon: Icon(Icons.key_rounded, color: cGreen, size: 18),
            onPressed: _busy ? null : _createKey,
          ),
        ]),
      ),
    ]);
  }

  Widget _warehousesSection() {
    final warehouses = context.watch<WarehouseContext>().all;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      QSecLabel(tr('Склады', 'Қоймалар')),
      QCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              tr('Укажите код каждого склада в 1С, чтобы остатки попадали на нужный склад.',
                  'Қалдық дұрыс қоймаға түсуі үшін әр қойманың 1С-тегі кодын көрсетіңіз.'),
              style: manrope(12, FontWeight.w500, color: cInk3, height: 1.4)),
          for (final w in warehouses) ...[
            Divider(color: cLine, height: 20),
            InkWell(
              onTap: _busy ? null : () => _editWarehouseCode(w.id, w.name),
              child: Row(children: [
                Expanded(
                  child: Text(w.name,
                      style: manrope(13.5, FontWeight.w700, color: cInk)),
                ),
                Text(
                    (_whCodes[w.id] ?? '').isEmpty
                        ? tr('не привязан', 'байланбаған')
                        : _whCodes[w.id]!,
                    style: manrope(13, FontWeight.w700,
                        color: (_whCodes[w.id] ?? '').isEmpty ? cInk3 : cGreen)),
                const SizedBox(width: 4),
                Icon(Icons.edit_outlined, size: 16, color: cInk3),
              ]),
            ),
          ],
        ]),
      ),
    ]);
  }

  Widget _defaultsSection() {
    final warehouses = context.watch<WarehouseContext>().all;
    final category = _settings.defaultCategoryKey.isEmpty
        ? null
        : categoryByKey(_settings.defaultCategoryKey);
    Widget label(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(t, style: manrope(12.5, FontWeight.w700, color: cInk2)),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      QSecLabel(tr('Новые товары из 1С', '1С-тен келген жаңа тауарлар')),
      QCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          label(tr('Склад по умолчанию', 'Әдепкі қойма')),
          IntgDropdown<String>(
            value: warehouses.any((w) => w.id == _settings.defaultWarehouseId)
                ? _settings.defaultWarehouseId
                : null,
            hint: tr('Основной склад', 'Негізгі қойма'),
            clearable: true,
            items: {for (final w in warehouses) w.id: w.name},
            onChanged: (v) =>
                _saveSettings(_settings.copyWith(defaultWarehouseId: v ?? '')),
          ),
          const SizedBox(height: 12),
          label(tr('Категория по умолчанию', 'Әдепкі категория')),
          IntgDropdown<String>(
            value: category?.key,
            hint: tr('Не выбрана', 'Таңдалмаған'),
            items: {for (final c in kCategories) c.key: c.name},
            onChanged: (v) => _saveSettings(_settings.copyWith(
                defaultCategoryKey: v ?? '', defaultCategory: '')),
          ),
          if (category != null && category.hasAudience) ...[
            const SizedBox(height: 12),
            label(tr('Для кого', 'Кімге арналған')),
            IntgDropdown<String>(
              value: kTargetGroups.contains(_settings.defaultCategory)
                  ? _settings.defaultCategory
                  : null,
              hint: tr('Не указано', 'Көрсетілмеген'),
              clearable: true,
              items: {for (final g in kTargetGroups) g: trValue(g)},
              onChanged: (v) =>
                  _saveSettings(_settings.copyWith(defaultCategory: v ?? '')),
            ),
          ],
          IntgToggle(
            value: _settings.showOnStorefront,
            title: tr('Сразу показывать на витрине', 'Бірден витринада көрсету'),
            subtitle: tr(
                'Выключено: новые товары скрыты, пока вы не добавите фото',
                'Өшірулі: фото қосқанша жаңа тауарлар жасырын тұрады'),
            onChanged: (v) =>
                _saveSettings(_settings.copyWith(showOnStorefront: v)),
          ),
        ]),
      ),
    ]);
  }

  Widget _logSection() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        QSecLabel(tr('Журнал обмена', 'Алмасу журналы')),
        QCard(
          child: Column(children: [
            for (var i = 0; i < _log.length && i < 15; i++) ...[
              if (i > 0) Divider(color: cLine, height: 18),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(integrationLogTitle(_log[i].source, _log[i].kind),
                            style: manrope(13, FontWeight.w700, color: cInk)),
                        Text(_logDetails(_log[i]),
                            style:
                                manrope(11.5, FontWeight.w500, color: cInk3)),
                      ]),
                ),
                Text(_dateOrDash(_log[i].at),
                    style: manrope(11.5, FontWeight.w600, color: cInk3)),
              ]),
            ],
          ]),
        ),
      ]);

  String _logDetails(IntegrationLogEntry e) {
    final parts = <String>[tr('строк: ${e.total}', 'жол: ${e.total}')];
    if (e.kind == 'items') {
      parts.add(tr('новых: ${e.created}', 'жаңа: ${e.created}'));
      parts.add(tr('обновлено: ${e.updated}', 'жаңарды: ${e.updated}'));
    } else if (e.kind == 'sales') {
      parts.add(tr('записано: ${e.created}', 'жазылды: ${e.created}'));
      if (e.updated > 0) {
        parts.add(tr('повторов: ${e.updated}', 'қайталанған: ${e.updated}'));
      }
    }
    if (e.failed > 0) parts.add(tr('ошибок: ${e.failed}', 'қате: ${e.failed}'));
    return parts.join(' · ');
  }

  String _dateOrDash(DateTime? d) =>
      d == null ? '—' : DateFormat('dd.MM HH:mm').format(d);
}

class _ErrorView extends StatelessWidget {
  final String text;
  final VoidCallback onRetry;
  const _ErrorView({required this.text, required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off_rounded, color: cInk3, size: 40),
            const SizedBox(height: 12),
            Text(text,
                textAlign: TextAlign.center,
                style: manrope(13.5, FontWeight.w600, color: cInk2, height: 1.4)),
            const SizedBox(height: 16),
            QSoftButton(
                label: tr('Повторить', 'Қайталау'), onPressed: onRetry),
          ]),
        ),
      );
}

/// Интеграция RPC қателерінің түсінікті мәтіні.
String integrationError(Object e) {
  final s = e.toString();
  if (s.contains('too_many_keys')) {
    return tr('Можно иметь не больше 5 активных ключей. Отключите ненужный.',
        'Белсенді кілт 5-тен аспауы керек. Керек емесін өшіріңіз.');
  }
  if (s.contains('not_authorized')) {
    return tr('Настройка связи доступна только владельцу магазина.',
        'Байланысты баптау тек дүкен иесіне қолжетімді.');
  }
  if (s.contains('warehouses_owner_external_uidx')) {
    return tr('Этот код уже привязан к другому складу.',
        'Бұл код басқа қоймаға байланған.');
  }
  if (s.contains('integration_status') ||
      s.contains('integration_key_list') ||
      s.contains('PGRST202') ||
      s.contains('42P01')) {
    return tr(
        'Связь с 1С ещё не включена на сервере. Обратитесь в поддержку Qoima.',
        '1С-пен байланыс серверде әлі қосылмаған. Qoima қолдауына жазыңыз.');
  }
  return friendlyError(e);
}

/// 1С бағдарламашысына жіберілетін қысқа нұсқаулық (толығы —
/// docs/integration/1c-integration.md).
String integrationGuideText(String baseUrl) => '''
Qoima — обмен с 1С (HTTP + JSON)

Адрес: $baseUrl
Авторизация: заголовок  Authorization: Bearer <ключ>
(ключ владелец магазина создаёт в приложении: Инструменты → Связь с 1С)

1) Проверка связи
   GET /ping

2) Товары, цены, остатки (1С → Qoima), до 500 строк за запрос
   POST /items
   {"items":[{"external_id":"00-000123","name":"Кроссовки Nike","barcode":"460...",
     "price":25000,"cost":15000,"warehouse_external_id":"000000001",
     "sizes":{"41":2,"42":0}}],
    "options":{"zero_missing_sizes":true}}
   Товар без размеров: вместо "sizes" передайте "quantity": 5.
   Остаток — абсолютный (сколько сейчас на складе), повторная отправка безопасна.

3) Продажи и возвраты из 1С (1С → Qoima)
   POST /sales
   {"sales":[{"doc_id":"ЧЕК-000123","line":1,"type":"sale","external_id":"00-000123",
     "size":"42","quantity":1,"price":25000,"date":"2026-11-10T12:30:00+05:00"}]}
   Повтор того же doc_id+line не создаёт дубль.

4) Продажи Qoima (Qoima → 1С)
   GET /events?after=<последний seq>
   После проведения документов в 1С обязательно подтвердите:
   POST /events/ack   {"up_to": <seq>}
   Пока продажа не подтверждена, Qoima сама вычитает её из остатка,
   который присылает 1С — товар не «вернётся» на склад.

5) Справочно
   GET /warehouses   — склады Qoima и их коды
   GET /stock        — текущие остатки Qoima (сверка)

Лимиты: 120 запросов в минуту, тело до 2 МБ.
''';
