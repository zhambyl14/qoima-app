import 'package:flutter/foundation.dart' show debugPrint;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/lang.dart';
import 'auth_service.dart' show AuthFailure;

/// Телефонды не үшін растаймыз — сервердегі `purpose`-пен бірдей.
enum OtpPurpose { register, reset, changePhone }

extension on OtpPurpose {
  String get wire => switch (this) {
        OtpPurpose.register => 'register',
        OtpPurpose.reset => 'reset',
        OtpPurpose.changePhone => 'change_phone',
      };
}

/// Код қай арнамен келеді.
enum OtpChannel { telegram, whatsapp }

/// Нөмір иелігінің дәлелі.
///
/// [legacy] = false — жаңа ағын (`phone-auth`): [token] — бір реттік proof
/// (тіркелуде signUp метадеректеріне `otp_proof` болып барады, серверде
/// тексеріліп өшіріледі). [legacy] = true — ескі Telegram ағыны (0013),
/// [token] — telegram_verifications токені (тек backend әлі жаңартылмаған
/// кезде қолданылады).
class PhoneProof {
  final String phone; // E.164: +7XXXXXXXXXX
  final String token;
  final bool legacy;
  const PhoneProof({required this.phone, required this.token, this.legacy = false});
}

class OtpChannels {
  final bool telegram;
  final bool whatsapp;
  final String botUsername;
  const OtpChannels({required this.telegram, required this.whatsapp, required this.botUsername});
}

class OtpRequest {
  final String requestId;
  final OtpChannel channel;

  /// true — нөмір Telegram-да әлі бөлісілмеген: [deepLink]/[appLink]-ті
  /// ашып, ботқа нөмірді бөлісу керек, сонда код сол жерге келеді.
  final bool needLink;
  final int resendIn;
  final String deepLink;
  final String appLink;
  final String startCommand;
  final String botUsername;

  const OtpRequest({
    required this.requestId,
    required this.channel,
    required this.needLink,
    required this.resendIn,
    this.deepLink = '',
    this.appLink = '',
    this.startCommand = '',
    this.botUsername = '',
  });
}

/// `phone-auth` edge function-ның клиенті (Telegram + WhatsApp кодтары).
class PhoneOtpService {
  final SupabaseClient _sb = Supabase.instance.client;

  Future<Map<String, dynamic>> _call(Map<String, dynamic> body) async {
    try {
      final res = await _sb.functions.invoke('phone-auth', body: body);
      final data = res.data;
      return data is Map ? data.cast<String, dynamic>() : <String, dynamic>{};
    } on FunctionException catch (e) {
      final d = e.details;
      final map = d is Map ? d.cast<String, dynamic>() : <String, dynamic>{};
      throw _OtpError(e.status, (map['error'] ?? '').toString(), map);
    }
  }

  /// Қолжетімді арналар. null — жаңа backend әлі орнатылмаған (функция жоқ /
  /// баптаусыз): UI ескі Telegram ағынына көшеді.
  Future<OtpChannels?> channels() async {
    try {
      final m = await _call({'action': 'channels'});
      if (m['ok'] != true) return null;
      return OtpChannels(
        telegram: m['telegram'] == true,
        whatsapp: m['whatsapp'] == true,
        botUsername: (m['botUsername'] ?? '').toString(),
      );
    } on _OtpError catch (e) {
      debugPrint('phone-auth channels unavailable: ${e.status} ${e.code}');
      return null;
    } catch (e) {
      debugPrint('phone-auth channels error: $e');
      return null;
    }
  }

  Future<OtpRequest> request({
    required String phone,
    required OtpChannel channel,
    required OtpPurpose purpose,
  }) async {
    try {
      final m = await _call({
        'action': 'request',
        'phone': phone,
        'channel': channel.name,
        'purpose': purpose.wire,
      });
      return OtpRequest(
        requestId: (m['requestId'] ?? '').toString(),
        channel: channel,
        needLink: m['status'] == 'need_link',
        resendIn: (m['resendIn'] as num?)?.toInt() ?? 60,
        deepLink: (m['deepLink'] ?? '').toString(),
        appLink: (m['appLink'] ?? '').toString(),
        startCommand: (m['startCommand'] ?? '').toString(),
        botUsername: (m['botUsername'] ?? '').toString(),
      );
    } on _OtpError catch (e) {
      throw _failure(e);
    } catch (e) {
      throw _network(e);
    }
  }

