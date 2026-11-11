import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/lang.dart';
import '../../core/phone_input.dart';
import '../../data/services/auth_service.dart' show AuthFailure;
import '../../data/services/phone_otp_service.dart';
import '../../theme/qoima_design.dart';
import 'auth_widgets.dart';
import 'telegram_verify_button.dart';

const _tgBlue = Color(0xFF229ED9);
const _tgInk = Color(0xFF1B7FB0);
const _waGreen = Color(0xFF1FA855);

/// Телефонды КОДПЕН растау: нөмір → Telegram / WhatsApp → 6 таңбалы код.
///
/// • WhatsApp — код нөмірге WhatsApp хабарламасы болып келеді.
/// • Telegram — нөмір ботқа бұрын бөлісілген болса код бірден ботқа келеді;
///   бірінші рет болса «Telegram-ды ашу» → ботта «Нөмірімді бөлісу» → код сол
///   жерге келеді (келесі жолдары бөлісу қажет емес).
///
/// Жаңа backend (`phone-auth`) әлі орнатылмаса — ескі [TelegramVerifyButton]
/// көрсетіледі (Vercel-дегі веб нұсқа backend-тен бұрын жаңарса да сынбайды).
class PhoneVerifyField extends StatefulWidget {
  final OtpPurpose purpose;
  final void Function(PhoneProof proof) onVerified;

  /// Растаудан кейін «Өзгерту» басылды — шақырушы сақтаған proof-ты тазалауы керек.
  final VoidCallback? onCleared;

  /// Нөмір алдын ала белгілі және өзгертілмейді (мыс. құпиясөзді ауыстыру).
  final String? lockedPhone;

  /// Бұрын расталған (мыс. тіркелу шеберінде қадамдар арасында жүргенде) —
  /// виджет қайта құрылса да «расталды» күйінде қалады.
  final PhoneProof? initialProof;

  const PhoneVerifyField({
    super.key,
    required this.purpose,
    required this.onVerified,
    this.onCleared,
    this.lockedPhone,
    this.initialProof,
  });

  @override
  State<PhoneVerifyField> createState() => _PhoneVerifyFieldState();
}

enum _Stage { loading, legacy, input, code, verified }

class _PhoneVerifyFieldState extends State<PhoneVerifyField> {
  final _svc = PhoneOtpService();
  final _phoneCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();

  _Stage _stage = _Stage.loading;
  OtpChannels? _channels;
  bool _channelsLoaded = false;
  OtpRequest? _req;
  PhoneProof? _proof;
  OtpChannel? _busyChannel;
  bool _verifying = false;
  String? _error;
  int _resendLeft = 0;
  Timer? _timer;

  String get _phone => widget.lockedPhone ?? kzPhoneToE164(_phoneCtrl.text);

  _Stage get _entryStage {
    if (!_channelsLoaded) return _Stage.loading;
    final ch = _channels;
    return (ch == null || (!ch.telegram && !ch.whatsapp)) ? _Stage.legacy : _Stage.input;
  }

