import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import '../../theme/qoima_design.dart';

class ProductsSkeleton extends StatelessWidget {
  const ProductsSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Shimmer.fromColors(
        // Түнгі режимде бекітілген ашық түс қолданбасаңыз, қара фонда «ақ
        // жарқыл» пайда болады (баг: «ақ карточка» қараңғыда жарқырап тұрады).
        // Токенге негізделген мәнмен ауыстырамыз.
        baseColor: cSurface,
        highlightColor: cLine,
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
          itemCount: 6,
          itemBuilder: (_, __) => Container(
            margin: const EdgeInsets.only(bottom: 12),
            height: 96,
            decoration: BoxDecoration(
              color: cSurface,
              borderRadius: BorderRadius.circular(kR20),
            ),
          ),
        ),
      );
}

/// Grid of placeholder cards matching ClientHomeScreen's 2-column catalog.
/// Must be placed inside a widget with bounded constraints (e.g. Expanded).
class CatalogGridSkeleton extends StatelessWidget {
  const CatalogGridSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Shimmer.fromColors(
        baseColor: cSurface,
        highlightColor: cLine,
        child: GridView.builder(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 20),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            childAspectRatio: 0.68,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: 6,
          itemBuilder: (_, __) => Container(
            decoration: BoxDecoration(
              color: cSurface,
              borderRadius: BorderRadius.circular(kR20),
            ),
          ),
        ),
      );
}
