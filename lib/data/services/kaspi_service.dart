import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/lang.dart';

/// Kaspi автотөлем — әр дүкен иесінің өз Kaspi Pay кассирі (0095).
///
/// Барлық сезімтал әрекет edge `kaspi` арқылы (JWT тексеріледі, сома тек БД-дан);
/// кесте оқу RLS-пен: иесі — өз қосылымы мен төлемдері, клиент — өз төлемдері.
class KaspiMerchant {
  final String ownerUid;
  final String status; // none | pending_sms | review | active | expired | rejected (0097)
  final String phoneMasked;
  final String orgName;
  final bool enabled;
  final bool blocked;
  final String blockedReason;
  final String lastError;
  final DateTime? connectedAt;
  // 0097: модерация
  final String cashierPhone;
  final String approvedPhone;
  final DateTime? submittedAt;
  final String submittedBy;
  final DateTime? reviewedAt;
  final String reviewedBy;
  final String reviewNote;

  const KaspiMerchant({
    required this.ownerUid,
    this.status = 'none',
    this.phoneMasked = '',
    this.orgName = '',
    this.enabled = true,
    this.blocked = false,
    this.blockedReason = '',
    this.lastError = '',
    this.connectedAt,
    this.cashierPhone = '',
    this.approvedPhone = '',
    this.submittedAt,
    this.submittedBy = '',
    this.reviewedAt,
    this.reviewedBy = '',
    this.reviewNote = '',
  });

  bool get isActive => status == 'active';

  /// Модератор тексеруін күтуде (0097) — клиенттерге Kaspi әлі көрінбейді.
  bool get inReview => status == 'review';
  bool get isRejected => status == 'rejected';

  factory KaspiMerchant.fromMap(Map<String, dynamic> m) => KaspiMerchant(
        ownerUid: (m['owner_uid'] ?? '').toString(),
        status: (m['status'] ?? 'none').toString(),
        phoneMasked: (m['phone_masked'] ?? '').toString(),
        orgName: (m['org_name'] ?? '').toString(),
        enabled: m['enabled'] != false,
        blocked: m['blocked'] == true,
        blockedReason: (m['blocked_reason'] ?? '').toString(),
        lastError: (m['last_error'] ?? '').toString(),
        connectedAt: DateTime.tryParse((m['connected_at'] ?? '').toString()),
        cashierPhone: (m['cashier_phone'] ?? '').toString(),
        approvedPhone: (m['approved_phone'] ?? '').toString(),
        submittedAt: DateTime.tryParse((m['submitted_at'] ?? '').toString()),
        submittedBy: (m['submitted_by'] ?? '').toString(),
        reviewedAt: DateTime.tryParse((m['reviewed_at'] ?? '').toString()),
        reviewedBy: (m['reviewed_by'] ?? '').toString(),
        reviewNote: (m['review_note'] ?? '').toString(),
      );
}

/// Kaspi қосылымының тарихы (0097): кім, қашан, қай нөмірге SMS, не болды.
class KaspiMerchantEvent {
  final DateTime at;
  final String actorUid;
  final String actorRole; // owner | superadmin | system
  final String action;
  final String phone;
  final String orgName;
  final String note;
  const KaspiMerchantEvent({
    required this.at,
    required this.actorUid,
    required this.actorRole,
    required this.action,
    this.phone = '',
    this.orgName = '',
    this.note = '',
  });

  factory KaspiMerchantEvent.fromMap(Map<String, dynamic> m) => KaspiMerchantEvent(
        at: DateTime.tryParse((m['at'] ?? '').toString())?.toLocal() ?? DateTime.now(),
        actorUid: (m['actor_uid'] ?? '').toString(),
        actorRole: (m['actor_role'] ?? '').toString(),
        action: (m['action'] ?? '').toString(),
        phone: (m['phone'] ?? '').toString(),
        orgName: (m['org_name'] ?? '').toString(),
        note: (m['note'] ?? '').toString(),
      );
}

class KaspiOwnerStatus {
  final KaspiMerchant merchant;

  /// Bridge-тегі нақты сессия күйі (none | active | expired); null — bridge қолжетімсіз.
  final String? bridgeState;
  const KaspiOwnerStatus({required this.merchant, this.bridgeState});
}

class KaspiPayment {
  final String paymentId;
  final String payUrl;
  final String qrUrl;
  final int amount;
  final DateTime? expiresAt;
  const KaspiPayment({
    required this.paymentId,
    required this.payUrl,
    required this.qrUrl,
    required this.amount,
    this.expiresAt,
  });
}

class KaspiFailure implements Exception {
  final String code;
  final String message;
  KaspiFailure(this.code, this.message);
  @override
  String toString() => message;
}

class KaspiService {
  final SupabaseClient _sb = Supabase.instance.client;

