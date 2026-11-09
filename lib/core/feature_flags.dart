import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/qoima_design.dart';

/// Superadmin қосып-өшіретін функциялар (supabase: public.app_features, 0068).
/// Кестеде жоқ кілт [defaultOn] мәнін алады. Жаңа кілт қосқанда миграцияның
/// seed тізіміне де қосыңыз.
enum AppFeature {
  designV2('design_v2', true),
  nightMode('night_mode', false),
  liveStock('live_stock', false);

  const AppFeature(this.key, this.defaultOn);
  final String key;
  final bool defaultOn;
}

/// Жалаушалар: алдымен құрылғыдағы кэштен (бірінші кадр дұрыс дизайнмен
/// ашылсын), содан кейін серверден жаңартылады. Желі/кесте қатесі қосымшаны
/// ешқашан тоқтатпайды — соңғы белгілі не әдепкі мән қалады.
class FeatureFlags extends ChangeNotifier {
  FeatureFlags._();
  static final FeatureFlags instance = FeatureFlags._();

  static const _cacheKey = 'feature_flags_v1';
  final Map<String, bool> _values = {};
  final Map<String, bool> _overrides = {};
  bool _loadedFromServer = false;

  bool isOn(AppFeature f) => _overrides[f.key] ?? _values[f.key] ?? f.defaultOn;

  /// Тек ВЕБ алдын ала қарау үшін (?preview=night | classic): жадта ғана,
  /// ештеңе сақталмайды, серверге жазылмайды. Мобильді қосымшада шақырылмайды.
  void applyWebPreview(String? preview) {
    if (!kIsWeb || preview == null) return;
    if (preview.contains('classic')) _overrides[AppFeature.designV2.key] = false;
    if (preview.contains('night')) {
      _overrides[AppFeature.nightMode.key] = true;
      DesignPrefs.instance._night = NightPref.dark;
    }
    if (preview.contains('stock')) _overrides[AppFeature.liveStock.key] = true;
  }
  bool get loadedFromServer => _loadedFromServer;

  Future<void> loadCached() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null || raw.isEmpty) return;
      final m = jsonDecode(raw);
      if (m is Map) {
        for (final e in m.entries) {
          if (e.value is bool) _values[e.key.toString()] = e.value as bool;
        }
      }
    } catch (e) {
      debugPrint('FeatureFlags.loadCached: $e');
    }
  }

  Future<void> _saveCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, jsonEncode(_values));
    } catch (_) {}
  }

  /// Серверден оқу. Сәтсіз болса — тыныш (кэш/әдепкі қалады).
  Future<void> refresh() async {
    try {
      final rows = await Supabase.instance.client
          .from('app_features')
          .select('key,enabled')
          .timeout(const Duration(seconds: 8));
      var changed = false;
      for (final r in rows) {
        final k = r['key'] as String?;
        final v = r['enabled'] as bool?;
        if (k == null || v == null) continue;
        if (_values[k] != v) {
          _values[k] = v;
          changed = true;
        }
      }
      _loadedFromServer = true;
      if (changed) {
        await _saveCache();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('FeatureFlags.refresh skipped: $e');
    }
  }

  /// Тек superadmin (RLS: app_features_write). Қате болса — лақтырады,
  /// экран пайдаланушыға көрсетеді; жергілікті мән өзгермейді.
  Future<void> set(AppFeature f, bool enabled) async {
    await Supabase.instance.client
        .from('app_features')
        .upsert({'key': f.key, 'enabled': enabled}).timeout(
            const Duration(seconds: 10));
    _values[f.key] = enabled;
    await _saveCache();
    notifyListeners();
  }
}

/// Пайдаланушының түнгі режим таңдауы (тек құрылғыда сақталады).
enum NightPref { system, light, dark }

class DesignPrefs extends ChangeNotifier {
  DesignPrefs._();
  static final DesignPrefs instance = DesignPrefs._();

  static const _key = 'night_pref_v1';
  NightPref _night = NightPref.system;
  NightPref get night => _night;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getString(_key);
      _night = NightPref.values.firstWhere((e) => e.name == v,
          orElse: () => NightPref.system);
    } catch (_) {}
  }

  Future<void> setNight(NightPref v) async {
    if (v == _night) return;
    _night = v;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, v.name);
    } catch (_) {}
  }
}

/// Жалаушалар + пайдаланушы таңдауы + жүйенің жарық/қараңғы режимі →
/// ағымдағы палитра. [QTheme.apply]-ды өзгеріс болғанда ғана шақырады.
/// true қайтарса — палитра ауысты (MaterialApp қайта құрылуы керек).
bool syncDesign({required Brightness platform}) {
  final flags = FeatureFlags.instance;
  final design =
      flags.isOn(AppFeature.designV2) ? QDesign.emerald : QDesign.classic;
  final pref = DesignPrefs.instance.night;
  final night = flags.isOn(AppFeature.nightMode) &&
      (pref == NightPref.dark ||
          (pref == NightPref.system && platform == Brightness.dark));
  if (design == QTheme.design && night == QTheme.night) return false;
  QTheme.apply(design: design, night: night);
  return true;
}
