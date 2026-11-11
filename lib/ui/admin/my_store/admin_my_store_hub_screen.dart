import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/error_text.dart';
import '../../../core/feature_flags.dart';
import '../../../core/supabase_config.dart';
import '../../../core/warehouse_context.dart';
import '../../../data/models/store_discount_model.dart';
import '../../../data/models/store_model.dart';
import '../../../data/repositories/admin_questions_repository.dart';
import '../../../data/repositories/admin_reviews_repository.dart';
import '../../../data/repositories/my_store_repository.dart';
import '../../../data/services/firestore_service.dart';
import '../../../data/services/follow_service.dart';
import '../../../data/services/kazpost_service.dart';
import '../../../theme/qoima_design.dart';
import '../../live/live_host_entry.dart';
import '../promos/promos_screen.dart';
import 'admin_my_store_discounts_screen.dart';
import 'admin_questions_screen.dart';
import 'admin_reviews_screen.dart';
import 'admin_store_visibility_screen.dart';
import 'demand_signals_screen.dart';
import 'kaspi_autopay_screen.dart';
import 'referral_settings_screen.dart';
import 'return_policy_settings_screen.dart';
import 'store_broadcast_screen.dart';
import 'ms_widgets.dart';
import 'storefront_manage_screen.dart';
import 'store_data_screen.dart';
import 'stories_manage_screen.dart';
import '../../client/follow/store_follow_button.dart' show followersLabel;

import '../../../core/lang.dart';

class AdminMyStoreHubScreen extends StatelessWidget {
  const AdminMyStoreHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final service = FirestoreService();
    final repo = MyStoreRepository();
    // Басты беттегі «Мой магазин» белгісіндегі сан (пікір+сұрақ қосындысы)
    // осында ЕКІГЕ бөлініп көрсетіледі — пайдаланушы «5» қайдан шыққанын
    // тікелей осы екі пункттен көреді.
    final unansweredReviews = AdminReviewsRepository()
        .watchStoreReviews()
        .map((list) => list.where((r) => !r.hasReply).length);
    final unansweredQuestions = AdminQuestionsRepository()
        .watchStoreQuestions()
        .map((list) => list.where((q) => !q.hasAnswer).length);