  @override
  void initState() {
    super.initState();
    final initial = widget.initialProof;
    if (initial != null) {
      _proof = initial;
      _stage = _Stage.verified;
    }
    _loadChannels();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _phoneCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadChannels() async {
    final ch = await _svc.channels();
    if (!mounted) return;
    setState(() {
      _channels = ch;
      _channelsLoaded = true;
      if (_stage == _Stage.loading) _stage = _entryStage;
    });
  }

  void _startTimer(int seconds) {
    _timer?.cancel();
    setState(() => _resendLeft = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendLeft = _resendLeft > 0 ? _resendLeft - 1 : 0);
      if (_resendLeft == 0) t.cancel();
    });
  }

  Future<void> _request(OtpChannel channel) async {
    if (_busyChannel != null) return;
    final phone = _phone;
    if (!RegExp(r'^\+7\d{10}$').hasMatch(phone)) {
      setState(() => _error = tr('Введите номер полностью', 'Нөмірді толық енгізіңіз'));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busyChannel = channel;
      _error = null;
    });
    try {
      final req = await _svc.request(phone: phone, channel: channel, purpose: widget.purpose);
      if (!mounted) return;
      _codeCtrl.clear();
      setState(() {
        _req = req;
        _stage = _Stage.code;
      });
      _startTimer(req.resendIn);
      // Мобильде Telegram-ды бірден ашамыз; веб-те — түймемен (попап-блокер).
      if (req.needLink && !kIsWeb) unawaited(_openTelegram());
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busyChannel = null);
    }
  }

  Future<void> _openTelegram() async {
    final req = _req;
    if (req == null) return;
    if (!kIsWeb && req.appLink.isNotEmpty) {
      try {
        if (await launchUrl(Uri.parse(req.appLink), mode: LaunchMode.externalApplication)) return;
      } catch (_) {/* фолбэк төменде */}
    }
    try {
      await launchUrl(Uri.parse(req.deepLink),
          mode: LaunchMode.externalApplication, webOnlyWindowName: '_blank');
    } catch (_) {
      if (mounted) {
        setState(() => _error = tr('Не удалось открыть Telegram — найдите бота вручную',
            'Telegram ашылмады — ботты қолмен іздеңіз'));
      }
    }
  }

  Future<void> _verify() async {
    final req = _req;
    final code = _codeCtrl.text.replaceAll(RegExp(r'\D'), '');
    if (req == null || _verifying) return;
    if (code.length != 6) {
      setState(() => _error = tr('Введите 6-значный код', '6 таңбалы кодты енгізіңіз'));
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      final proof = await _svc.verify(requestId: req.requestId, code: code);
      if (!mounted) return;
      _timer?.cancel();
      setState(() {
        _proof = proof;
        _stage = _Stage.verified;
      });
      widget.onVerified(proof);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  void _backToInput() {
    _timer?.cancel();
    final wasVerified = _stage == _Stage.verified;
    setState(() {
      _stage = _entryStage;
      _req = null;
      _proof = null;
      _error = null;
      _codeCtrl.clear();
    });
    if (wasVerified) widget.onCleared?.call();
  }

  // ── build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    switch (_stage) {
      case _Stage.loading:
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 18),
          child: Center(
              child: SizedBox(
                  width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: cGreen))),
        );
      case _Stage.legacy:
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TelegramVerifyButton(
          onVerified: (phone, token) {
            if (widget.lockedPhone != null && phone != widget.lockedPhone) {
              setState(() => _error = tr('Подтвердите номер своего аккаунта', 'Өз аккаунтыңыздың нөмірін растаңыз'));
              return;
            }
            setState(() => _error = null);
            widget.onVerified(PhoneProof(phone: phone, token: token, legacy: true));
          },
          ),
          _errorText(),
        ]);
      case _Stage.verified:
        return _VerifiedBox(
          phone: _proof?.phone ?? _phone,
          onChange: widget.lockedPhone == null ? _backToInput : null,
        );
      case _Stage.input:
        return _inputStage();
      case _Stage.code:
        return _codeStage();
    }
  }

  Widget _errorText() => _error == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(_error!, style: manrope(12.5, FontWeight.w600, color: cRed, height: 1.35)),
        );

  Widget _inputStage() {
    final ch = _channels!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.lockedPhone == null)
        AuthField(
          controller: _phoneCtrl,
          label: tr('Номер телефона', 'Телефон нөмірі'),
          hint: '+7 (700) 000-00-00',
          icon: Icons.call_outlined,
          keyboardType: TextInputType.phone,
          inputFormatters: [LengthLimitingTextInputFormatter(18), KzPhoneInputFormatter()],
          textInputAction: TextInputAction.done,
        )
      else
        _LockedPhone(phone: widget.lockedPhone!),
      const SizedBox(height: 14),
      Text(tr('Куда отправить код?', 'Кодты қайда жіберейік?'),
          style: manrope(13, FontWeight.w700, color: kFieldLabel)),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
          child: _ChannelButton(
            label: 'Telegram',
            icon: Icons.send_rounded,
            color: _tgBlue,
            enabled: ch.telegram,
            loading: _busyChannel == OtpChannel.telegram,
            onTap: () => _request(OtpChannel.telegram),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ChannelButton(
            label: 'WhatsApp',
            icon: Icons.chat_rounded,
            color: _waGreen,
            enabled: ch.whatsapp,
            loading: _busyChannel == OtpChannel.whatsapp,
            onTap: () => _request(OtpChannel.whatsapp),
          ),
        ),
      ]),
      if (!ch.whatsapp)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
              tr('WhatsApp сейчас недоступен — используйте Telegram',
                  'WhatsApp қазір қолжетімсіз — Telegram-ды қолданыңыз'),
              style: manrope(12, FontWeight.w500, color: cInk3)),
        ),
      _errorText(),
    ]);
  }

  Widget _codeStage() {
    final req = _req!;
    final isTg = req.channel == OtpChannel.telegram;
    final accent = isTg ? _tgBlue : _waGreen;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(isTg ? Icons.send_rounded : Icons.chat_rounded, color: accent, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              req.needLink
                  ? tr('Откройте Telegram и нажмите «Поделиться номером» — бот пришлёт код. Это нужно только один раз.',
                      'Telegram-ды ашып, «Нөмірімді бөлісу» түймесін басыңыз — бот код жібереді. Бұл тек бір рет керек.')
                  : isTg
                      ? tr('Код отправлен в Telegram (бот @${req.botUsername.isEmpty ? 'qoimashybot' : req.botUsername}) на номер $_phone',
                          'Код Telegram-ға жіберілді (@${req.botUsername.isEmpty ? 'qoimashybot' : req.botUsername} боты), нөмір: $_phone')
                      : tr('Код отправлен в WhatsApp на номер $_phone', 'Код WhatsApp-қа жіберілді: $_phone'),
              style: manrope(13, FontWeight.w600, color: cInk2, height: 1.4),
            ),
          ),
        ]),
        if (req.needLink) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 50,
            child: FilledButton.icon(
              onPressed: _openTelegram,
              icon: const Icon(Icons.send_rounded, color: Colors.white, size: 19),
              label: Text(tr('Открыть Telegram', 'Telegram-ды ашу'),
                  style: manrope(15, FontWeight.w800, color: Colors.white)),
              style: FilledButton.styleFrom(
                backgroundColor: _tgBlue,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
          if (req.startCommand.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              tr('Не открывается? Найдите в Telegram бота @${req.botUsername} и отправьте:',
                  'Ашылмаса: Telegram-да @${req.botUsername} ботын тауып, мынаны жіберіңіз:'),
              style: manrope(11.5, FontWeight.w500, color: cInk3, height: 1.35),
            ),
            const SizedBox(height: 6),
            _CopyLine(value: req.startCommand),
          ],
        ],
        const SizedBox(height: 14),
        TextField(
          controller: _codeCtrl,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          style: manrope(24, FontWeight.w800, color: cInk, letterSpacing: 8),
          decoration: InputDecoration(
            hintText: '••••••',
            hintStyle: manrope(24, FontWeight.w800, color: cLine, letterSpacing: 8),
            filled: true,
            fillColor: cSurface,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: cLine)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: accent, width: 1.6)),
          ),
          onChanged: (v) {
            if (_error != null) setState(() => _error = null);
            if (v.length == 6) _verify();
          },
          onSubmitted: (_) => _verify(),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 48,
          child: FilledButton(
            onPressed: _verifying ? null : _verify,
            style: FilledButton.styleFrom(
              backgroundColor: cGreen,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: _verifying
                ? const SizedBox(
                    width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                : Text(tr('Подтвердить', 'Растау'), style: manrope(15, FontWeight.w800, color: Colors.white)),
          ),
        ),
        _errorText(),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: TextButton(
              onPressed: _resendLeft > 0 || _busyChannel != null ? null : () => _request(req.channel),
              child: Text(
                _resendLeft > 0
                    ? tr('Отправить снова · $_resendLeft с', 'Қайта жіберу · $_resendLeft с')
                    : tr('Отправить снова', 'Қайта жіберу'),
                style: manrope(13, FontWeight.w700, color: _resendLeft > 0 ? cInk3 : accent),
              ),
            ),
          ),
          Expanded(
            child: TextButton(
              onPressed: _backToInput,
              child: Text(tr('Другой способ', 'Басқа тәсіл'),
                  style: manrope(13, FontWeight.w600, color: cInk3)),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _ChannelButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool enabled;
  final bool loading;
  final VoidCallback onTap;
  const _ChannelButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.enabled,
    required this.loading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = enabled ? color : cInk3;
    return SizedBox(
      height: 52,
      child: OutlinedButton(
        onPressed: enabled && !loading ? onTap : null,
        style: OutlinedButton.styleFrom(
          backgroundColor: c.withValues(alpha: 0.08),
          side: BorderSide(color: c.withValues(alpha: enabled ? 1 : 0.35), width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
        child: loading
            ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: c))
            : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, color: c, size: 19),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(label,
                      overflow: TextOverflow.ellipsis,
                      style: manrope(14.5, FontWeight.w800, color: enabled ? (c == _tgBlue ? _tgInk : c) : cInk3)),
                ),
              ]),
      ),
    );
  }
}