  Future<PhoneProof> verify({required String requestId, required String code}) async {
    try {
      final m = await _call({'action': 'verify', 'requestId': requestId, 'code': code});
      final proof = (m['proof'] ?? '').toString();
      final phone = (m['phone'] ?? '').toString();
      if (proof.isEmpty || phone.isEmpty) {
        throw AuthFailure(tr('Не удалось подтвердить код', 'Кодты растау мүмкін болмады'), code: 'unknown');
      }
      return PhoneProof(phone: phone, token: proof);
    } on _OtpError catch (e) {
      throw _failure(e);
    } on AuthFailure {
      rethrow;
    } catch (e) {
      throw _network(e);
    }
  }

  /// Парольді жаңартады. Қайтарады: аккаунттың телефоны (сонымен кіреміз).
  Future<String> resetPassword({required PhoneProof proof, required String newPassword}) async {
    try {
      final m = await _call({'action': 'reset', 'proof': proof.token, 'newPassword': newPassword});
      return (m['phone'] ?? proof.phone).toString();
    } on _OtpError catch (e) {
      throw _failure(e);
    } catch (e) {
      throw _network(e);
    }
  }

  static AuthFailure _network(Object e) {
    debugPrint('phone-auth error: $e');
    return AuthFailure(tr('Проверьте интернет-соединение', 'Интернет байланысын тексеріңіз'),
        code: 'network-request-failed');
  }

  static AuthFailure _failure(_OtpError e) {
    switch (e.code) {
      case 'phone_in_use':
        return AuthFailure(tr('Этот номер уже зарегистрирован', 'Бұл нөмір тіркелген'), code: 'phone-in-use');
      case 'same_phone':
        return AuthFailure(tr('Это ваш текущий номер', 'Бұл — қазіргі нөміріңіз'), code: 'same-phone');
      case 'no_account':
        return AuthFailure(tr('Аккаунт с этим номером не найден', 'Бұл нөмірмен аккаунт табылмады'),
            code: 'user-not-found');
      case 'bad_phone':
        return AuthFailure(tr('Введите номер полностью', 'Нөмірді толық енгізіңіз'), code: 'bad-phone');
      case 'cooldown':
        final s = (e.data['retryAfter'] as num?)?.toInt() ?? 60;
        return AuthFailure(tr('Повторно отправить можно через $s сек', 'Қайта жіберу $s секундтан кейін'),
            code: 'cooldown');
      case 'rate_limited':
        return AuthFailure(tr('Слишком много попыток. Попробуйте через час', 'Әрекет тым көп. Бір сағаттан кейін көріңіз'),
            code: 'too-many-requests');
      case 'not_on_whatsapp':
        return AuthFailure(tr('Этот номер не зарегистрирован в WhatsApp — выберите Telegram',
            'Бұл нөмір WhatsApp-та жоқ — Telegram-ды таңдаңыз'), code: 'not-on-whatsapp');
      case 'whatsapp_failed':
      case 'channel_unavailable':
        return AuthFailure(tr('Сейчас не получилось отправить код. Выберите другой способ',
            'Қазір код жіберілмеді. Басқа тәсілді таңдаңыз'), code: 'channel-unavailable');
      case 'wrong_code':
        final left = (e.data['attemptsLeft'] as num?)?.toInt();
        return AuthFailure(
            left == null
                ? tr('Неверный код', 'Код қате')
                : tr('Неверный код. Осталось попыток: $left', 'Код қате. Қалған әрекет: $left'),
            code: 'wrong-code');
      case 'too_many_attempts':
        return AuthFailure(tr('Слишком много неверных попыток — запросите новый код',
            'Қате әрекет тым көп — жаңа код сұраңыз'), code: 'too-many-attempts');
      case 'expired':
        return AuthFailure(tr('Код устарел — запросите новый', 'Кодтың мерзімі өтті — жаңасын сұраңыз'),
            code: 'expired');
      case 'not_sent':
        return AuthFailure(tr('Сначала поделитесь номером в Telegram — код придёт туда',
            'Алдымен Telegram-да нөміріңізді бөлісіңіз — код сол жерге келеді'), code: 'not-sent');
      case 'not_verified':
        return AuthFailure(tr('Номер не подтверждён', 'Нөмір расталмаған'), code: 'not-verified');
      case 'weak_password':
        return AuthFailure(tr('Пароль должен быть не короче 6 символов', 'Құпиясөз кем дегенде 6 таңба болуы керек'),
            code: 'weak-password');
      case 'not_authenticated':
        return AuthFailure(tr('Войдите заново', 'Қайта кіріңіз'), code: 'no-user');
      default:
        debugPrint('phone-auth unmapped error: ${e.status} ${e.code}');
        return AuthFailure(tr('Сервис временно недоступен. Попробуйте позже',
            'Қызмет уақытша қолжетімсіз. Кейінірек көріңіз'), code: 'unknown');
    }
  }
}

class _OtpError implements Exception {
  final int status;
  final String code;
  final Map<String, dynamic> data;
  _OtpError(this.status, this.code, this.data);
}
