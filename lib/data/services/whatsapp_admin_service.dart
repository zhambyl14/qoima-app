import 'package:flutter/foundation.dart' show debugPrint;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/lang.dart';

/// WhatsApp бот күйі (edge `whatsapp-admin` → бот `/admin/status`).
class WaBotStatus {
  final bool ready;
  final String? phone; // 77XXXXXXXXX
  final String pairing; // idle | waiting | failed
  final DateTime? expiresAt;
  final String? pairingPhone;
  final String? error; // TIMEOUT | CODE_TIMEOUT | QR_TIMEOUT | AUTH_FAILURE | …
  final String? mode; // code | qr — how the pending/last link was started
  final String? qr; // the latest (rotated) QR while a QR link is pending; only shown on screen

  const WaBotStatus({
    required this.ready,
    this.phone,
    this.pairing = 'idle',
    this.expiresAt,
    this.pairingPhone,
    this.error,
    this.mode,
    this.qr,
  });

  bool get isPairing => pairing == 'waiting';

  factory WaBotStatus.fromMap(Map<String, dynamic> m) => WaBotStatus(
    ready: m['ready'] == true,
    phone: (m['phone'] as String?)?.trim().isEmpty ?? true ? null : m['phone'] as String,
    pairing: (m['pairing'] ?? 'idle').toString(),
    expiresAt: DateTime.tryParse((m['expiresAt'] ?? '').toString()),
    pairingPhone: m['pairingPhone'] as String?,
    error: m['error'] as String?,
    mode: m['mode'] as String?,
    qr: (m['qr'] is String && (m['qr'] as String).isNotEmpty) ? m['qr'] as String : null,
  );
}

/// QR арқылы байланыстыру: QR мәтіні тек экранда салынады, кэштелмейді, логқа жазылмайды.
class WaPairQr {
  final String qr;
  final DateTime expiresAt;
  const WaPairQr({required this.qr, required this.expiresAt});
}

/// Pairing-код — тек жадта, экранда көрсету үшін. Кэштелмейді, логқа жазылмайды.
class WaPairCode {
  final String code;
  final DateTime expiresAt;
  const WaPairCode({required this.code, required this.expiresAt});
}

class WaAdminFailure implements Exception {
  final String code;
  final String message;
  WaAdminFailure(this.code, this.message);
  @override
  String toString() => message;
}

/// Виджет-тестте жалған іске асыру беру үшін интерфейс.
abstract class WhatsappAdminApi {
  Future<WaBotStatus> status();
  Future<WaPairCode> pair(String phone);

  /// WhatsApp pairing-код бермегенде: бот нөмірінің телефонымен сканерленетін QR.
  Future<WaPairQr> pairQr();
  Future<WaBotStatus> cancel();
  Future<WaBotStatus> logout();
}

class WhatsappAdminService implements WhatsappAdminApi {
  final SupabaseClient _sb = Supabase.instance.client;

  Future<Map<String, dynamic>> _call(Map<String, dynamic> body) async {
    try {
      final res = await _sb.functions.invoke('whatsapp-admin', body: body);
      final d = res.data;
      return d is Map ? d.cast<String, dynamic>() : <String, dynamic>{};
    } on FunctionException catch (e) {
      final d = e.details;
      final m = d is Map ? d.cast<String, dynamic>() : <String, dynamic>{};
      throw _failure((m['error'] ?? 'server_error').toString(), e.status, m);
    } catch (e) {
      if (e is WaAdminFailure) rethrow;
      debugPrint('whatsapp-admin call failed: ${e.runtimeType}');
      throw WaAdminFailure('network', tr('Проверьте интернет-соединение', 'Интернет байланысын тексеріңіз'));
    }
  }

  @override
  Future<WaBotStatus> status() async => WaBotStatus.fromMap(await _call({'action': 'status'}));

  @override
  Future<WaPairCode> pair(String phone) async {
    final m = await _call({'action': 'pair', 'phone': phone});
    final code = (m['code'] ?? '').toString();
    if (code.isEmpty) {
      throw WaAdminFailure(
        'no_code',
        tr('WhatsApp не выдал код — попробуйте ещё раз', 'WhatsApp код бермеді — қайталап көріңіз'),
      );
    }
    return WaPairCode(
      code: code,
      expiresAt: DateTime.tryParse((m['expiresAt'] ?? '').toString()) ?? DateTime.now().add(const Duration(minutes: 3)),
    );
  }

  @override
  Future<WaPairQr> pairQr() async {
    final m = await _call({'action': 'pair_qr'});
    final qr = (m['qr'] ?? '').toString();
    if (qr.isEmpty) {
      throw WaAdminFailure(
        'no_qr',
        tr('WhatsApp не выдал QR — попробуйте ещё раз', 'WhatsApp QR бермеді — қайталап көріңіз'),
      );
    }
    return WaPairQr(
      qr: qr,
      expiresAt: DateTime.tryParse((m['expiresAt'] ?? '').toString()) ?? DateTime.now().add(const Duration(minutes: 3)),
    );
  }

  @override
  Future<WaBotStatus> cancel() async => WaBotStatus.fromMap(await _call({'action': 'cancel'}));

  @override
  Future<WaBotStatus> logout() async => WaBotStatus.fromMap(await _call({'action': 'logout'}));

  static WaAdminFailure _failure(String code, int status, Map<String, dynamic> m) {
    switch (code) {
      case 'forbidden':
        return WaAdminFailure(code, tr('Доступно только модератору', 'Тек модераторға қолжетімді'));
      case 'not_authenticated':
        return WaAdminFailure(code, tr('Войдите заново', 'Қайта кіріңіз'));
      case 'invalid_phone':
        return WaAdminFailure(code, tr('Номер в формате 77XXXXXXXXX', 'Нөмір 77XXXXXXXXX форматында болсын'));
      case 'too_soon':
        final s = (m['retryAfter'] as num?)?.toInt() ?? 30;
        return WaAdminFailure(code, tr('Повторить можно через $s сек', 'Қайталау $s секундтан кейін'));
      case 'already_active':
        return WaAdminFailure(code, tr('Этот номер уже подключён', 'Бұл нөмір қосылып тұр'));
      case 'pair_code_timeout':
      case 'pair_failed':
        return WaAdminFailure(
          code,
          tr('WhatsApp не выдал код. Попробуйте подключить по QR.', 'WhatsApp код бермеді. QR арқылы қосып көріңіз.'),
        );
      case 'pair_qr_timeout':
        return WaAdminFailure(
          code,
          tr('WhatsApp не выдал QR — попробуйте позже', 'WhatsApp QR бермеді — кейінірек көріңіз'),
        );
      case 'not_configured':
        return WaAdminFailure(
          code,
          tr('Бот не настроен (WHATSAPP_BOT_URL / TOKEN)', 'Бот бапталмаған (WHATSAPP_BOT_URL / TOKEN)'),
        );
      case 'bot_unavailable':
        return WaAdminFailure(
          code,
          tr('Сервер бота недоступен — проверьте Railway', 'Бот сервері қолжетімсіз — Railway-ді тексеріңіз'),
        );
      default:
        debugPrint('whatsapp-admin error: $status $code');
        return WaAdminFailure(code, tr('Не удалось выполнить ($code)', 'Орындалмады ($code)'));
    }
  }
}
