import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/qoima_design.dart';
import 'feature_flags.dart';

/// Пайдаланушының түнгі режим таңдауы (тек құрылғыда сақталады).
enum NightPref { system, light, dark }

/// Дизайн баптаулары: пайдаланушының түнгі режим таңдауы + superadmin
/// жалаушаларының (classic_design, night_mode) соңғы белгілі мәні.
///
/// Неге кэш: [FeatureFlags] серверден желі арқылы жүктеледі. Кэшсіз бірінші
/// кадр әдепкі дизайнмен ашылып, жүктелген соң басқа дизайнға «секірер» еді
/// (әрі MaterialApp қайта құрылып, навигация басына оралар еді).
class DesignPrefs extends ChangeNotifier {
  DesignPrefs._();
  static final DesignPrefs instance = DesignPrefs._();

  static const _kNight = 'night_pref_v1';
  static const _kClassic = 'design_cache_classic_v1';
  static const _kNightAllowed = 'design_cache_night_allowed_v1';

  NightPref _night = NightPref.system;
  bool _cachedClassic = false;
  bool _cachedNightAllowed = false;

  // Тек ВЕБ алдын ала қарау (?preview=classic|night) — жадта, сақталмайды.
  bool? _previewClassic;
  bool? _previewNight;

  NightPref get night => _night;

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final v = p.getString(_kNight);
      _night = NightPref.values
          .firstWhere((e) => e.name == v, orElse: () => NightPref.system);
      _cachedClassic = p.getBool(_kClassic) ?? false;
      _cachedNightAllowed = p.getBool(_kNightAllowed) ?? false;
    } catch (e) {
      debugPrint('DesignPrefs.load: $e');
    }
  }

  /// Тек веб: `?preview=classic`, `?preview=night`. Мобильде ештеңе істемейді.
  void applyWebPreview(String? preview) {
    if (!kIsWeb || preview == null) return;
    if (preview.contains('classic')) _previewClassic = true;
    if (preview.contains('night')) _previewNight = true;
  }

  Future<void> setNight(NightPref v) async {
    if (v == _night) return;
    _night = v;
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kNight, v.name);
    } catch (_) {}
  }

  /// Дизайн 2.0 (изумруд + өрнек) өшірілген: әрқашан ескі дизайн.
  /// Қайта қосу керек болса — `=> _serverClassic` деп ауыстыру.
  bool get classic => true;

  /// Жалауша серверден жүктелсе — соны, әйтпесе кэшті береді.
  // ignore: unused_element
  bool get _serverClassic {
    if (_previewClassic != null) return _previewClassic!;
    final ff = FeatureFlags.instance;
    if (!ff.isLoaded) return _cachedClassic;
    final v = ff.isOn(FeatureFlags.classicDesign);
    if (v != _cachedClassic) {
      _cachedClassic = v;
      unawaited(_save(_kClassic, v));
    }
    return v;
  }

  bool get nightAllowed {
    if (_previewNight != null) return _previewNight!;
    final ff = FeatureFlags.instance;
    if (!ff.isLoaded) return _cachedNightAllowed;
    final v = ff.isOn(FeatureFlags.nightMode);
    if (v != _cachedNightAllowed) {
      _cachedNightAllowed = v;
      unawaited(_save(_kNightAllowed, v));
    }
    return v;
  }

  Future<void> _save(String k, bool v) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(k, v);
    } catch (_) {}
  }
}

/// Жалаушалар + пайдаланушы таңдауы + жүйенің жарық/қараңғы режимі →
/// ағымдағы палитра. Тек өзгеріс болғанда [QTheme.apply] шақырады.
/// true — палитра ауысты (MaterialApp revision арқылы қайта құрылады).
bool syncDesign({required Brightness platform}) {
  final prefs = DesignPrefs.instance;
  final design = prefs.classic ? QDesign.classic : QDesign.emerald;
  final night = prefs._previewNight == true ||
      (prefs.nightAllowed &&
          (prefs.night == NightPref.dark ||
              (prefs.night == NightPref.system &&
                  platform == Brightness.dark)));
  if (design == QTheme.design && night == QTheme.night) return false;
  QTheme.apply(design: design, night: night);
  return true;
}