  Future<Map<String, dynamic>> _call(Map<String, dynamic> body) async {
    try {
      final res = await _sb.functions.invoke('kaspi', body: body);
      final d = res.data;
      return d is Map ? d.cast<String, dynamic>() : <String, dynamic>{};
    } on FunctionException catch (e) {
      final d = e.details;
      final m = d is Map ? d.cast<String, dynamic>() : <String, dynamic>{};
      throw _failure((m['error'] ?? 'server_error').toString(), e.status);
    } catch (e) {
      if (e is KaspiFailure) rethrow;
      debugPrint('kaspi call failed: $e');
      throw KaspiFailure('network', tr('Проверьте интернет-соединение', 'Интернет байланысын тексеріңіз'));
    }
  }

  // ── дүкен иесі (немесе superadmin: [ownerUid]) ─────────────────────────────

  Future<KaspiOwnerStatus> ownerStatus({String? ownerUid}) async {
    final m = await _call({'action': 'owner_status', if (ownerUid != null) 'ownerUid': ownerUid});
    final row = m['merchant'];
    final session = m['session'];
    return KaspiOwnerStatus(
      merchant:
          row is Map ? KaspiMerchant.fromMap(row.cast<String, dynamic>()) : KaspiMerchant(ownerUid: ownerUid ?? ''),
      bridgeState: session is Map ? (session['state'] ?? 'none').toString() : null,
    );
  }

  /// Kaspi-ден сессияның тірі екенін тексереді. Қайтарады: active | expired | none.
  Future<String> ownerCheck({String? ownerUid}) async {
    final m = await _call({'action': 'owner_check', if (ownerUid != null) 'ownerUid': ownerUid});
    final s = m['session'];
    return s is Map ? (s['state'] ?? 'none').toString() : 'none';
  }

  /// Кассир нөміріне Kaspi SMS кодын жібертеді. Қайтарады: маскаланған нөмір.
  Future<String> loginStart({required String phone, String? ownerUid}) async {
    final m = await _call({'action': 'owner_login_start', 'phone': phone, if (ownerUid != null) 'ownerUid': ownerUid});
    return (m['phoneMasked'] ?? '').toString();
  }

  /// Қайтарады: жаңа күй — `review` (модераторға кетті) немесе `active`.
  Future<String> loginVerify({required String code, String? ownerUid}) async {
    final m = await _call({'action': 'owner_login_verify', 'code': code, if (ownerUid != null) 'ownerUid': ownerUid});
    return (m['status'] ?? 'active').toString();
  }

  /// Тек superadmin (модератор): рұқсат беру немесе себебімен бас тарту.
  Future<void> review(String ownerUid, {required bool approve, String note = ''}) async {
    await _call({'action': 'owner_review', 'ownerUid': ownerUid, 'approve': approve, 'note': note});
  }

  /// Қосылым тарихы (иесі — өзінікін, superadmin — бәрін; RLS).
  Future<List<KaspiMerchantEvent>> events(String ownerUid, {int limit = 50}) async {
    final rows = await _sb
        .from('kaspi_merchant_events')
        .select()
        .eq('owner_uid', ownerUid)
        .order('at', ascending: false)
        .limit(limit);
    return [for (final r in rows as List) KaspiMerchantEvent.fromMap((r as Map).cast<String, dynamic>())];
  }

  Future<void> logout({String? ownerUid}) async {
    await _call({'action': 'owner_logout', if (ownerUid != null) 'ownerUid': ownerUid});
  }

  /// Иесі автотөлемді уақытша тоқтатады/қосады.
  Future<void> setEnabled(bool enabled) async {
    await _sb.rpc('kaspi_set_enabled', params: {'p_enabled': enabled});
  }

  /// Тек superadmin.
  Future<void> setBlocked(String ownerUid, bool blocked, {String reason = ''}) async {
    await _sb.rpc('kaspi_set_blocked', params: {'p_owner': ownerUid, 'p_blocked': blocked, 'p_reason': reason});
  }

  /// Тек superadmin: барлық қосылымдар (RLS).
  Future<List<KaspiMerchant>> listMerchants() async {
    final rows = await _sb.from('kaspi_merchants').select().order('updated_at', ascending: false);
    return [for (final r in rows as List) KaspiMerchant.fromMap((r as Map).cast<String, dynamic>())];
  }

  // ── клиент ─────────────────────────────────────────────────────────────────

  /// Қай дүкендерде автотөлем қосулы (checkout). Қате болса — бос (чекпен төлей береді).
  Future<Set<String>> autopayOwners(Iterable<String> ownerUids) async {
    final ids = ownerUids.where((e) => e.isNotEmpty).toSet().toList();
    if (ids.isEmpty) return {};
    try {
      final res = await _sb.rpc('kaspi_autopay_owners', params: {'p_owner_uids': ids});
      return {for (final e in (res as List? ?? const [])) e.toString()};
    } catch (e) {
      debugPrint('kaspi_autopay_owners: $e');
      return {};
    }
  }

  Future<KaspiPayment> pay(List<String> orderIds) async {
    final m = await _call({'action': 'pay', 'orderIds': orderIds});
    return KaspiPayment(
      paymentId: (m['paymentId'] ?? '').toString(),
      payUrl: (m['payUrl'] ?? '').toString(),
      qrUrl: (m['qrUrl'] ?? '').toString(),
      amount: (m['amount'] as num?)?.toInt() ?? 0,
      expiresAt: DateTime.tryParse((m['expiresAt'] ?? '').toString()),
    );
  }