    return Scaffold(
      backgroundColor: cBg,
      body: StreamBuilder<StoreModel?>(
        stream: service.watchStore(),
        builder: (context, snap) {
          final store = snap.data;
          final name = (store?.storeName.isNotEmpty ?? false)
              ? store!.storeName
              : tr('Мой магазин', 'Менің дүкенім');
          final isOnline = store?.isPublished ?? false;

          return Column(children: [
            // ── Gradient header ────────────────────────────────────────
            Container(
              decoration: const BoxDecoration(gradient: kGrad),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 22),
                  child: Column(children: [
                    Row(children: [
                      GestureDetector(
                        onTap: () => Navigator.maybePop(context),
                        child: Container(
                          width: 38,
                          height: 38,
                          margin: const EdgeInsets.only(right: 12),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.chevron_left_rounded,
                              color: Colors.white, size: 22),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr('Мой магазин', 'Менің дүкенім'),
                                style: manrope(22, FontWeight.w800,
                                    color: Colors.white, letterSpacing: -0.5)),
                            Text(name,
                                style: manrope(13, FontWeight.w500,
                                    color:
                                        Colors.white.withValues(alpha: 0.75))),
                          ],
                        ),
                      ),
                    ]),
                    const SizedBox(height: 16),

                    // Online toggle → StoreModel.isPublished
                    _OnlineToggleRow(store: store),
                  ]),
                ),
              ),
            ),

            // ── Body ───────────────────────────────────────────────────
            Expanded(
              child: StreamBuilder<List<StoreDiscountModel>>(
                stream: repo.watchDiscounts(),
                builder: (context, dSnap) {
                  final disc =
                      (dSnap.data ?? []).where((d) => d.isActive).length;
                  // Нақты бар (жабылмаған) қоймалар ғана есептеледі.
                  final warehouses = context.watch<WarehouseContext>().all;
                  final existingIds = warehouses.map((w) => w.id).toSet();
                  final whTotal = warehouses.length;
                  final whVisible = (store?.visibleWarehouseIds ?? const [])
                      .where(existingIds.contains)
                      .length;

                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (store != null && store.isBlocked) ...[
                          Container(
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: cRedTint,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(children: [
                              const Icon(Icons.lock_outline_rounded,
                                  color: cRed, size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        tr('Магазин заблокирован',
                                            'Дүкен блокталған'),
                                        style: manrope(13.5, FontWeight.w800,
                                            color: const Color(0xFFB11A2B))),
                                    if (store.blockReason.isNotEmpty)
                                      Text(store.blockReason,
                                          style: manrope(12, FontWeight.w500,
                                              color: cInk2, height: 1.35)),
                                  ],
                                ),
                              ),
                            ]),
                          ),
                          const SizedBox(height: 16),
                        ],
                        // Quick stats
                        Row(children: [
                          _HubStat(
                              icon: Icons.percent_rounded,
                              val: '$disc',
                              lbl: 'Акция',
                              tone: 'red'),
                          const SizedBox(width: 10),
                          _HubStat(
                              icon: Icons.warehouse_outlined,
                              val: '$whTotal',
                              lbl: tr('Склад', 'Қойма'),
                              tone: 'green'),
                          const SizedBox(width: 10),
                          _HubStat(
                              icon: Icons.language_rounded,
                              val: isOnline ? 'ON' : 'OFF',
                              lbl: 'Витрина',
                              tone: 'blue'),
                        ]),
                        // 0084: жазылушылар саны (жалауша қосулы болса)
                        if (store != null && store.adminUid.isNotEmpty)
                          HubFollowerCountLine(storeUid: store.adminUid),
                        const SizedBox(height: 20),

                        // 0095: Kaspi автотөлем — суперадмин жалаушаны қосқанда көрінеді
                        ListenableBuilder(
                          listenable: FeatureFlags.instance,
                          builder: (ctx, _) => !FeatureFlags.instance
                                  .isOn(FeatureFlags.kaspiAutopay)
                              ? const SizedBox.shrink()
                              : Padding(
                                  padding: const EdgeInsets.only(bottom: 20),
                                  child: QMenuItem(
                                    icon: Icons.qr_code_2_rounded,
                                    tone: 'red',
                                    title: tr('Kaspi автооплата', 'Kaspi автотөлем'),
                                    subtitle: tr(
                                        'Клиент платит в Kaspi — заказ подтверждается сам',
                                        'Клиент Kaspi-де төлейді — тапсырыс өзі расталады'),
                                    onTap: () => Navigator.push(
                                        ctx,
                                        MaterialPageRoute(
                                            builder: (_) =>
                                                const KaspiAutopayScreen())),
                                  ),
                                ),
                        ),
                        QSecLabel(tr('Акции', 'Акциялар')),
                        const SizedBox(height: 8),
                        QMenuItem(
                          icon: Icons.percent_rounded,
                          tone: 'red',
                          title:
                              tr('Скидки на товары', 'Тауарларға жеңілдіктер'),
                          subtitle: disc > 0
                              ? tr('$disc активных', '$disc белсенді')
                              : tr('Нет активных скидок',
                                  'Белсенді жеңілдік жоқ'),
                          onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                      const AdminMyStoreDiscountsScreen())),
                        ),
                        const SizedBox(height: 10),
                        QMenuItem(
                          icon: Icons.local_activity_outlined,
                          tone: 'purple',
                          title: tr('Промокоды', 'Промокодтар'),
                          subtitle: tr('Коды со скидкой для клиентов',
                              'Клиенттерге жеңілдік кодтары'),
                          onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const PromosScreen())),
                        ),
                        const SizedBox(height: 10),
                        QMenuItem(
                          icon: Icons.campaign_outlined,
                          tone: 'green',
                          title:
                              tr('Рассылка клиентам', 'Клиенттерге хабарлама'),
                          subtitle: tr('Push-уведомление о новинках/акциях',
                              'Жаңалық/акция туралы push'),
                          onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                      const StoreBroadcastScreen())),
                        ),
                        const SizedBox(height: 10),
                        // Live-эфир — суперадмин қосқанда ғана көрінеді
                        ListenableBuilder(
                          listenable: FeatureFlags.instance,
                          builder: (ctx, _) => !FeatureFlags.instance
                                  .isOn(FeatureFlags.liveShopping)
                              ? const SizedBox.shrink()
                              : Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: QMenuItem(
                                    icon: Icons.sensors_rounded,
                                    tone: 'red',
                                    title: tr('Live-эфир', 'Live-эфир'),
                                    subtitle: tr('Продавайте в прямом эфире',
                                        'Тікелей эфирде сатыңыз'),
                                    onTap: () => openLiveHost(ctx),
                                  ),
                                ),
                        ),
                        // Сторис — суперадмин қосқанда ғана көрінеді
                        ListenableBuilder(
                          listenable: FeatureFlags.instance,
                          builder: (ctx, _) => !FeatureFlags.instance
                                  .isOn(FeatureFlags.stories)
                              ? const SizedBox.shrink()
                              : Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: QMenuItem(
                                    icon: Icons.auto_stories_outlined,
                                    tone: 'purple',
                                    title: tr('Сторис', 'Сторис'),
                                    subtitle: tr(
                                        'Фото на 24 часа для подписчиков',
                                        'Жазылушыларға 24 сағаттық фото'),
                                    onTap: () => Navigator.push(
                                        ctx,
                                        MaterialPageRoute(
                                            builder: (_) =>
                                                const StoriesManageScreen())),
                                  ),
                                ),
                        ),
                        QMenuItem(
                          icon: Icons.card_giftcard_outlined,
                          tone: 'amber',
                          title: tr('Приведи друга', 'Досыңды шақыр'),
                          subtitle: (store?.referralEnabled ?? false)
                              ? tr('Включено · −${store?.referralPercent}%',
                                  'Қосулы · −${store?.referralPercent}%')
                              : tr('Клиенты приводят новых клиентов',
                                  'Клиенттер жаңа клиент әкеледі'),
                          onTap: store == null
                              ? null
                              : () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => ReferralSettingsScreen(
                                          store: store))),
                        ),
                        const SizedBox(height: 20),

                        QSecLabel(tr('Покупатели', 'Сатып алушылар')),
                        const SizedBox(height: 8),
                        StreamBuilder<int>(
                          stream: unansweredReviews,
                          builder: (_, rSnap) {
                            final n = rSnap.data ?? 0;
                            return QMenuItem(
                              icon: Icons.rate_review_outlined,
                              tone: 'amber',
                              title: tr('Отзывы покупателей',
                                  'Сатып алушы пікірлері'),
                              subtitle: n > 0
                                  ? tr('$n без ответа', '$n жауапсыз')
                                  : tr('Читайте и отвечайте на отзывы',
                                      'Пікірлерді оқып, жауап беріңіз'),
                              badgeCount: n,
                              onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) =>
                                          const AdminReviewsScreen())),
                            );
                          },
                        ),
                        const SizedBox(height: 10),
                        StreamBuilder<int>(
                          stream: unansweredQuestions,
                          builder: (_, qSnap) {
                            final n = qSnap.data ?? 0;
                            return QMenuItem(
                              icon: Icons.help_outline_rounded,
                              tone: 'green',
                              title: tr('Вопросы о товарах', 'Тауар сұрақтары'),
                              subtitle: n > 0
                                  ? tr('$n без ответа', '$n жауапсыз')
                                  : tr('Отвечайте на вопросы покупателей',
                                      'Сатып алушы сұрақтарына жауап беріңіз'),
                              badgeCount: n,
                              onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) =>
                                          const AdminQuestionsScreen())),
                            );
                          },
                        ),
                        const SizedBox(height: 10),
                        QMenuItem(
                          icon: Icons.favorite_outline_rounded,
                          tone: 'red',
                          title: tr('Спрос клиентов', 'Клиенттер сұранысы'),
                          subtitle: tr('Что добавляют в избранное',
                              'Таңдаулыға не қосады'),
                          onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const DemandSignalsScreen())),
                        ),
                        const SizedBox(height: 10),
                        QMenuItem(
                          icon: Icons.storefront_outlined,
                          tone: 'blue',
                          title: tr('Витрина магазина', 'Дүкен витринасы'),
                          subtitle: tr('Какие товары видны онлайн + просмотр',
                              'Қай тауар онлайн көрінеді + қарау'),
                          onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                      StorefrontManageScreen(store: store))),
                        ),
                        // Веб-витрина: қосымшасыз ашылатын дүкен беті —
                        // Instagram/WhatsApp-қа қоюға (deno-deploy storeLanding).
                        // Жарияланбаған дүкеннің беті 404 береді, сондықтан
                        // сілтеме тек жарияланған дүкенге ұсынылады.
                        if (store != null &&
                            store.isPublished &&
                            SupabaseConfig.storeShareUrl(store.adminUid)
                                .isNotEmpty) ...[
                          const SizedBox(height: 10),
                          _StoreLinkItem(
                            storeName: store.storeName,
                            url: SupabaseConfig.storeShareUrl(store.adminUid),
                          ),
                        ],
                        const SizedBox(height: 20),

                        QSecLabel(tr('Магазин', 'Дүкен')),
                        const SizedBox(height: 8),
                        QMenuItem(
                          icon: Icons.warehouse_outlined,
                          tone: 'green',
                          title: tr('Склады витрины', 'Витрина қоймалары'),
                          subtitle: whVisible > 0
                              ? tr('$whVisible / $whTotal складов отображается',
                                  '$whVisible / $whTotal қойма көрсетілген')
                              : tr('Склад не выбран', 'Қойма таңдалмаған'),
                          onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                      const AdminStoreVisibilityScreen())),
                        ),
                        const SizedBox(height: 10),
                        QMenuItem(
                          icon: Icons.storefront_rounded,
                          tone: 'blue',
                          title: tr('Данные магазина', 'Дүкен деректері'),
                          subtitle: tr(
                              'Реквизиты и владелец', 'Реквизиттер мен иесі'),
                          onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const StoreDataScreen())),
                        ),
                        // Қайтару шарттары — екі жалаушаның бірі қосулы болса
                        // (set_store_return_policy да солай тексереді, 0082)
                        ListenableBuilder(
                          listenable: FeatureFlags.instance,
                          builder: (_, __) => !(FeatureFlags.instance
                                      .isOn(FeatureFlags.returnNotice) ||
                                  FeatureFlags.instance
                                      .isOn(FeatureFlags.nonReturnable))
                              ? const SizedBox.shrink()
                              : Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: QMenuItem(
                                    icon: Icons.assignment_return_outlined,
                                    tone: 'amber',
                                    title: tr(
                                        'Правила возврата', 'Қайтару ережесі'),
                                    subtitle: tr(
                                        'Срок и условия для покупателей',
                                        'Сатып алушыларға арналған мерзім мен шарттар'),
                                    onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                            builder: (_) =>
                                                const ReturnPolicySettingsScreen())),
                                  ),
                                ),
                        ),
                        // Казпочта — суперадмин қосқанда ғана көрінеді
                        ListenableBuilder(
                          listenable: FeatureFlags.instance,
                          builder: (_, __) => store == null ||
                                  !FeatureFlags.instance
                                      .isOn(FeatureFlags.kazpostDelivery)
                              ? const SizedBox.shrink()
                              : Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: _KazpostToggleRow(store: store),
                                ),
                        ),
                        const SizedBox(height: 32),
                      ],
                    ),
                  );
                },
              ),
            ),
          ]);
        },
      ),
    );
  }
}

