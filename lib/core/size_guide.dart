import 'lang.dart';

/// Өлшем кестесі: дене өлшемі (см) → тауар өлшемі. Таза дерек пен функциялар
/// (UI жоқ; тесттеледі).
///
/// Мақсат — қайтаруды азайту: киім мен аяқ киімде қайтарудың басты себебі —
/// өлшемнің сәйкес келмеуі. Кестелер жалпы қабылданған ОРТАША мәндер; нақты
/// бренд бір өлшемге үлкен/кіші келуі мүмкін (парақта ескертіледі).

/// Кесте түрі — қай дене өлшемі сұралады.
enum SizeGuideKind {
  /// Аяқ киім: табан ұзындығы.
  shoes,

  /// Үстіңгі киім (футболка, күрте, көйлек): кеуде айналымы.
  tops,

  /// Шалбар: бел айналымы.
  pants,
}

class SizeGuideRow {
  final String size;

  /// Дене өлшемінің аралығы, см (екеуі де қоса).
  final double minCm;
  final double maxCm;

  /// Қосымша баған (ресейлік өлшем т.б.), көрсету үшін ғана.
  final String alt;

  const SizeGuideRow(this.size, this.minCm, this.maxCm, {this.alt = ''});

  String get rangeLabel => minCm == maxCm
      ? _trim(minCm)
      : '${_trim(minCm)}–${_trim(maxCm)}';
}

String _trim(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

class SizeGuide {
  final SizeGuideKind kind;
  final List<SizeGuideRow> rows;
  const SizeGuide(this.kind, this.rows);

  /// Өлшенетін шама: «Табан ұзындығы».
  String get measureLabel {
    switch (kind) {
      case SizeGuideKind.shoes:
        return tr('Длина стопы', 'Табан ұзындығы');
      case SizeGuideKind.tops:
        return tr('Обхват груди', 'Кеуде айналымы');
      case SizeGuideKind.pants:
        return tr('Обхват талии', 'Бел айналымы');
    }
  }

  /// Қалай өлшеу керек.
  String get howTo {
    switch (kind) {
      case SizeGuideKind.shoes:
        return tr(
            'Встаньте на лист бумаги, отметьте пятку и самый длинный палец. Измерьте расстояние между отметками. Мерьте вечером и обе ноги — берите большее значение.',
            'Қағазға тұрып, өкше мен ең ұзын саусақты белгілеңіз. Екі белгінің арасын өлшеңіз. Кешке, екі аяқты да өлшеп, үлкенін алыңыз.');
      case SizeGuideKind.tops:
        return tr(
            'Измерьте сантиметровой лентой по самым выступающим точкам груди, лента горизонтально, не туго.',
            'Сантиметр лентамен кеуденің ең шығыңқы жерінен өлшеңіз: лента көлденең, қатты тартпай.');
      case SizeGuideKind.pants:
        return tr(
            'Измерьте талию в самом узком месте, не втягивая живот.',
            'Белдің ең жіңішке жерін, ішті тартпай өлшеңіз.');
    }
  }

  /// Қосымша бағанның атауы (бос болса баған көрсетілмейді).
  String get altLabel => kind == SizeGuideKind.tops
      ? tr('Рос. размер', 'Ресей өлшемі')
      : '';

  /// Дене өлшемі бойынша ұсынылатын өлшем. Кестеден тыс болса — null.
  ///
  /// Аралықтар арасындағы «саңылауға» түссе (мыс. табан 24.2 см: 37 → 23.5,
  /// 38 → 24.5) — келесі ҮЛКЕН өлшем ұсынылады: тар аяқ киімнен гөрі сәл бос
  /// болғаны дұрыс.
  String? recommend(double cm) {
    if (!cm.isFinite || cm <= 0) return null;
    if (cm < rows.first.minCm - _tolerance || cm > rows.last.maxCm) return null;
    for (final r in rows) {
      if (cm <= r.maxCm) return r.size;
    }
    return null;
  }

  // Ең кіші өлшемнен сәл аз мән де сол өлшемге жатады (өлшеу қателігі).
  double get _tolerance => kind == SizeGuideKind.shoes ? 0.5 : 2;

  /// Енгізуге рұқсат етілген аралық (қате теруді ұстау үшін).
  (double, double) get inputRange {
    switch (kind) {
      case SizeGuideKind.shoes:
        return (15, 35);
      case SizeGuideKind.tops:
        return (60, 150);
      case SizeGuideKind.pants:
        return (50, 140);
    }
  }
}

const SizeGuide _shoes = SizeGuide(SizeGuideKind.shoes, [
  SizeGuideRow('35', 22.5, 22.5),
  SizeGuideRow('36', 23, 23),
  SizeGuideRow('37', 23.5, 23.5),
  SizeGuideRow('38', 24.5, 24.5),
  SizeGuideRow('39', 25, 25),
  SizeGuideRow('40', 25.5, 25.5),
  SizeGuideRow('41', 26.5, 26.5),
  SizeGuideRow('42', 27, 27),
  SizeGuideRow('43', 27.5, 27.5),
  SizeGuideRow('44', 28.5, 28.5),
  SizeGuideRow('45', 29, 29),
  SizeGuideRow('46', 29.5, 29.5),
]);

const SizeGuide _tops = SizeGuide(SizeGuideKind.tops, [
  SizeGuideRow('XS', 80, 86, alt: '42'),
  SizeGuideRow('S', 86, 92, alt: '44–46'),
  SizeGuideRow('M', 92, 98, alt: '46–48'),
  SizeGuideRow('L', 98, 104, alt: '48–50'),
  SizeGuideRow('XL', 104, 110, alt: '50–52'),
  SizeGuideRow('XXL', 110, 116, alt: '52–54'),
]);

const SizeGuide _pants = SizeGuide(SizeGuideKind.pants, [
  SizeGuideRow('28', 70, 73),
  SizeGuideRow('30', 74, 78),
  SizeGuideRow('32', 79, 83),
  SizeGuideRow('34', 84, 88),
  SizeGuideRow('36', 89, 93),
  SizeGuideRow('38', 94, 98),
]);

/// Категорияның өлшем кестесі (жоқ болса null — мыс. аксессуар, техника).
SizeGuide? sizeGuideFor(String categoryKey) {
  switch (categoryKey) {
    case 'shoes':
      return _shoes;
    case 'tshirt':
    case 'outer':
    case 'dress':
    case 'sport':
      return _tops;
    case 'pants':
      return _pants;
  }
  return null;
}

/// Кесте осы тауарға қолданыла ма: тауардың кем дегенде бір өлшемі кестеде
/// болуы керек (мыс. дүкен аяқ киімді «S/M/L» деп енгізсе — кесте жасырылады).
bool sizeGuideApplies(SizeGuide guide, Iterable<String> productSizes) {
  final known = {for (final r in guide.rows) r.size};
  return productSizes.any(known.contains);
}

/// Сақтау кілті (shared_preferences): клиенттің өз өлшемі, см.
String sizeGuidePrefKey(SizeGuideKind kind) => 'my_size_cm_${kind.name}';