  /// Төлем күйі (created → paid | failed | expired | lost | mismatch | paid_late).
  Future<String> paymentStatus(String paymentId) async {
    final row = await _sb.from('kaspi_payments').select('status').eq('id', paymentId).maybeSingle();
    return (row?['status'] ?? 'created').toString();
  }

  /// Realtime + 4 секундтық сақтандыру сұрауы (веб-те realtime үзілсе де жаңарады).
  Stream<String> watchPayment(String paymentId) {
    late final StreamController<String> ctrl;
    RealtimeChannel? channel;
    Timer? poll;
    String? last;

    void emit(String s) {
      if (s == last || ctrl.isClosed) return;
      last = s;
      ctrl.add(s);
    }

    ctrl = StreamController<String>(
      onListen: () {
        channel = _sb
            .channel('kaspi_payment_$paymentId')
            .onPostgresChanges(
              event: PostgresChangeEvent.update,
              schema: 'public',
              table: 'kaspi_payments',
              filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'id', value: paymentId),
              callback: (p) => emit((p.newRecord['status'] ?? '').toString()),
            )
            .subscribe();
        poll = Timer.periodic(const Duration(seconds: 4), (_) async {
          try {
            emit(await paymentStatus(paymentId));
          } catch (_) {/* желі — келесі жолы */}
        });
      },
      onCancel: () async {
        poll?.cancel();
        final ch = channel;
        if (ch != null) await _sb.removeChannel(ch);
      },
    );
    return ctrl.stream;
  }

  static KaspiFailure _failure(String code, int status) {
    String msg;
    switch (code) {
      case 'disabled':
        msg = tr('Kaspi автооплата пока выключена модератором', 'Kaspi автотөлемін модератор әлі қоспаған');
      case 'merchant_blocked':
        msg = tr('Автооплата для магазина заблокирована модератором', 'Дүкеннің автотөлемін модератор бұғаттаған');
      case 'merchant_unavailable':
        msg = tr('Kaspi магазина временно недоступен — оплатите переводом и прикрепите чек',
            'Дүкеннің Kaspi-і уақытша қолжетімсіз — аударыммен төлеп, чек тіркеңіз');
      case 'not_in_review':
        msg = tr('Заявка уже рассмотрена — обновите экран', 'Өтінім қаралып қойған — экранды жаңартыңыз');
      case 'session_expired':
        msg = tr('Сессия Kaspi уже прервана — владельцу нужно подключить кассира заново',
            'Kaspi сессиясы үзілген — иесі кассирді қайта қосуы керек');
      case 'note_required':
        msg = tr('Укажите причину отказа', 'Бас тарту себебін жазыңыз');
      case 'only_superadmin':
        msg = tr('Доступно только модератору', 'Тек модераторға қолжетімді');
      case 'only_owner':
      case 'forbidden':
        msg = tr('Подключать Kaspi может только владелец магазина', 'Kaspi-ді тек дүкен иесі қоса алады');
      case 'bad_phone':
        msg = tr('Введите номер кассира полностью', 'Кассир нөмірін толық енгізіңіз');
      case 'bad_code':
      case 'wrong_code':
      case 'code_rejected':
        msg = tr('Неверный код из SMS', 'SMS коды қате');
      case 'expired':
      case 'no_pending_login':
        msg = tr('Код устарел — запросите SMS заново', 'Кодтың мерзімі өтті — SMS-ті қайта сұраңыз');
      case 'too_many_attempts':
      case 'rate_limited':
        msg = tr('Слишком много попыток. Попробуйте позже', 'Әрекет тым көп. Кейінірек көріңіз');
      case 'oldversiontoupdate':
        msg = tr('Kaspi требует обновить версию сервиса — сообщите модератору',
            'Kaspi сервис нұсқасын жаңартуды талап етеді — модераторға хабарлаңыз');
      case 'already_paid':
        msg = tr('Этот заказ уже оплачен', 'Бұл тапсырыс төленіп қойған');
      case 'receipt_already_submitted':
        msg = tr('Чек уже прикреплён — дождитесь проверки магазином', 'Чек тіркелген — дүкеннің тексеруін күтіңіз');
      case 'order_state_changed':
        msg = tr('Статус заказа изменился — обновите список', 'Тапсырыс күйі өзгерді — тізімді жаңартыңыз');
      case 'not_configured':
      case 'bridge_unavailable':
      case 'bridge_error':
      case 'kaspi_unavailable':
        msg = tr('Kaspi сейчас недоступен. Попробуйте позже', 'Kaspi қазір қолжетімсіз. Кейінірек көріңіз');
      case 'not_authenticated':
        msg = tr('Войдите заново', 'Қайта кіріңіз');
      default:
        debugPrint('kaspi unmapped error: $status $code');
        msg = tr('Не удалось выполнить. Попробуйте позже', 'Орындалмады. Кейінірек көріңіз');
    }
    return KaspiFailure(code, msg);
  }
}
