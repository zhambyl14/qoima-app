import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/error_text.dart';
import '../../../core/feature_flags.dart';
import '../../../core/lang.dart';
import '../../../core/phone_input.dart';
import '../../../data/services/kaspi_service.dart';
import '../../../theme/qoima_design.dart';

const _kaspiRed = Color(0xFFEB3333);

/// Kaspi автотөлем — дүкен иесінің ӨЗ Kaspi Pay кассирі.
///
/// Иесі өзі ашады; superadmin [ownerUid] беріп, иесінің атынан қоса алады
/// (SMS коды кассир нөміріне келеді — иесі айтып береді).
///
/// 0097: иесі қосқан кассир модератор тексергенше `review` күйінде тұрады
/// (клиенттерге Kaspi көрінбейді). Superadmin режимінде экранда тексеру
/// карточкасы (кім, қашан, қай нөмір, Kaspi ұйымы) және тарих шығады.
class KaspiAutopayScreen extends StatefulWidget {
  final String? ownerUid; // тек superadmin үшін
  final String? storeName;
  const KaspiAutopayScreen({super.key, this.ownerUid, this.storeName});

  @override
  State<KaspiAutopayScreen> createState() => _KaspiAutopayScreenState();
}

class _KaspiAutopayScreenState extends State<KaspiAutopayScreen> {
  final _svc = KaspiService();
  final _sb = Supabase.instance.client;
  final _phoneCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();

  bool get _asSuper => widget.ownerUid != null;

  bool _loading = true;
  Object? _loadError;
  KaspiOwnerStatus? _status;
  String _paymentMode = 'platform';
  List<Map<String, dynamic>> _payments = const [];
  List<KaspiMerchantEvent> _events = const [];
  Map<String, Map<String, dynamic>> _people = const {}; // uid → {name, phone, role}