// ── _HubStat ───────────────────────────────────────────────────────────────────
/// «12 подписчиков» жолы: жалауша `store_follow` қосулы болса ғана, бір рет оқиды.
class HubFollowerCountLine extends StatefulWidget {
  final String storeUid;
  const HubFollowerCountLine({super.key, required this.storeUid});

  @override
  State<HubFollowerCountLine> createState() => _HubFollowerCountLineState();
}

class _HubFollowerCountLineState extends State<HubFollowerCountLine> {
  int? _count;
  bool _requested = false;

  @override
  void initState() {
    super.initState();
    FeatureFlags.instance.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    FeatureFlags.instance.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    if (_requested || !FeatureFlags.instance.isOn(FeatureFlags.storeFollow)) {
      return;
    }
    _requested = true;
    try {
      final n = await FollowService.instance.followerCount(widget.storeUid);
      if (mounted) setState(() => _count = n);
    } catch (_) {
      _requested = false; // желі қатесі — келесі жалауша өзгерісінде қайталанады
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: FeatureFlags.instance,
      builder: (_, __) {
        final n = _count;
        if (n == null || !FeatureFlags.instance.isOn(FeatureFlags.storeFollow)) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(children: [
            const Icon(Icons.people_alt_outlined, size: 16, color: cInk3),
            const SizedBox(width: 6),
            Text(followersLabel(n),
                key: const ValueKey('hub-followers'),
                style: manrope(12.5, FontWeight.w600, color: cInk2)),
          ]),
        );
      },
    );
  }
}

