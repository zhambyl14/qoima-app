import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/lang.dart';
import '../../data/services/whatsapp_admin_service.dart';
import '../../theme/qoima_design.dart';

const _waGreen = Color(0xFF1FA855);

/// Платформа баптаулары → «WhatsApp бот»: бот нөмірінің күйі және оны
/// қосымшадан ауыстыру (Railway логтарына кірмей).
///
/// Ағын: жаңа нөмір → WhatsApp берген 8 таңбалы код (ірі, «Көшіру») → жаңа
/// нөмірдің WhatsApp-ында «Телефон нөмірімен байланыстыру» → виджет 2,5 с сайын
/// күйді сұрайды → «Дайын». Код 3 минутта енгізілмесе, ауыстыру тоқтайды, ескі
/// нөмір қалады. Код тек State-те тұрады: кэштелмейді, логқа жазылмайды.
class WhatsappBotCard extends StatefulWidget {
  final WhatsappAdminApi? api;
  final Duration pollInterval;
  const WhatsappBotCard({super.key, this.api, this.pollInterval = const Duration(milliseconds: 2500)});

  @override
  State<WhatsappBotCard> createState() => _WhatsappBotCardState();
}

class _WhatsappBotCardState extends State<WhatsappBotCard> {
  late final WhatsappAdminApi _api = widget.api ?? WhatsappAdminService();
  final _phoneCtrl = TextEditingController();

  bool _loading = true;
  WaBotStatus? _status;
  String? _loadError;

  bool _formOpen = false;
  bool _busy = false;
  String? _error;
  String? _success;