  bool _connecting = false; // форма ашық
  bool _codeSent = false;
  String _maskedPhone = '';
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final status = await _svc.ownerStatus(ownerUid: widget.ownerUid);
      String mode = 'platform';
      try {
        final row = await _sb.from('app_settings').select('value').eq('key', 'payment_mode').maybeSingle();
        mode = (row?['value'] ?? 'platform').toString();
      } catch (_) {}
      List<Map<String, dynamic>> pays = const [];
      try {
        final owner = widget.ownerUid ?? _sb.auth.currentUser?.id ?? '';
        final rows = await _sb
            .from('kaspi_payments')
            .select('id,amount,status,created_at,paid_at,note')
            .eq('owner_uid', owner)
            .neq('status', 'creating')
            .order('created_at', ascending: false)
            .limit(20);
        pays = [for (final r in rows as List) (r as Map).cast<String, dynamic>()];
      } catch (_) {}
      List<KaspiMerchantEvent> events = const [];
      Map<String, Map<String, dynamic>> people = const {};
      if (_asSuper) {
        try {
          events = await _svc.events(widget.ownerUid!);
          final ids = <String>{
            widget.ownerUid!,
            status.merchant.submittedBy,
            status.merchant.reviewedBy,
            ...events.map((e) => e.actorUid),
          }..removeWhere((e) => e.isEmpty);
          final rows = await _sb.from('users').select('id,name,phone,role').inFilter('id', ids.toList());
          people = {
            for (final r in rows as List) (r as Map)['id'].toString(): r.cast<String, dynamic>(),
          };
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _status = status;
        _paymentMode = mode;
        _payments = pays;
        _events = events;
        _people = people;
        _loading = false;
        _connecting = !(status.merchant.isActive || status.merchant.inReview);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e;
        _loading = false;
      });
    }
  }

  void _snack(String msg, {Color color = cGreen}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg), backgroundColor: color, behavior: SnackBarBehavior.floating));
  }

  Future<void> _sendSms() async {
    final phone = kzPhoneToE164(_phoneCtrl.text);
    if (!isValidKzPhone(phone)) {
      setState(() => _error = tr('Введите номер кассира полностью', 'Кассир нөмірін толық енгізіңіз'));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final masked = await _svc.loginStart(phone: phone, ownerUid: widget.ownerUid);
      if (!mounted) return;
      setState(() {
        _codeSent = true;
        _maskedPhone = masked.isEmpty ? phone : masked;
        _codeCtrl.clear();
      });
    } on KaspiFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    final code = _codeCtrl.text.replaceAll(RegExp(r'\D'), '');
    if (code.length < 4) {
      setState(() => _error = tr('Введите код из SMS', 'SMS кодын енгізіңіз'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final st = await _svc.loginVerify(code: code, ownerUid: widget.ownerUid);
      if (!mounted) return;
      _snack(st == 'review'
          ? tr('Отправлено модератору на проверку — после одобрения клиенты смогут платить через Kaspi',
              'Модераторға тексеруге жіберілді — рұқсат берілген соң клиенттер Kaspi арқылы төлей алады')
          : tr('Kaspi подключён', 'Kaspi қосылды'));
      setState(() {
        _codeSent = false;
        _connecting = false;
      });
      await _load();
    } on KaspiFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _check() async {
    setState(() => _busy = true);
    try {
      final state = await _svc.ownerCheck(ownerUid: widget.ownerUid);
      if (!mounted) return;
      _snack(
          state == 'active'
              ? tr('Сессия Kaspi активна', 'Kaspi сессиясы белсенді')
              : tr('Сессия Kaspi прервана — подключите заново', 'Kaspi сессиясы үзілген — қайта қосыңыз'),
          color: state == 'active' ? cGreen : cAmber);
      await _load();
    } on KaspiFailure catch (e) {
      if (mounted) _snack(e.message, color: cRed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Отключить Kaspi?', 'Kaspi-ді ажырату керек пе?')),
        content: Text(tr(
            'Клиенты больше не смогут оплатить через Kaspi автоматически. Оплата переводом с чеком останется.',
            'Клиенттер енді Kaspi арқылы автоматты төлей алмайды. Аударым + чек тәсілі қалады.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Отмена', 'Болдырмау'))),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('Отключить', 'Ажырату'), style: const TextStyle(color: cRed))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await _svc.logout(ownerUid: widget.ownerUid);
      if (!mounted) return;
      _snack(tr('Kaspi отключён', 'Kaspi ажыратылды'));
      await _load();
    } on KaspiFailure catch (e) {
      if (mounted) _snack(e.message, color: cRed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleEnabled(bool on) async {
    setState(() => _busy = true);
    try {
      await _svc.setEnabled(on);
      await _load();
    } catch (e) {
      if (mounted) _snack(friendlyError(e), color: cRed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cBg,
      body: Column(children: [
        QGradientHeader(
          title: tr('Kaspi автооплата', 'Kaspi автотөлем'),
          subtitle: widget.storeName ?? tr('Оплата сразу на ваш Kaspi', 'Төлем бірден сіздің Kaspi-ге'),
          showBack: true,
          onBack: () => Navigator.pop(context),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: cGreen))
              : _loadError != null
                  ? _errorView()
                  : RefreshIndicator(
                      color: cGreen,
                      onRefresh: _load,
                      child: ListView(
                        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).padding.bottom + 32),
                        children: _content(),
                      ),
                    ),
        ),
      ]),
    );
  }

  Widget _errorView() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_loadError is KaspiFailure ? '$_loadError' : friendlyError(_loadError),
                textAlign: TextAlign.center, style: manrope(13.5, FontWeight.w600, color: cInk2)),
            const SizedBox(height: 12),
            QSoftButton(label: tr('Повторить', 'Қайталау'), onPressed: _load),
          ]),
        ),
      );

  List<Widget> _content() {
    final m = _status!.merchant;
    final flagOn = FeatureFlags.instance.isOn(FeatureFlags.kaspiAutopay);
    return [
      if (!flagOn && !_asSuper)
        _note(
            Icons.info_outline,
            cAmber,
            cAmberTint,
            tr('Модератор ещё не включил Kaspi автооплату на платформе. Подключить можно будет после включения.',
                'Модератор платформада Kaspi автотөлемін әлі қоспаған. Қосылған соң қосуға болады.')),
      if (_paymentMode != 'store')
        _note(
            Icons.info_outline,
            cAmber,
            cAmberTint,
            tr('Сейчас платформа принимает оплату на одну карту модератора — кнопка Kaspi у клиентов появится, когда модератор включит режим «оплата каждому магазину».',
                'Қазір платформа төлемді модератордың бір картасына қабылдайды — Kaspi түймесі клиенттерге модератор «әр дүкенге бөлек төлем» режимін қосқанда көрінеді.')),
      if (m.blocked)
        _note(
            Icons.block_rounded,
            cRed,
            cRedTint,
            tr('Автооплата магазина заблокирована модератором${m.blockedReason.isNotEmpty ? ': ${m.blockedReason}' : ''}',
                'Дүкеннің автотөлемін модератор бұғаттаған${m.blockedReason.isNotEmpty ? ': ${m.blockedReason}' : ''}')),
      _statusCard(m),
      const SizedBox(height: 16),
      if (_asSuper) ..._moderation(m),
      if (_showConnect(m)) _connectCard() else const SizedBox.shrink(),
      if (_showConnect(m)) const SizedBox(height: 16),
      _howItWorks(),
      if (_payments.isNotEmpty) ...[
        const SizedBox(height: 22),
        QSecLabel(tr('Последние платежи', 'Соңғы төлемдер')),
        const SizedBox(height: 8),
        ..._payments.map(_paymentRow),
      ],
    ];
  }

  bool _showConnect(KaspiMerchant m) => _connecting || !(m.isActive || m.inReview);

  Widget _note(IconData icon, Color fg, Color bg, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: fg, size: 19),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: manrope(12.5, FontWeight.w600, color: cInk2, height: 1.4))),
          ]),
        ),
      );

  ({String label, Color color}) _statusLabel(KaspiMerchant m) {
    if (m.blocked) return (label: tr('Заблокирован', 'Бұғатталған'), color: cRed);
    switch (m.status) {
      case 'active':
        return m.enabled
            ? (label: tr('Работает', 'Жұмыс істеп тұр'), color: cGreen)
            : (label: tr('Приостановлен', 'Тоқтатылған'), color: cAmber);
      case 'expired':
        return (label: tr('Сессия прервана', 'Сессия үзілген'), color: cRed);
      case 'pending_sms':
        return (label: tr('Ждёт код из SMS', 'SMS кодын күтуде'), color: cAmber);
      case 'review':
        return (label: tr('На проверке у модератора', 'Модератор тексеруде'), color: cAmber);
      case 'rejected':
        return (label: tr('Отклонено модератором', 'Модератор қабылдамады'), color: cRed);
      default:
        return (label: tr('Не подключён', 'Қосылмаған'), color: cInk3);
    }
  }

  Widget _statusCard(KaspiMerchant m) {
    final st = _statusLabel(m);
    return QCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: _kaspiRed.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
            child: const Icon(Icons.qr_code_2_rounded, color: _kaspiRed),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Kaspi Pay', style: manrope(15.5, FontWeight.w800, color: cInk)),
              const SizedBox(height: 2),
              Text(st.label, style: manrope(12.5, FontWeight.w700, color: st.color)),
            ]),
          ),
        ]),
        if (m.isActive || m.inReview || m.status == 'expired') ...[
          const SizedBox(height: 12),
          if (m.cashierPhone.isNotEmpty || m.phoneMasked.isNotEmpty)
            _kv(tr('Кассир', 'Кассир'), m.cashierPhone.isNotEmpty ? m.cashierPhone : m.phoneMasked),
          if (m.orgName.isNotEmpty) _kv(tr('Организация', 'Ұйым'), m.orgName),
        ],
        if (m.inReview && !_asSuper) ...[
          const SizedBox(height: 8),
          _note(
              Icons.hourglass_top_rounded,
              cAmber,
              cAmberTint,
              tr('Модератор проверяет номер кассира и организацию в Kaspi. После одобрения придёт уведомление, и клиенты увидят кнопку «Оплатить в Kaspi».',
                  'Модератор кассир нөмірі мен Kaspi-дегі ұйымды тексеріп жатыр. Рұқсат берілгенде хабарлама келеді, клиенттер «Kaspi-де төлеу» түймесін көреді.')),
          QSoftButton(
              label: tr('Отменить заявку', 'Өтінімді болдырмау'), tone: 'red', onPressed: _busy ? null : _logout),
        ],
        if (m.isRejected && m.reviewNote.isNotEmpty) ...[
          const SizedBox(height: 8),
          _note(
              Icons.block_rounded,
              cRed,
              cRedTint,
              tr('Причина: ${m.reviewNote}. Исправьте и подключите кассира заново.',
                  'Себебі: ${m.reviewNote}. Түзетіп, кассирді қайта қосыңыз.')),
        ],
        if (m.lastError.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(m.lastError, style: manrope(12, FontWeight.w600, color: cRed)),
        ],
        if (m.isActive) ...[
          if (!_asSuper) ...[
            const Divider(height: 22),
            Row(children: [
              Expanded(
                child: Text(
                    tr('Показывать клиентам кнопку «Оплатить в Kaspi»',
                        'Клиенттерге «Kaspi-де төлеу» түймесін көрсету'),
                    style: manrope(13, FontWeight.w600, color: cInk)),
              ),
              Switch(
                value: m.enabled,
                activeTrackColor: cGreen,
                onChanged: _busy ? null : _toggleEnabled,
              ),
            ]),
          ],
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: QSoftButton(
                label: tr('Проверить', 'Тексеру'),
                tone: 'blue',
                onPressed: _busy ? null : _check,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: QSoftButton(
                label: tr('Переподключить', 'Қайта қосу'),
                tone: 'gray',
                onPressed: _busy ? null : () => setState(() => _connecting = true),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          QSoftButton(label: tr('Отключить', 'Ажырату'), tone: 'red', onPressed: _busy ? null : _logout),
        ],
      ]),
    );
  }

  // ── модератор (superadmin) ─────────────────────────────────────────────────

  String _person(String uid) {
    if (uid.isEmpty) return '—';
    final p = _people[uid];
    if (p == null) return '${uid.substring(0, 8)}…';
    final role = switch ((p['role'] ?? '').toString()) {
      'superadmin' => tr('модератор', 'модератор'),
      'admin' => tr('владелец', 'иесі'),
      'seller' => tr('продавец', 'сатушы'),
      final r => r,
    };
    final name = (p['name'] ?? '').toString();
    final phone = (p['phone'] ?? '').toString();
    return [if (name.isNotEmpty) name, if (phone.isNotEmpty) phone, '($role)'].join(' · ');
  }

  String _dt(DateTime? d) {
    if (d == null) return '—';
    final l = d.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(l.day)}.${two(l.month)}.${l.year} ${two(l.hour)}:${two(l.minute)}';
  }

  List<Widget> _moderation(KaspiMerchant m) {
    final out = <Widget>[];
    final owner = _people[widget.ownerUid];
    out.add(QCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text(tr('Данные для проверки', 'Тексеруге арналған деректер'),
                style: manrope(15, FontWeight.w800, color: cInk)),
          ),
          if (m.inReview)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: cAmberTint, borderRadius: BorderRadius.circular(20)),
              child: Text(tr('Ждёт решения', 'Шешім күтуде'), style: manrope(11.5, FontWeight.w800, color: cAmber)),
            ),
        ]),
        const SizedBox(height: 12),
        _kv(tr('Магазин', 'Дүкен'), widget.storeName ?? '—'),
        _kv(tr('Владелец', 'Иесі'),
            owner == null ? '—' : [owner['name'], owner['phone']].where((e) => '${e ?? ''}'.isNotEmpty).join(' · ')),
        _kv(tr('Номер кассира', 'Кассир нөмірі'),
            m.cashierPhone.isNotEmpty ? m.cashierPhone : (m.phoneMasked.isEmpty ? '—' : m.phoneMasked)),
        _kv(tr('Организация в Kaspi', 'Kaspi-дегі ұйым'), m.orgName.isEmpty ? '—' : m.orgName),
        _kv(tr('Подключил', 'Қосқан'), _person(m.submittedBy)),
        _kv(tr('Когда', 'Қашан'), _dt(m.submittedAt ?? m.connectedAt)),
        if (m.approvedPhone.isNotEmpty && m.approvedPhone != m.cashierPhone)
          _kv(tr('Ранее одобрен', 'Бұрын рұқсат етілген'), m.approvedPhone),
        if (m.reviewedAt != null) ...[
          _kv(tr('Решение', 'Шешім'), '${_person(m.reviewedBy)}, ${_dt(m.reviewedAt)}'),
          if (m.reviewNote.isNotEmpty) _kv(tr('Комментарий', 'Түсініктеме'), m.reviewNote),
        ],
        if (m.lastError.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(m.lastError, style: manrope(12, FontWeight.w600, color: cRed)),
        ],
        if (m.inReview) ...[
          const SizedBox(height: 8),
          _note(
              Icons.fact_check_outlined,
              cAmber,
              cAmberTint,
              tr('Сверьте: организация в Kaspi совпадает с магазином/владельцем, номер кассира принадлежит магазину. При одобрении проверим, что сессия Kaspi ещё жива.',
                  'Салыстырыңыз: Kaspi-дегі ұйым дүкенге/иесіне сәйкес пе, кассир нөмірі дүкендікі ме. Рұқсат бергенде Kaspi сессиясының тірі екенін тексереміз.')),
          Row(children: [
            Expanded(
              child: QSoftButton(
                label: tr('Отклонить', 'Бас тарту'),
                tone: 'red',
                onPressed: _busy ? null : _reject,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: QSoftButton(
                label: tr('Разрешить', 'Рұқсат беру'),
                tone: 'green',
                onPressed: _busy ? null : _approve,
              ),
            ),
          ]),
        ],
      ]),
    ));
    out.add(const SizedBox(height: 16));
    if (_events.isNotEmpty) {
      out.add(QSecLabel(tr('История подключения', 'Қосылу тарихы')));
      out.add(const SizedBox(height: 8));
      out.add(QCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(children: [
          for (var i = 0; i < _events.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _eventRow(_events[i]),
          ],
        ]),
      ));
      out.add(const SizedBox(height: 16));
    }
    return out;
  }

  Widget _eventRow(KaspiMerchantEvent e) {
    final (String label, IconData icon, Color color) = switch (e.action) {
      'sms_requested' => (tr('Запрошен SMS-код', 'SMS коды сұралды'), Icons.sms_outlined, cInk2),
      'submitted' => (
          tr('Код подтверждён, отправлено на проверку', 'Код расталды, тексеруге жіберілді'),
          Icons.outbox_outlined,
          cAmber
        ),
      'reconnected' => (tr('Повторный вход тем же номером', 'Сол нөмірмен қайта кірді'), Icons.refresh_rounded, cGreen),
      'approved' => (tr('Разрешено', 'Рұқсат берілді'), Icons.verified_outlined, cGreen),
      'rejected' => (tr('Отклонено', 'Бас тартылды'), Icons.block_rounded, cRed),
      'disconnected' => (tr('Отключено', 'Ажыратылды'), Icons.link_off_rounded, cInk3),
      'blocked' => (tr('Заблокировано', 'Бұғатталды'), Icons.lock_outline_rounded, cRed),
      'unblocked' => (tr('Разблокировано', 'Бұғаттан шықты'), Icons.lock_open_rounded, cGreen),
      'session_expired' => (tr('Сессия Kaspi прервана', 'Kaspi сессиясы үзілді'), Icons.timer_off_outlined, cRed),
      _ => (e.action, Icons.circle_outlined, cInk3),
    };
    final details = [
      if (e.phone.isNotEmpty) e.phone,
      if (e.orgName.isNotEmpty) e.orgName,
      if (e.note.isNotEmpty) '«${e.note}»',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 19, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: manrope(13, FontWeight.w700, color: cInk)),
            if (details.isNotEmpty) Text(details, style: manrope(12, FontWeight.w600, color: cInk2)),
            Text('${_dt(e.at)} · ${_person(e.actorUid)}', style: manrope(11.5, FontWeight.w500, color: cInk3)),
          ]),
        ),
      ]),
    );
  }

  Future<void> _approve() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Разрешить Kaspi автооплату?', 'Kaspi автотөлеміне рұқсат беру керек пе?')),
        content: Text(tr('Клиенты магазина увидят кнопку «Оплатить в Kaspi», деньги пойдут на этот кассир.',
            'Дүкен клиенттері «Kaspi-де төлеу» түймесін көреді, ақша осы кассирге түседі.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Отмена', 'Болдырмау'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Разрешить', 'Рұқсат беру'))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await _svc.review(widget.ownerUid!, approve: true);
      if (!mounted) return;
      _snack(tr('Разрешено — владельцу отправлено уведомление', 'Рұқсат берілді — иесіне хабарлама жіберілді'));
      await _load();
    } on KaspiFailure catch (e) {
      if (mounted) {
        _snack(e.message, color: cRed);
        await _load();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Отклонить заявку?', 'Өтінімнен бас тарту керек пе?')),
        content: TextField(
          controller: ctrl,
          maxLength: 300,
          maxLines: 3,
          minLines: 1,
          decoration: InputDecoration(hintText: tr('Причина (увидит владелец)', 'Себебі (иесі көреді)')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Отмена', 'Болдырмау'))),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('Отклонить', 'Бас тарту'), style: const TextStyle(color: cRed))),
        ],
      ),
    );
    final note = ctrl.text.trim();
    ctrl.dispose();
    if (ok != true) return;
    if (note.isEmpty) {
      _snack(tr('Укажите причину отказа', 'Бас тарту себебін жазыңыз'), color: cRed);
      return;
    }
    setState(() => _busy = true);
    try {
      await _svc.review(widget.ownerUid!, approve: false, note: note);
      if (!mounted) return;
      _snack(tr('Заявка отклонена, сессия Kaspi закрыта', 'Өтінім қабылданбады, Kaspi сессиясы жабылды'),
          color: cAmber);
      await _load();
    } on KaspiFailure catch (e) {
      if (mounted) _snack(e.message, color: cRed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          SizedBox(width: 110, child: Text(k, style: manrope(12.5, FontWeight.w600, color: cInk3))),
          Expanded(child: Text(v, style: manrope(13, FontWeight.w700, color: cInk))),
        ]),
      );

  Widget _connectCard() {
    final m = _status!.merchant;
    final disabled = m.blocked && !_asSuper;
    return QCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Подключение кассира', 'Кассирді қосу'), style: manrope(15, FontWeight.w800, color: cInk)),
        const SizedBox(height: 6),
        Text(
          _asSuper
              ? tr('SMS придёт на номер кассира — попросите владельца продиктовать код.',
                  'SMS кассир нөміріне келеді — иесінен кодты айтып беруін сұраңыз.')
              : tr('Номер кассира из Kaspi Pay (Бизнес). SMS-код придёт на этот номер.',
                  'Kaspi Pay (Бизнес) кассирінің нөмірі. SMS коды осы нөмірге келеді.'),
          style: manrope(12.5, FontWeight.w500, color: cInk2, height: 1.4),
        ),
        const SizedBox(height: 12),
        if (!_codeSent) ...[
          TextField(
            controller: _phoneCtrl,
            enabled: !disabled && !_busy,
            keyboardType: TextInputType.phone,
            inputFormatters: [LengthLimitingTextInputFormatter(18), KzPhoneInputFormatter()],
            decoration: _dec(tr('Номер кассира', 'Кассир нөмірі'), '+7 (700) 000-00-00', Icons.call_outlined),
          ),
          const SizedBox(height: 12),
          QPrimaryButton(
            label: tr('Получить SMS-код', 'SMS кодын алу'),
            isLoading: _busy,
            onPressed: disabled ? null : _sendSms,
          ),
        ] else ...[
          Text(tr('Код отправлен на $_maskedPhone', 'Код жіберілді: $_maskedPhone'),
              style: manrope(13, FontWeight.w600, color: cInk2)),
          const SizedBox(height: 10),
          TextField(
            controller: _codeCtrl,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
            decoration: _dec(tr('Код из SMS', 'SMS коды'), '••••', Icons.sms_outlined),
            onSubmitted: (_) => _verify(),
          ),
          const SizedBox(height: 12),
          QPrimaryButton(label: tr('Подключить', 'Қосу'), isLoading: _busy, onPressed: _verify),
          TextButton(
            onPressed: _busy ? null : () => setState(() => _codeSent = false),
            child: Text(tr('Изменить номер / отправить снова', 'Нөмірді өзгерту / қайта жіберу'),
                style: manrope(13, FontWeight.w600, color: cInk3)),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: manrope(12.5, FontWeight.w600, color: cRed)),
        ],
        if (m.isActive)
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                      _connecting = false;
                      _codeSent = false;
                      _error = null;
                    }),
            child: Text(tr('Отмена', 'Болдырмау'), style: manrope(13, FontWeight.w600, color: cInk3)),
          ),
      ]),
    );
  }

  InputDecoration _dec(String label, String hint, IconData icon) => InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: cInk3, size: 20),
        filled: true,
        fillColor: cSurface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: cLine)),
        enabledBorder:
            OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: cLine)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: cGreen, width: 1.6)),
      );

  Widget _howItWorks() => QCard(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Как это работает', 'Қалай жұмыс істейді'), style: manrope(14.5, FontWeight.w800, color: cInk)),
          const SizedBox(height: 10),
          _step(
              '1',
              tr('В приложении Kaspi Pay добавьте кассира с отдельным номером (например, вторая SIM-карта).',
                  'Kaspi Pay қосымшасында бөлек нөмірмен кассир қосыңыз (мысалы, екінші SIM-карта).')),
          _step(
              '2', tr('Введите здесь номер кассира и код из SMS.', 'Осы жерге кассир нөмірі мен SMS кодын енгізіңіз.')),
          _step(
              '3',
              tr('Клиент нажимает «Оплатить в Kaspi» — деньги приходят на ваш Kaspi, заказ подтверждается сам.',
                  'Клиент «Kaspi-де төлеу» басады — ақша сіздің Kaspi-ге түседі, тапсырыс өзі расталады.')),
          const SizedBox(height: 6),
          _note(
              Icons.warning_amber_rounded,
              cAmber,
              cAmberTint,
              tr('Не входите номером кассира в Kaspi Pay на телефоне — сессия здесь прервётся, и автооплата остановится.',
                  'Кассир нөмірімен телефондағы Kaspi Pay-ге кірмеңіз — мұндағы сессия үзіліп, автотөлем тоқтайды.')),
        ]),
      );

  Widget _step(String n, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: cGreenTint, shape: BoxShape.circle),
            child: Text(n, style: manrope(11.5, FontWeight.w800, color: cGreenDeep)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: manrope(12.5, FontWeight.w500, color: cInk2, height: 1.4))),
        ]),
      );

  Widget _paymentRow(Map<String, dynamic> p) {
    final status = (p['status'] ?? '').toString();
    final (String label, Color color) = switch (status) {
      'paid' => (tr('Оплачен', 'Төленді'), cGreen),
      'created' => (tr('Ожидает оплаты', 'Төлем күтілуде'), cAmber),
      'mismatch' => (tr('Сумма не совпала — проверьте', 'Сома сәйкес емес — тексеріңіз'), cRed),
      'paid_late' => (tr('Оплачен закрытый заказ — верните', 'Жабылған тапсырыс төленді — қайтарыңыз'), cRed),
      'lost' => (tr('Статус неизвестен — проверьте Kaspi', 'Күйі белгісіз — Kaspi-ді тексеріңіз'), cRed),
      'expired' => (tr('Истёк', 'Мерзімі өтті'), cInk3),
      _ => (tr('Не оплачен', 'Төленбеді'), cInk3),
    };
    final at = DateTime.tryParse((p['paid_at'] ?? p['created_at'] ?? '').toString())?.toLocal();
    final date = at == null
        ? ''
        : '${at.day.toString().padLeft(2, '0')}.${at.month.toString().padLeft(2, '0')} '
            '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: QCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(money(((p['amount'] as num?) ?? 0).toDouble()), style: manrope(14.5, FontWeight.w800, color: cInk)),
              const SizedBox(height: 2),
              Text(label, style: manrope(12, FontWeight.w700, color: color)),
            ]),
          ),
          Text(date, style: manrope(12, FontWeight.w600, color: cInk3)),
        ]),
      ),
    );
  }
}