class _LockedPhone extends StatelessWidget {
  final String phone;
  const _LockedPhone({required this.phone});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: cSurface,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: cLine),
        ),
        child: Row(children: [
          const Icon(Icons.call_outlined, color: cInk3, size: 20),
          const SizedBox(width: 10),
          Text(phone, style: manrope(15, FontWeight.w700, color: cInk)),
        ]),
      );
}

class _CopyLine extends StatelessWidget {
  final String value;
  const _CopyLine({required this.value});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(12, 2, 2, 2),
        decoration: BoxDecoration(
          color: cSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cLine),
        ),
        child: Row(children: [
          Expanded(
            child: Text(value,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: manrope(12, FontWeight.w600, color: cInk2)),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.copy_rounded, size: 18, color: cInk3),
            tooltip: tr('Копировать', 'Көшіру'),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: value));
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(tr('Скопировано', 'Көшірілді')),
                duration: const Duration(seconds: 1),
                behavior: SnackBarBehavior.floating,
              ));
            },
          ),
        ]),
      );
}

class _VerifiedBox extends StatelessWidget {
  final String phone;
  final VoidCallback? onChange;
  const _VerifiedBox({required this.phone, this.onChange});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: cGreenTint,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: cGreen.withValues(alpha: 0.4)),
        ),
        child: Row(children: [
          const Icon(Icons.verified_rounded, color: cGreen, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Номер подтверждён', 'Нөмір расталды'), style: manrope(12, FontWeight.w600, color: cInk2)),
              Text(phone, style: manrope(15.5, FontWeight.w800, color: cInk)),
            ]),
          ),
          if (onChange != null)
            GestureDetector(
              onTap: onChange,
              child: Text(tr('Изменить', 'Өзгерту'), style: manrope(13, FontWeight.w700, color: cGreen)),
            ),
        ]),
      );
}