class _HubStat extends StatelessWidget {
  final IconData icon;
  final String val, lbl, tone;
  const _HubStat(
      {required this.icon,
      required this.val,
      required this.lbl,
      required this.tone});

  Color get _bg =>
      {
        'red': cRedTint,
        'purple': cPurpleTint,
        'blue': cBlueTint,
        'green': cGreenTint
      }[tone] ??
      cGreenTint;
  Color get _fg =>
      {'red': cRed, 'purple': cPurple, 'blue': cBlue, 'green': cGreen}[tone] ??
      cGreen;

  @override
  Widget build(BuildContext context) => Expanded(
        child: QCard(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Column(children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                  color: _bg, borderRadius: BorderRadius.circular(11)),
              child: Icon(icon, color: _fg, size: 17),
            ),
            const SizedBox(height: 8),
            Text(val,
                style: manrope(20, FontWeight.w800,
                    color: cInk, letterSpacing: -0.3)),
            const SizedBox(height: 1),
            Text(lbl, style: manrope(11.5, FontWeight.w600, color: cInk3)),
          ]),
        ),
      );
}

// ── Казпочта — optimistic, сервер қабылдамаса артқа қайтады ──────────────────
class _KazpostToggleRow extends StatefulWidget {
  final StoreModel store;
  const _KazpostToggleRow({required this.store});

