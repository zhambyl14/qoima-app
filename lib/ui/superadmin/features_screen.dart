import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/error_text.dart';
import '../../core/feature_flags.dart';
import '../../core/lang.dart';
import '../../theme/qoima_design.dart';

/// Superadmin: дизайн нұсқасы, түнгі режим және функцияларды қосу/өшіру.
/// Өзгеріс барлық пайдаланушыға келесі ашылғанда (не қосымшаға оралғанда)
/// қолданылады.
class FeaturesScreen extends StatefulWidget {
  const FeaturesScreen({super.key});

  @override
  State<FeaturesScreen> createState() => _FeaturesScreenState();
}

class _FeaturesScreenState extends State<FeaturesScreen> {
  final Set<AppFeature> _saving = {};

  @override
  void initState() {
    super.initState();
    FeatureFlags.instance.refresh();
  }

  Future<void> _toggle(AppFeature f, bool value) async {
    if (f == AppFeature.designV2) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(value
              ? tr('Включить новый дизайн?', 'Жаңа дизайнды қосу керек пе?')
              : tr('Вернуть старый дизайн?', 'Ескі дизайнды қайтару керек пе?')),
          content: Text(tr(
              'Изменение увидят все пользователи при следующем открытии приложения.',
              'Өзгерісті барлық пайдаланушы қосымшаны келесі ашқанда көреді.')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(tr('Отмена', 'Бас тарту'))),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(tr('Да', 'Иә'))),
          ],
        ),
      );
      if (ok != true) return;
    }
    if (!mounted) return;
    setState(() => _saving.add(f));
    try {
      await FeatureFlags.instance.set(f, value);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(friendlyError(e)),
      ));
    } finally {
      if (mounted) setState(() => _saving.remove(f));
    }
  }

  @override
  Widget build(BuildContext context) {
    final flags = context.watch<FeatureFlags>();
    return Scaffold(
      backgroundColor: cBg,
      body: Column(children: [
        QGradientHeader(
          title: tr('Функции', 'Функциялар'),
          subtitle: tr('Дизайн и новые возможности', 'Дизайн және жаңа мүмкіндіктер'),
          showBack: true,
          compact: true,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              _Section(tr('Дизайн', 'Дизайн')),
              _FlagTile(
                icon: Icons.palette_outlined,
                title: tr('Новый дизайн 2.0', 'Жаңа дизайн 2.0'),
                subtitle: tr(
                    'Выключите, чтобы вернуть всем старый дизайн',
                    'Өшірсеңіз, барлығына ескі дизайн қайтады'),
                value: flags.isOn(AppFeature.designV2),
                saving: _saving.contains(AppFeature.designV2),
                onChanged: (v) => _toggle(AppFeature.designV2, v),
              ),
              _FlagTile(
                icon: Icons.dark_mode_outlined,
                title: tr('Ночной режим', 'Түнгі режим'),
                subtitle: tr(
                    'Пользователи смогут выбрать тёмную тему в профиле',
                    'Пайдаланушы профильде қараңғы тақырыпты таңдай алады'),
                value: flags.isOn(AppFeature.nightMode),
                saving: _saving.contains(AppFeature.nightMode),
                onChanged: (v) => _toggle(AppFeature.nightMode, v),
              ),
              const SizedBox(height: 18),
              _Section(tr('Возможности', 'Мүмкіндіктер')),
              _FlagTile(
                icon: Icons.inventory_2_outlined,
                title: tr('Живой склад', 'Тірі қойма'),
                subtitle: tr(
                    'На карточке товара: «осталось 3 шт.»',
                    'Тауар карточкасында: «3 дана қалды»'),
                value: flags.isOn(AppFeature.liveStock),
                saving: _saving.contains(AppFeature.liveStock),
                onChanged: (v) => _toggle(AppFeature.liveStock, v),
              ),
              const SizedBox(height: 18),
              _Section(tr('Следующий этап', 'Келесі кезең')),
              for (final s in _upcoming) _UpcomingTile(s.$1, s.$2),
              const SizedBox(height: 10),
              Text(
                tr('Эти функции появятся здесь, когда будут готовы и проверены.',
                    'Бұл функциялар дайын әрі тексерілген соң осында пайда болады.'),
                style: manrope(12, FontWeight.w500, color: cInk3),
              ),
            ],
          ),
        ),
      ]),
    );
  }

  List<(IconData, String)> get _upcoming => [
        (Icons.auto_stories_outlined, tr('Сторис магазинов', 'Дүкен сторис')),
        (Icons.photo_camera_outlined, tr('Поиск по фото', 'Суретпен іздеу')),
        (Icons.straighten_rounded, tr('Мой размер', 'Менің өлшемім')),
        (Icons.timer_outlined, tr('Отложить на 30 мин', 'Ұстап қою · 30 мин')),
        (Icons.radio_button_checked, tr('Трекер «Шанырак»', 'Шаңырақ трекер')),
        (Icons.workspace_premium_outlined, tr('Уровни «Тумар»', 'Тұмар деңгейлері')),
        (Icons.qr_code_scanner_rounded, tr('Сканер-касса', 'Сканер-касса')),
        (Icons.wb_sunny_outlined, tr('Утренний брифинг', 'Таңғы брифинг')),
        (Icons.add_a_photo_outlined, tr('Товар по фото', 'Фотодан тауар')),
        (Icons.apps_rounded, tr('Иконки приложения', 'Қосымша иконкалары')),
      ];
}

class _Section extends StatelessWidget {
  final String text;
  const _Section(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(text.toUpperCase(),
            style: manrope(11.5, FontWeight.w800,
                color: cInk3, letterSpacing: 0.6)),
      );
}

class _FlagTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final bool saving;
  final ValueChanged<bool> onChanged;
  const _FlagTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.saving,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        decoration: BoxDecoration(
          color: cSurface,
          borderRadius: BorderRadius.circular(kR16),
          border: Border.all(color: cLine),
        ),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: cGreenTint,
              borderRadius: BorderRadius.circular(kR12),
            ),
            child: Icon(icon, color: cGreenDeep, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: manrope(14.5, FontWeight.w700, color: cInk)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: manrope(12, FontWeight.w500, color: cInk2)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 52,
            child: saving
                ? const Center(
                    child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2)))
                : Switch(value: value, onChanged: onChanged),
          ),
        ]),
      );
}

class _UpcomingTile extends StatelessWidget {
  final IconData icon;
  final String title;
  const _UpcomingTile(this.icon, this.title);

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: cLine2,
          borderRadius: BorderRadius.circular(kR14),
        ),
        child: Row(children: [
          Icon(icon, color: cInk3, size: 19),
          const SizedBox(width: 12),
          Expanded(
            child: Text(title,
                style: manrope(13.5, FontWeight.w600, color: cInk2)),
          ),
          Text(tr('скоро', 'жақында'),
              style: manrope(11.5, FontWeight.w700, color: cInk3)),
        ]),
      );
}
