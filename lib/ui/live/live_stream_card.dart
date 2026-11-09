import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models/live_models.dart';
import '../../theme/qoima_design.dart';
import '../shared/store_logo.dart';
import 'live_navigation.dart';
import 'live_widgets.dart';

/// Бір эфир карточкасы (басты бет қатары мен «Барлық эфирлер» торы).
/// [width] null болса — берілген орынды толтырады (тор).
///
/// Видео үстіндегі элементтер ТАҚЫРЫПҚА ТӘУЕЛСІЗ (ақ мәтін + қараңғы
/// градиент): мұқаба кез келген түсті сурет болуы мүмкін, түнгі режимде де
/// мәтін оқылуы керек.
class LiveStreamCard extends StatelessWidget {
  final LiveSession session;
  final String storeName;
  final String fallbackImage; // эфир мұқабасы жоқта — дүкен логотипі
  final double? width;
  const LiveStreamCard({
    super.key,
    required this.session,
    required this.storeName,
    this.fallbackImage = '',
    this.width = 140,
  });

  @override
  Widget build(BuildContext context) {
    final img = session.coverUrl.isNotEmpty ? session.coverUrl : fallbackImage;
    final v2 = QTheme.isV2;
    final radius = BorderRadius.circular(v2 ? kR20 : kR16);
    return Semantics(
      button: true,
      label: '$storeName: ${session.title}',
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          openLiveSession(context, session.id);
        },
        child: Container(
          width: width,
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: kGrad,
            boxShadow: kShadowSm,
            // Жаңа дизайн: жұқа алтын жиек — эфир карточкасын басқа
            // карточкалардан ерекшелейді.
            border: v2
                ? Border.all(color: cGold.withValues(alpha: 0.45), width: 1)
                : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(fit: StackFit.expand, children: [
            if (img.isNotEmpty)
              Image.network(
                img,
                fit: BoxFit.cover,
                cacheWidth: 320,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            // Мәтін оқылсын деп үсті мен асты қараңғы.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x59000000),
                    Color(0x00000000),
                    Color(0x00000000),
                    Color(0xCC000000),
                  ],
                  stops: [0, 0.3, 0.5, 1],
                ),
              ),
            ),
            Positioned(
              top: 8,
              left: 8,
              right: 8,
              child: Row(children: [
                const LiveBadge(compact: true),
                const Spacer(),
                _ViewerPill(count: session.viewerCount),
              ]),
            ),
            Positioned(
              left: 9,
              right: 9,
              bottom: 9,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    session.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: manrope(12.5, FontWeight.w800,
                        color: Colors.white, height: 1.2),
                  ),
                  const SizedBox(height: 6),
                  Row(children: [
                    StoreLogo(
                      name: storeName,
                      logoUrl: fallbackImage,
                      size: 18,
                      ring: false,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        storeName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: manrope(11, FontWeight.w700,
                            color: Colors.white.withValues(alpha: 0.9)),
                      ),
                    ),
                  ]),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Көрермендер саны — жартылай мөлдір «шыны» таблетка (кез келген мұқабада
/// оқылады).
class _ViewerPill extends StatelessWidget {
  final int count;
  const _ViewerPill({required this.count});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(kRPill),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.visibility_rounded, size: 12, color: Colors.white),
          const SizedBox(width: 3),
          Text('$count',
              style: manrope(11, FontWeight.w700, color: Colors.white)),
        ]),
      );
}
