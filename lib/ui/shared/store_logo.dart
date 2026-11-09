import 'package:flutter/material.dart';

import '../../theme/qoima_design.dart';

/// Дүкен логотипі. Логотип жоқ, жүктелмеген не қате болса — атауының бас
/// әрпі (тұрақты түспен). Ешқашан бос орын/қызыл қате көрсетпейді.
class StoreLogo extends StatelessWidget {
  final String name;
  final String logoUrl;
  final double size;

  /// Жаңа дизайнда алтын жиек (QTheme.isV2).
  final bool ring;
  const StoreLogo({
    super.key,
    required this.name,
    required this.logoUrl,
    this.size = 36,
    this.ring = true,
  });

  static const _tones = [
    Color(0xFFB5502F),
    Color(0xFF2D5BA8),
    Color(0xFF0F6A49),
    Color(0xFF7A3E8F),
    Color(0xFF8A6410),
    Color(0xFF1B7FB0),
  ];

  String get _initial {
    final t = name.trim();
    return t.isEmpty ? '?' : t.characters.first.toUpperCase();
  }

  Color get _tone => _tones[name.trim().hashCode.abs() % _tones.length];

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.3);
    final fallback = Container(
      color: _tone,
      alignment: Alignment.center,
      child: Text(_initial,
          style: manrope(size * 0.42, FontWeight.w800, color: Colors.white)),
    );
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(ring && QTheme.isV2 ? 1.5 : 0),
      decoration: BoxDecoration(
        color: ring && QTheme.isV2 ? cGold : Colors.transparent,
        borderRadius: radius,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.27),
        child: logoUrl.trim().isEmpty
            ? fallback
            : ColoredBox(
                color: cSurface,
                child: Image.network(
                  logoUrl,
                  fit: BoxFit.cover,
                  // Жадты үнемдеу: тек көрсетілетін өлшемде декодтаймыз.
                  cacheWidth: (size * dpr).round(),
                  errorBuilder: (_, __, ___) => fallback,
                  loadingBuilder: (_, child, progress) =>
                      progress == null ? child : fallback,
                ),
              ),
      ),
    );
  }
}
