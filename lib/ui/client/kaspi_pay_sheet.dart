import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/lang.dart';
import '../../data/services/kaspi_service.dart';
import '../../theme/qoima_design.dart';

const kKaspiRed = Color(0xFFEB3333);

/// Kaspi-де төлеу парағы: QR + «Kaspi-ді ашу» + төлем күйін тірі бақылау.
///
/// Қайтарады: 'paid' | 'paid_late' | 'mismatch' | null (жабылды/сәтсіз).
/// Тапсырысты сервер (kaspi-webhook → kaspi_apply_event) өзі растайды —
/// мұнда тек күй көрсетіледі, клиент ештеңе «растамайды».
Future<String?> showKaspiPaySheet(BuildContext context, KaspiPayment payment) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      isDismissible: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _KaspiPaySheet(payment: payment),
    );

class _KaspiPaySheet extends StatefulWidget {
  final KaspiPayment payment;
  const _KaspiPaySheet({required this.payment});

  @override
  State<_KaspiPaySheet> createState() => _KaspiPaySheetState();
}

class _KaspiPaySheetState extends State<_KaspiPaySheet> with WidgetsBindingObserver {
  final _svc = KaspiService();
  StreamSubscription<String>? _sub;
  String _status = 'created';
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = _svc.watchPayment(widget.payment.paymentId).listen(_onStatus);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    // Мобильде Kaspi-ді бірден ашамыз; веб-те — түймемен (попап-блокер).
    if (!kIsWeb) WidgetsBinding.instance.addPostFrameCallback((_) => _openKaspi());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _ticker?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Kaspi-ден оралғанда күйді бірден тексереміз.
    if (state == AppLifecycleState.resumed) {
      _svc.paymentStatus(widget.payment.paymentId).then(_onStatus).catchError((_) {});
    }
  }

  void _onStatus(String s) {
    if (!mounted || s.isEmpty || s == _status) return;
    setState(() => _status = s);
    if (s == 'paid' || s == 'paid_late' || s == 'mismatch') {
      Future.delayed(const Duration(milliseconds: 1400), () {
        if (mounted) Navigator.pop(context, s);
      });
    }
  }

  Future<void> _openKaspi() async {
    final url = widget.payment.payUrl;
    if (url.isEmpty) return;
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication, webOnlyWindowName: '_blank');
    } catch (_) {/* QR арқылы төлей алады */}
  }

  int get _secondsLeft {
    final exp = widget.payment.expiresAt;
    if (exp == null) return 0;
    return exp.difference(DateTime.now()).inSeconds.clamp(0, 3600);
  }

  bool get _waiting => _status == 'created' || _status == 'creating';

  ({IconData icon, Color color, String text}) get _view {
    switch (_status) {
      case 'paid':
        return (icon: Icons.check_circle_rounded, color: cGreen, text: tr('Оплата получена — заказ подтверждён', 'Төлем қабылданды — тапсырыс расталды'));
      case 'paid_late':
        return (
          icon: Icons.info_rounded,
          color: cAmber,
          text: tr('Оплата получена, но заказ уже был закрыт — магазин вернёт деньги', 'Төлем түсті, бірақ тапсырыс бұрын жабылған — дүкен ақшаны қайтарады')
        );
      case 'mismatch':
        return (icon: Icons.info_rounded, color: cAmber, text: tr('Платёж проверяется магазином', 'Төлемді дүкен тексеріп жатыр'));
      case 'failed':
        return (icon: Icons.cancel_rounded, color: cRed, text: tr('Оплата не прошла — попробуйте снова', 'Төлем өтпеді — қайта көріңіз'));
      case 'expired':
        return (icon: Icons.timer_off_rounded, color: cRed, text: tr('Время оплаты истекло — создайте новый платёж', 'Төлем уақыты бітті — жаңа төлем жасаңыз'));
      case 'lost':
      case 'error':
        return (
          icon: Icons.help_rounded,
          color: cAmber,
          text: tr('Статус платежа неизвестен — магазин проверит. Если деньги списались, повторно не платите', 'Төлем күйі белгісіз — дүкен тексереді. Ақша шешілсе, қайта төлемеңіз')
        );
      default:
        return (icon: Icons.hourglass_top_rounded, color: kKaspiRed, text: tr('Ждём оплату в Kaspi…', 'Kaspi-дегі төлемді күтудеміз…'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _view;
    final left = _secondsLeft;
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
      decoration: const BoxDecoration(
        color: cSurface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 14, 20, MediaQuery.of(context).padding.bottom + 20),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(color: cLine, borderRadius: BorderRadius.circular(2)),
          ),
          Text(tr('Оплата в Kaspi', 'Kaspi-де төлеу'), style: manrope(18, FontWeight.w800, color: cInk)),
          const SizedBox(height: 4),
          Text(money(widget.payment.amount.toDouble()),
              style: manrope(30, FontWeight.w800, color: cInk, letterSpacing: -1)),
          const SizedBox(height: 14),
          if (_waiting && widget.payment.qrUrl.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: cLine),
              ),
              child: QrImageView(data: widget.payment.qrUrl, size: 190, backgroundColor: Colors.white),
            ),
            const SizedBox(height: 8),
            Text(
              tr('Отсканируйте в Kaspi или нажмите кнопку ниже', 'Kaspi-де сканерлеңіз немесе төмендегі түймені басыңыз'),
              textAlign: TextAlign.center,
              style: manrope(12.5, FontWeight.w600, color: cInk3),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton.icon(
                onPressed: _openKaspi,
                icon: const Icon(Icons.open_in_new_rounded, color: Colors.white, size: 19),
                label: Text(tr('Открыть Kaspi', 'Kaspi-ді ашу'), style: manrope(15.5, FontWeight.w800, color: Colors.white)),
                style: FilledButton.styleFrom(
                  backgroundColor: kKaspiRed,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: v.color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(children: [
              if (_waiting)
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: kKaspiRed))
              else
                Icon(v.icon, color: v.color, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text(v.text, style: manrope(13, FontWeight.w700, color: cInk2, height: 1.35))),
            ]),
          ),
          if (_waiting && left > 0) ...[
            const SizedBox(height: 8),
            Text(
              tr('QR действует ещё ${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}',
                  'QR тағы ${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')} жарамды'),
              style: manrope(12, FontWeight.w600, color: cInk3),
            ),
          ],
          const SizedBox(height: 10),
          TextButton(
            onPressed: () => Navigator.pop(context, _waiting ? null : _status),
            child: Text(_waiting ? tr('Закрыть', 'Жабу') : tr('Готово', 'Дайын'),
                style: manrope(14, FontWeight.w600, color: cInk3)),
          ),
        ]),
      ),
    );
  }
}