  @override
  State<_KazpostToggleRow> createState() => _KazpostToggleRowState();
}

class _KazpostToggleRowState extends State<_KazpostToggleRow> {
  bool? _optimistic;
  bool _saving = false;

  @override
  void didUpdateWidget(_KazpostToggleRow old) {
    super.didUpdateWidget(old);
    if (widget.store.kazpostEnabled != old.store.kazpostEnabled) {
      _optimistic = null;
    }
  }

  Future<void> _toggle(bool next) async {
    if (_saving) return;
    HapticFeedback.selectionClick();
    setState(() {
      _optimistic = next;
      _saving = true;
    });
    try {
      await KazpostService().setStoreEnabled(widget.store.adminUid, next);
    } catch (e) {
      if (!mounted) return;
      setState(() => _optimistic = null); // сәтсіз — артқа қайтарамыз
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(friendlyError(e)),
        backgroundColor: cRed,
        behavior: SnackBarBehavior.floating,
      ));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return QCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
      child: Row(children: [
        const QIconTile(
          tone: 'purple',
          size: 40,
          icon: Icon(Icons.local_post_office_outlined,
              size: 20, color: cPurpleInk),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('Отправка Казпочтой', 'Казпочтамен жөнелту'),
                  style: manrope(14.5, FontWeight.w800, color: cInk)),
              const SizedBox(height: 2),
              Text(
                  tr('Покупатели из других городов смогут оплатить доставку почтой.',
                      'Басқа қаладағы сатып алушылар почтамен жеткізуді төлей алады.'),
                  style: manrope(12.5, FontWeight.w500,
                      color: cInk2, height: 1.35)),
            ],
          ),
        ),
        Switch.adaptive(
          value: _optimistic ?? widget.store.kazpostEnabled,
          activeThumbColor: Colors.white,
          activeTrackColor: cGreen,
          onChanged: _saving ? null : _toggle,
        ),
      ]),
    );
  }
}

