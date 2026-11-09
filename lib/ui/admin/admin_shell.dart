import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'analytics/analytics_screen.dart';
import 'products/products_screen.dart';
import '../profile/profile_screen.dart';
import '../seller/sales/sales_screen.dart';
import 'admin_home_screen.dart';
import '../../data/services/cloudinary_service.dart';
import '../../data/services/firestore_service.dart';
import '../../data/services/return_service.dart';
import '../../theme/qoima_design.dart';
import '../../theme/qoima_icons.dart';

import '../../core/lang.dart';

class AdminShell extends StatefulWidget {
  const AdminShell({super.key});
  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    // Фондық тазалау: сатылып біткен (14+ күн) тауарлардың жетім Cloudinary
    // фотоларын өшіреді (cron орнына — админ қосымша ашқанда, best-effort).
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Аяқталған (refunded) қайтарулардың фотоларын кезекке қоямыз, содан
      // соң СОЛ ЖЕРДЕ (drainOrphans) кезекті нақты Cloudinary-ден өшіреміз.
      await ReturnService().sweepReturnedPhotos();
      CloudinaryService().drainOrphans();
    });
  }

  static const List<_TabDef> _tabs = [
    _TabDef(Icons.home_outlined, Icons.home_rounded, 'Главная',
        kind: QIconKind.yurt),
    _TabDef(Icons.inventory_2_outlined, Icons.inventory_2_rounded, 'Товары',
        kind: QIconKind.box),
    _TabDef(Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Продажи',
        kind: QIconKind.ledger),
    _TabDef(Icons.bar_chart_outlined, Icons.bar_chart_rounded, 'Аналитика',
        kind: QIconKind.chart),
    _TabDef(Icons.person_outline_rounded, Icons.person_rounded, 'Профиль',
        kind: QIconKind.tumar),
  ];

  static final List<Widget> _screens = [
    const AdminHomeScreen(),
    const ProductsScreen(),
    const SalesScreen(),
    const AnalyticsScreen(),
    const ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: cBg,
      body: _FadeIndexedStack(index: _index, children: _screens),
      bottomNavigationBar: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            decoration: BoxDecoration(
              color: cSurface.withValues(alpha: 0.92),
              border: Border(top: BorderSide(color: cLine, width: 1)),
            ),
            // Edge-to-edge (Android 15+) режимде bottomPad жүйелік навбардың
            // өз биіктігін береді — оған тұрақты 26 қоспаймыз, әйтпесе екі
            // навбар арасында үлкен бос орын пайда болады.
            padding: EdgeInsets.fromLTRB(
                12, 9, 12, bottomPad > 0 ? bottomPad + 8 : 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: List.generate(_tabs.length, (i) {
                final active = i == _index;
                return Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _index = i);
                    },
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        QNavPill(
                            active: active,
                            child: Stack(clipBehavior: Clip.none, children: [
                              QNavIcon(
                                kind: _tabs[i].kind,
                                fallback: _tabs[i].icon,
                                fallbackActive: _tabs[i].activeIcon,
                                active: active,
                                color: active ? cGreen : cInk3,
                                size: 24,
                              ),
                              if (i == 0)
                                Positioned(
                                  top: -4,
                                  right: -6,
                                  child: _OnlineBadge(),
                                ),
                            ])),
                        const SizedBox(height: 3),
                        // FittedBox — үлкен жүйелік шрифтте лейбл екі жолға
                        // бөлінбей, таб еніне сыйып кішірейеді.
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            trValue(_tabs[i].label),
                            maxLines: 1,
                            style: manrope(
                              10.5,
                              active ? FontWeight.w700 : FontWeight.w600,
                              color: active ? cGreen : cInk3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabDef {
  final IconData icon, activeIcon;
  final QIconKind kind;
  final String label;
  const _TabDef(this.icon, this.activeIcon, this.label, {required this.kind});
}

class _OnlineBadge extends StatefulWidget {
  @override
  State<_OnlineBadge> createState() => _OnlineBadgeState();
}

class _OnlineBadgeState extends State<_OnlineBadge> {
  // Ағынды бір рет жасаймыз — shell әр таб басқанда rebuild болғанда
  // badge қайта жазылып, жыпылықтап «жоғалып-пайда болмауы» үшін.
  final Stream<int> _stream = FirestoreService().watchActiveOnlineCount();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<int>(
      stream: _stream,
      builder: (_, snap) {
        final count = snap.data ?? 0;
        if (count == 0) return const SizedBox.shrink();
        return Container(
          constraints: const BoxConstraints(minWidth: 14, minHeight: 14),
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: cRed,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 1.5),
          ),
          child: Center(
            child: Text(
              count > 99 ? '99+' : '$count',
              textAlign: TextAlign.center,
              style: manrope(8, FontWeight.w800, color: Colors.white),
            ),
          ),
        );
      },
    );
  }
}

class _FadeIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget> children;
  const _FadeIndexedStack({required this.index, required this.children});

  @override
  State<_FadeIndexedStack> createState() => _FadeIndexedStackState();
}

class _FadeIndexedStackState extends State<_FadeIndexedStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 200));
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _ctrl.forward();
  }

  @override
  void didUpdateWidget(_FadeIndexedStack old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) _ctrl.forward(from: 0);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _fade,
        child: IndexedStack(index: widget.index, children: widget.children),
      );
}
