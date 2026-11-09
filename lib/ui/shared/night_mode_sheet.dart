import '../../core/design_prefs.dart';
import '../../core/feature_flags.dart';
import 'package:flutter/material.dart';

import '../../core/lang.dart';
import '../../theme/qoima_design.dart';

/// Профильдегі «Тақырып» жолы: superadmin түнгі режимді қосқанда ғана
/// көрінеді. Provider-ге ТӘУЕЛДІ ЕМЕС (тікелей синглтондарды тыңдайды) —
/// экран қай жерде ашылса да құламайды.
class NightModeMenuGate extends StatelessWidget {
  final Widget Function(BuildContext context, String label) builder;
  const NightModeMenuGate({super.key, required this.builder});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable:
            Listenable.merge([FeatureFlags.instance, DesignPrefs.instance]),
        builder: (ctx, _) => FeatureFlags.instance.isOn(FeatureFlags.nightMode)
            ? builder(ctx, nightPrefLabel(DesignPrefs.instance.night))
            : const SizedBox.shrink(),
      );
}

/// Профильдегі «Тақырып» жолының мәні.
String nightPrefLabel(NightPref p) => switch (p) {
      NightPref.system => tr('Как в системе', 'Жүйеге сай'),
      NightPref.light => tr('Дневная', 'Күндізгі'),
      NightPref.dark => tr('Ночная', 'Түнгі'),
    };

/// Түнгі режим таңдауы. Таңдаған соң қосымша жаңа түстермен қайта салынады.
Future<void> showNightModeSheet(BuildContext context) async {
  final prefs = DesignPrefs.instance;
  final picked = await showModalBottomSheet<NightPref>(
    context: context,
    backgroundColor: cSurface,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: cLine, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 14),
            Text(tr('Тема', 'Тақырып'),
                style: manrope(17, FontWeight.w800, color: cInk)),
            const SizedBox(height: 10),
            for (final p in NightPref.values)
              _Option(
                icon: switch (p) {
                  NightPref.system => Icons.brightness_auto_outlined,
                  NightPref.light => Icons.light_mode_outlined,
                  NightPref.dark => Icons.dark_mode_outlined,
                },
                label: nightPrefLabel(p),
                selected: prefs.night == p,
                onTap: () => Navigator.pop(ctx, p),
              ),
          ],
        ),
      ),
    ),
  );
  if (picked != null) await prefs.setNight(picked);
}

class _Option extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Option({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Material(
          color: selected ? cGreenTint : cLine2,
          borderRadius: BorderRadius.circular(kR14),
          child: InkWell(
            borderRadius: BorderRadius.circular(kR14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(children: [
                Icon(icon, size: 20, color: selected ? cGreenDeep : cInk2),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(label,
                      style: manrope(14.5, FontWeight.w700,
                          color: selected ? cGreenDeep : cInk)),
                ),
                if (selected)
                  Icon(Icons.check_rounded, size: 20, color: cGreenDeep),
              ]),
            ),
          ),
        ),
      );
}