  WaPairCode? _pair; // тек экранда көрсету үшін
  String? _pairPhone;
  int _secondsLeft = 0; // таймер секундтарымен саналады (жүйе сағатына тәуелсіз)
  Timer? _poll;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _stopTimers();
    _phoneCtrl.dispose();
    super.dispose();
  }

  void _stopTimers() {
    _poll?.cancel();
    _tick?.cancel();
    _poll = null;
    _tick = null;
  }

  Future<void> _refresh() async {
    try {
      final s = await _api.status();
      if (!mounted) return;
      setState(() {
        _status = s;
        _loadError = null;
        _loading = false;
      });
    } on WaAdminFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.message;
        _loading = false;
      });
    }
  }

  String? _normalize(String input) {
    var d = input.replaceAll(RegExp(r'\D'), '');
    if (d.length == 11 && d.startsWith('8')) d = '7${d.substring(1)}';
    return RegExp(r'^77\d{9}$').hasMatch(d) ? d : null;
  }

  Future<void> _requestCode() async {
    final phone = _normalize(_phoneCtrl.text);
    if (phone == null) {
      setState(() => _error = tr('Номер в формате 77XXXXXXXXX', 'Нөмір 77XXXXXXXXX форматында болсын'));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _success = null;
    });
    try {
      final pair = await _api.pair(phone);
      if (!mounted) return;
      setState(() {
        _pair = pair;
        _pairPhone = phone;
        _secondsLeft = pair.expiresAt.difference(DateTime.now()).inSeconds.clamp(0, 3600);
        _formOpen = false;
      });
      _startPolling();
    } on WaAdminFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _startPolling() {
    _stopTimers();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_pair == null) return;
      _secondsLeft = _secondsLeft > 0 ? _secondsLeft - 1 : 0;
      if (_secondsLeft == 0) {
        _endPairing(error: tr('Время вышло — код не введён. Старый номер остался.',
            'Уақыт бітті — код енгізілмеді. Ескі нөмір қалды.'));
        return;
      }
      setState(() {}); // кері санақ
    });
    _poll = Timer.periodic(widget.pollInterval, (_) => _pollOnce());
  }

  Future<void> _pollOnce() async {
    if (_pair == null) return;
    try {
      final s = await _api.status();
      if (!mounted || _pair == null) return;
      setState(() => _status = s);
      if (s.ready && s.phone == _pairPhone && !s.isPairing) {
        _endPairing(success: tr('Готово: бот работает на номере ${s.phone}', 'Дайын: бот ${s.phone} нөмірінде жұмыс істейді'));
      } else if (s.pairing == 'failed') {
        _endPairing(error: _failReason(s.error));
      }
    } on WaAdminFailure {
      // Желі үзілсе — келесі сұрауда қайталанады.
    }
  }

  String _failReason(String? code) => switch (code) {
        'TIMEOUT' => tr('Время вышло — код не введён. Старый номер остался.', 'Уақыт бітті — код енгізілмеді. Ескі нөмір қалды.'),
        'AUTH_FAILURE' => tr('WhatsApp отклонил привязку. Старый номер остался.', 'WhatsApp байланыстыруды қабылдамады. Ескі нөмір қалды.'),
        _ => tr('Не удалось подключить номер. Старый номер остался.', 'Нөмір қосылмады. Ескі нөмір қалды.'),
      };

  void _endPairing({String? success, String? error}) {
    _stopTimers();
    setState(() {
      _pair = null; // код жадтан өшеді
      _pairPhone = null;
      _success = success;
      _error = error;
    });
    _refresh();
  }

  Future<void> _cancel() async {
    setState(() => _busy = true);
    try {
      final s = await _api.cancel();
      if (!mounted) return;
      _stopTimers();
      setState(() {
        _pair = null;
        _pairPhone = null;
        _status = s;
        _error = null;
      });
    } on WaAdminFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Отвязать WhatsApp-бота?', 'WhatsApp ботты ажырату керек пе?')),
        content: Text(tr('Коды перестанут приходить в WhatsApp, останется только Telegram. Потом можно привязать новый номер.',
            'Кодтар WhatsApp-қа келмей қалады, тек Telegram қалады. Кейін жаңа нөмір қосуға болады.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Отмена', 'Болдырмау'))),
          TextButton(
            key: const Key('wa-logout-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Отвязать', 'Ажырату'), style: const TextStyle(color: cRed)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
      _success = null;
    });
    try {
      final s = await _api.logout();
      if (mounted) setState(() => _status = s);
    } on WaAdminFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── UI ─────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return QCard(
      padding: const EdgeInsets.all(16),
      child: _loading
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator(color: cGreen, strokeWidth: 2.4)),
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _header(),
              if (_loadError != null) ...[
                const SizedBox(height: 10),
                Text(_loadError!, style: manrope(12.5, FontWeight.w600, color: cRed)),
                const SizedBox(height: 8),
                QSoftButton(label: tr('Повторить', 'Қайталау'), onPressed: () {
                  setState(() => _loading = true);
                  _refresh();
                }),
              ] else if (_pair != null)
                _pairingView()
              else ...[
                if (_formOpen) _form() else _actions(),
              ],
              if (_success != null) ...[
                const SizedBox(height: 10),
                _banner(Icons.check_circle_rounded, cGreen, cGreenTint, _success!),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                _banner(Icons.error_outline_rounded, cRed, cRedTint, _error!),
              ],
            ]),
    );
  }

  Widget _header() {
    final s = _status;
    final (String label, Color color) = _pair != null || (s?.isPairing ?? false)
        ? (tr('Идёт смена номера', 'Нөмір ауыстырылуда'), cAmber)
        : (s?.ready ?? false)
            ? (tr('Работает', 'Жұмыс істеп тұр'), cGreen)
            : (tr('Не подключён', 'Қосылмаған'), cInk3);
    return Row(children: [
      Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: _waGreen.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
        child: const Icon(Icons.chat_rounded, color: _waGreen),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('WhatsApp-бот', 'WhatsApp бот'), style: manrope(15.5, FontWeight.w800, color: cInk)),
          const SizedBox(height: 2),
          Text(label, key: const Key('wa-status'), style: manrope(12.5, FontWeight.w700, color: color)),
          if (s?.phone != null)
            Text('+${s!.phone}', key: const Key('wa-phone'), style: manrope(13, FontWeight.w600, color: cInk2)),
        ]),
      ),
    ]);
  }

  Widget _actions() => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(children: [
          Expanded(
            child: QSoftButton(
              key: const Key('wa-change'),
              label: (_status?.phone != null) ? tr('Сменить номер', 'Нөмірді ауыстыру') : tr('Подключить номер', 'Нөмір қосу'),
              tone: 'green',
              onPressed: _busy
                  ? null
                  : () => setState(() {
                        _formOpen = true;
                        _error = null;
                        _success = null;
                      }),
            ),
          ),
          if (_status?.phone != null) ...[
            const SizedBox(width: 10),
            Expanded(
              child: QSoftButton(
                key: const Key('wa-logout'),
                label: tr('Отвязать', 'Ажырату'),
                tone: 'red',
                onPressed: _busy ? null : _logout,
              ),
            ),
          ],
        ]),
      );

  Widget _form() => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            tr('Новый номер бота. Старый продолжит работать, пока новый не подключится.',
                'Боттың жаңа нөмірі. Жаңасы қосылғанша ескісі жұмыс істей береді.'),
            style: manrope(12.5, FontWeight.w500, color: cInk2, height: 1.4),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('wa-phone-field'),
            controller: _phoneCtrl,
            enabled: !_busy,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(11)],
            decoration: InputDecoration(
              labelText: tr('Номер (77XXXXXXXXX)', 'Нөмір (77XXXXXXXXX)'),
              hintText: '77012345678',
              prefixIcon: const Icon(Icons.call_outlined, color: cInk3, size: 20),
              filled: true,
              fillColor: cSurface,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onSubmitted: (_) => _requestCode(),
          ),
          const SizedBox(height: 10),
          QPrimaryButton(
            key: const Key('wa-get-code'),
            label: tr('Получить код', 'Код алу'),
            isLoading: _busy,
            onPressed: _requestCode,
          ),
          TextButton(
            onPressed: _busy ? null : () => setState(() => _formOpen = false),
            child: Text(tr('Отмена', 'Болдырмау'), style: manrope(13, FontWeight.w600, color: cInk3)),
          ),
        ]),
      );

  Widget _pairingView() {
    final p = _pair!;
    final left = _secondsLeft;
    final code = p.code.length == 8 ? '${p.code.substring(0, 4)}-${p.code.substring(4)}' : p.code;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          decoration: BoxDecoration(
            color: _waGreen.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _waGreen.withValues(alpha: 0.35)),
          ),
          child: Column(children: [
            Text(tr('Код для +$_pairPhone', '+$_pairPhone үшін код'), style: manrope(12.5, FontWeight.w600, color: cInk2)),
            const SizedBox(height: 6),
            SelectableText(code, key: const Key('wa-code'), style: manrope(32, FontWeight.w800, color: cInk, letterSpacing: 4)),
            const SizedBox(height: 6),
            TextButton.icon(
              key: const Key('wa-copy'),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: p.code));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(tr('Скопировано', 'Көшірілді')),
                  duration: const Duration(seconds: 1),
                  behavior: SnackBarBehavior.floating,
                ));
              },
              icon: const Icon(Icons.copy_rounded, size: 18, color: _waGreen),
              label: Text(tr('Копировать', 'Көшіру'), style: manrope(13.5, FontWeight.w700, color: _waGreen)),
            ),
            Text(
              tr('Действует ещё ${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}',
                  'Тағы ${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')} жарамды'),
              key: const Key('wa-countdown'),
              style: manrope(12, FontWeight.w600, color: cInk3),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        Text(
          tr('В WhatsApp нового номера: Настройки → Связанные устройства → Привязка устройства → Привязать по номеру телефона → введите код.',
              'Жаңа нөмірдің WhatsApp-ында: Параметрлер → Байланысқан құрылғылар → Құрылғы байланыстыру → Телефон нөмірімен байланыстыру → кодты енгізіңіз.'),
          style: manrope(12.5, FontWeight.w500, color: cInk2, height: 1.45),
        ),
        const SizedBox(height: 10),
        Row(children: [
          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: _waGreen)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(tr('Ждём подключения…', 'Қосылуын күтудеміз…'), style: manrope(12.5, FontWeight.w600, color: cInk3)),
          ),
        ]),
        const SizedBox(height: 10),
        QSoftButton(
          key: const Key('wa-cancel'),
          label: tr('Отменить', 'Бас тарту'),
          tone: 'gray',
          onPressed: _busy ? null : _cancel,
        ),
      ]),
    );
  }

  Widget _banner(IconData icon, Color fg, Color bg, String text) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: fg, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: manrope(12.5, FontWeight.w600, color: cInk2, height: 1.4))),
        ]),
      );
}
