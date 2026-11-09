import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../admin/products/products_screen.dart';
import '../profile/profile_screen.dart';
import 'sales/sales_screen.dart';
import 'seller_online_screen.dart';
import '../../data/services/auth_service.dart';
import '../../data/services/firestore_service.dart';
import '../../theme/qoima_design.dart';
import '../../theme/qoima_icons.dart';

import '../../core/lang.dart';

class SellerShell extends StatefulWidget {
  const SellerShell({super.key});
  @override
  State<SellerShell> createState() => _SellerShellState();
}

class _SellerShellState extends State<SellerShell> {
  int _index = 0;
  StreamSubscription<bool>? _removalSub;
  bool _handlingRemoval = false;

  @override
  void initState() {
    super.initState();
    // Owner сатушыны шығарды (тікелей «Удалить» немесе шығу сұранысын
    // мақұлдау арқылы) — ағымдағы сессияда бұл реактивті емес (тек келесі
    // кіруде жаңарады), сондықтан осында тыңдап, мәжбүрлі логаут жасаймыз.
    _removalSub = FirestoreService().watchOwnRemoval().listen((removed) {
      if (removed && !_handlingRemoval) {
        _handlingRemoval = true;
        _handleRemoved();
      }
    });
  }

  Future<void> _handleRemoved() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(tr('Вы удалены из магазина', 'Сіз дүкеннен шығарылдыңыз'),
            style: manrope(16, FontWeight.w800, color: cInk)),
        content: Text(
            tr('Владелец подтвердил ваш выход из магазина. Сейчас вы будете выведены из аккаунта.',
                'Дүкен иесі сіздің шығуыңызды растады. Қазір аккаунттан шығасыз.'),
            style: manrope(13.5, FontWeight.w500, color: cInk2, height: 1.4)),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
                backgroundColor: cGreenFill, foregroundColor: Colors.white),
            child: Text(tr('Понятно', 'Түсінікті')),
          ),
        ],
      ),
    );
    await AuthService().signOut();
  }

  @override
  void dispose() {
    _removalSub?.cancel();
    super.dispose();
  }

  static const List<_TabDef> _tabs = [
    _TabDef(Icons.inventory_2_outlined, Icons.inventory_2_rounded, 'Склад',
        kind: QIconKind.box),
    _TabDef(Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'История',
        kind: QIconKind.ledger),
    _TabDef(Icons.language_outlined, Icons.language_rounded, 'Онлайн',
        kind: QIconKind.store),
    _TabDef(Icons.person_outline_rounded, Icons.person_rounded, 'Профиль',
        kind: QIconKind.tumar),
  ];

  static const List<Widget> _screens = [
    ProductsScreen(readOnly: true),
    SalesScreen(),
    SellerOnlineScreen(),
    ProfileScreen(),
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
                              if (i == 2)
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
  // badge қайта жазылып, жыпылықтамауы үшін.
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