// ── Online toggle — optimistic (realtime растауын күтпей бірден басады) ──────
class _OnlineToggleRow extends StatefulWidget {
  final StoreModel? store;
  const _OnlineToggleRow({required this.store});

  @override
  State<_OnlineToggleRow> createState() => _OnlineToggleRowState();
}

class _OnlineToggleRowState extends State<_OnlineToggleRow> {
  // null — сервер мәнін көрсетеміз; сақтау кезінде осы жерге тез арада
  // «болжамды» мәнді жазамыз, realtime растаса (didUpdateWidget) тазаланады.
  bool? _optimistic;
  bool _saving = false;

  @override
  void didUpdateWidget(_OnlineToggleRow old) {
    super.didUpdateWidget(old);
    if (widget.store?.isPublished != old.store?.isPublished) {
      _optimistic = null;
    }
  }

  Future<void> _toggle() async {
    final store = widget.store;
    if (store == null || _saving) return;
    final next = !(_optimistic ?? store.isPublished);
    HapticFeedback.selectionClick();
    setState(() {
      _optimistic = next;
      _saving = true;
    });
    try {
      await FirestoreService().saveStore(store.copyWith(isPublished: next));
    } catch (_) {
      if (!mounted) return;
      setState(() => _optimistic = !next); // сәтсіз — артқа қайтарамыз
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(tr(
            'Не удалось изменить статус витрины. Проверьте интернет.',
            'Витрина күйін өзгерту сәтсіз аяқталды. Интернетті тексеріңіз.')),
        backgroundColor: cRed,
      ));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOnline = _optimistic ?? (widget.store?.isPublished ?? false);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isOnline
                ? const Color(0xFF4AFF98)
                : Colors.white.withValues(alpha: 0.35),
            boxShadow: isOnline
                ? [
                    BoxShadow(
                        color: const Color(0xFF4AFF98).withValues(alpha: 0.4),
                        blurRadius: 8)
                  ]
                : [],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            isOnline
                ? tr('Онлайн-витрина включена', 'Онлайн-витрина қосулы')
                : tr('Онлайн-витрина выключена', 'Онлайн-витрина өшірулі'),
            style: manrope(14, FontWeight.w700, color: Colors.white),
          ),
        ),
        Opacity(
          opacity: _saving ? 0.5 : 1,
          child: MSToggle(
            on: isOnline,
            onTap: widget.store == null ? null : _toggle,
          ),
        ),
      ]),
    );
  }
}

/// «Дүкен сілтемесі» — веб-витринаны бөлісу жолы.
class _StoreLinkItem extends StatelessWidget {
  final String storeName;
  final String url;
  const _StoreLinkItem({required this.storeName, required this.url});

  @override
  Widget build(BuildContext context) => QMenuItem(
        icon: Icons.link_rounded,
        tone: 'green',
        title: tr('Ссылка на магазин', 'Дүкен сілтемесі'),
        subtitle: tr('Веб-витрина для Instagram и WhatsApp',
            'Instagram мен WhatsApp-қа веб-витрина'),
        onTap: () {
          final box = context.findRenderObject() as RenderBox?;
          Share.share(
            '$storeName\n$url',
            subject: storeName,
            sharePositionOrigin:
                box == null ? null : box.localToGlobal(Offset.zero) & box.size,
          );
        },
      );
}
