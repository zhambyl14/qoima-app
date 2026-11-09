import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show SystemUiOverlayStyle, HapticFeedback;
import 'package:google_fonts/google_fonts.dart';

// ═════════════════════════════════════════════════════════════════════════════
// ҚОЙМА · ДИЗАЙН ЖҮЙЕСІ
// Бүкіл қосымшаның түсі, көлеңкесі, қарпі мен негізгі виджеттері ОСЫ файлда.
// Мұндағы бір токенді өзгерту — барлық экранға бірдей әсер етеді.
// ═════════════════════════════════════════════════════════════════════════════

// ── Палитра ───────────────────────────────────────────────────────────────────
// Түстер ЕНДІ const ЕМЕС: дизайн нұсқасы (ескі/жаңа) мен түнгі режим қосымша
// жұмыс істеп тұрғанда ауысады. Токен атаулары бұрынғыдай (cGreen, cInk, ...),
// бірақ олар ағымдағы [QTheme.p] палитрасынан оқитын геттерлер. Ауысқанда
// QoimaApp бүкіл ағашты қайта құрады (MaterialApp key), сондықтан әр виджет
// жаңа түсті алады.
//
// МАҢЫЗДЫ: жаңа экран жазғанда фонға `Colors.white` емес `cSurface`,
// мәтінге `Colors.black` емес `cInk` қолданыңыз — әйтпесе түнгі режимде
// ақ карточка/көрінбейтін мәтін шығады. test/palette_contrast_test.dart әр
// палитрадағы мәтін/фон жұбының контрастын тексереді.

/// Дизайн нұсқасы — superadmin таңдайды (app_features.design_v2).
enum QDesign { classic, emerald }

class QPalette {
  final bool isDark;

  /// Жаңа бағыттың белгілері (алтын өрнек, қою төменгі панель т.б.).
  final bool v2;
  final Color green, greenDeep, greenBright, greenTint, greenTint2, gold;

  /// Қою панель (хедер, төменгі әрекет жолағы) — екі режимде де қою,
  /// үстіндегі мәтін [onPanel] (ақ).
  final Color panel, onPanel;

  /// Басты әрекет түймесінің негізгі түсі (үстінде ақ мәтін).
  final Color cta;

  /// Үстінде АҚ мәтін тұратын жасыл/қою толтыру — түнгі режимде де қою
  /// болып қалады (cGreen/cInk түнде ашық түске айналады).
  final Color greenFill, inkFill;
  final Color ink, ink2, ink3, line, line2, bg, surface;
  final Color amber, amberTint, amberInk;
  final Color red, redTint, redInk;
  final Color blue, blueTint, blueInk;
  final Color purple, purpleTint, purpleInk;
  final List<Color> grad;
  final List<double> gradStops;
  final List<Color> gradBtn, gradCta;

  /// Көлеңке реңі (түнгі режимде қарарақ).
  final Color shadow;

  const QPalette({
    required this.isDark,
    required this.v2,
    required this.green,
    required this.greenDeep,
    required this.greenBright,
    required this.greenTint,
    required this.greenTint2,
    required this.gold,
    required this.panel,
    required this.onPanel,
    required this.cta,
    required this.greenFill,
    required this.inkFill,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.line,
    required this.line2,
    required this.bg,
    required this.surface,
    required this.amber,
    required this.amberTint,
    required this.amberInk,
    required this.red,
    required this.redTint,
    required this.redInk,
    required this.blue,
    required this.blueTint,
    required this.blueInk,
    required this.purple,
    required this.purpleTint,
    required this.purpleInk,
    required this.grad,
    required this.gradStops,
    required this.gradBtn,
    required this.gradCta,
    required this.shadow,
  });

  // ── Ескі дизайн (1.0) — өзгеріссіз, кері қайту үшін ──────────────────────
  static const classic = QPalette(
    isDark: false,
    v2: false,
    green: Color(0xFF00A862),
    greenDeep: Color(0xFF00713F),
    greenBright: Color(0xFF16D888),
    greenTint: Color(0xFFE9FBF2),
    greenTint2: Color(0xFFD3F4E3),
    gold: Color(0xFFE7B66B),
    panel: Color(0xFF00713F),
    onPanel: Color(0xFFFFFFFF),
    cta: Color(0xFF00814B),
    greenFill: Color(0xFF00A862),
    inkFill: Color(0xFF0B1512),
    ink: Color(0xFF0B1512),
    ink2: Color(0xFF4A5F57),
    ink3: Color(0xFF7C8F87),
    line: Color(0xFFE9EFEC),
    line2: Color(0xFFF3F7F5),
    bg: Color(0xFFF4F7F6),
    surface: Color(0xFFFFFFFF),
    amber: Color(0xFFFFA51F),
    amberTint: Color(0xFFFFF4DE),
    amberInk: Color(0xFF8F6103),
    red: Color(0xFFF23B4F),
    redTint: Color(0xFFFFEBEE),
    redInk: Color(0xFFC01B31),
    blue: Color(0xFF2F7DF6),
    blueTint: Color(0xFFE8F1FF),
    blueInk: Color(0xFF1558CE),
    purple: Color(0xFF7C5CFC),
    purpleTint: Color(0xFFEFEAFF),
    purpleInk: Color(0xFF5638D6),
    // Оң жақ шеті #16CC80 еді — ақ мәтін контрасты 2.0 (оқылмайтын).
    grad: [Color(0xFF00693C), Color(0xFF00A862), Color(0xFF0FA868)],
    gradStops: [0.0, 0.52, 1.0],
    gradBtn: [Color(0xFF00B96A), Color(0xFF00814B)],
    gradCta: [Color(0xFF00B96A), Color(0xFF00814B)],
    shadow: Color(0xFF0B1512),
  );

  // ── Жаңа дизайн (2.0): изумруд + алтын өрнек ─────────────────────────────
  static const emerald = QPalette(
    isDark: false,
    v2: true,
    green: Color(0xFF0F7A52),
    greenDeep: Color(0xFF08382A),
    greenBright: Color(0xFF1FA672),
    greenTint: Color(0xFFE3F3E9),
    greenTint2: Color(0xFFCBE8D6),
    gold: Color(0xFFE7B66B),
    panel: Color(0xFF08382A),
    onPanel: Color(0xFFFFFFFF),
    cta: Color(0xFF128357),
    greenFill: Color(0xFF0F7A52),
    inkFill: Color(0xFF0B1512),
    ink: Color(0xFF0B1512),
    ink2: Color(0xFF45594F),
    ink3: Color(0xFF6E8279),
    line: Color(0xFFD5E8DC),
    line2: Color(0xFFEAF4EE),
    bg: Color(0xFFEDF6F0),
    surface: Color(0xFFFFFFFF),
    amber: Color(0xFFFFA51F),
    amberTint: Color(0xFFFFF4DE),
    amberInk: Color(0xFF8A5C00),
    red: Color(0xFFF23B4F),
    redTint: Color(0xFFFFEBEE),
    redInk: Color(0xFFBA1830),
    blue: Color(0xFF2F7DF6),
    blueTint: Color(0xFFE8F1FF),
    blueInk: Color(0xFF1553C4),
    purple: Color(0xFF7C5CFC),
    purpleTint: Color(0xFFEFEAFF),
    purpleInk: Color(0xFF5435D0),
    grad: [Color(0xFF062B20), Color(0xFF0A4631), Color(0xFF0F6A49)],
    gradStops: [0.0, 0.55, 1.0],
    gradBtn: [Color(0xFF12895D), Color(0xFF08382A)],
    gradCta: [Color(0xFF1FA672), Color(0xFF0F7A50)],
    shadow: Color(0xFF08382A),
  );

  // ── Түнгі режим (жаңа дизайн негізінде) ─────────────────────────────────
  static const emeraldNight = QPalette(
    isDark: true,
    v2: true,
    green: Color(0xFF3CCB93),
    greenDeep: Color(0xFFA6EBC8),
    greenBright: Color(0xFF3CCB93),
    greenTint: Color(0xFF15362A),
    greenTint2: Color(0xFF1E4636),
    gold: Color(0xFFE7B66B),
    panel: Color(0xFF0E3326),
    onPanel: Color(0xFFFFFFFF),
    cta: Color(0xFF128357),
    greenFill: Color(0xFF128357),
    inkFill: Color(0xFF2A3F37),
    ink: Color(0xFFE8F2EC),
    ink2: Color(0xFFB1C6BB),
    ink3: Color(0xFF8AA196),
    line: Color(0xFF243A32),
    line2: Color(0xFF182B24),
    bg: Color(0xFF0A1613),
    surface: Color(0xFF13231E),
    amber: Color(0xFFFFB13D),
    amberTint: Color(0xFF3A2C10),
    amberInk: Color(0xFFF5C979),
    red: Color(0xFFFF5A6B),
    redTint: Color(0xFF3D161B),
    redInk: Color(0xFFFF9AA5),
    blue: Color(0xFF5B9BFF),
    blueTint: Color(0xFF14284A),
    blueInk: Color(0xFF9CC0FF),
    purple: Color(0xFF9B82FF),
    purpleTint: Color(0xFF2A2150),
    purpleInk: Color(0xFFC3B3FF),
    grad: [Color(0xFF05211A), Color(0xFF0A3A2A), Color(0xFF0E5A3F)],
    gradStops: [0.0, 0.55, 1.0],
    gradBtn: [Color(0xFF12895D), Color(0xFF0B4A36)],
    gradCta: [Color(0xFF1FA672), Color(0xFF0F7A50)],
    shadow: Color(0xFF000000),
  );

  // ── Түнгі режим (ескі дизайн негізінде) ─────────────────────────────────
  static const classicNight = QPalette(
    isDark: true,
    v2: false,
    green: Color(0xFF2ED18A),
    greenDeep: Color(0xFF9DEBC4),
    greenBright: Color(0xFF16D888),
    greenTint: Color(0xFF123A28),
    greenTint2: Color(0xFF1A4A34),
    gold: Color(0xFFE7B66B),
    panel: Color(0xFF00512D),
    onPanel: Color(0xFFFFFFFF),
    cta: Color(0xFF00814B),
    greenFill: Color(0xFF00814B),
    inkFill: Color(0xFF2A3F37),
    ink: Color(0xFFE9F1ED),
    ink2: Color(0xFFB2C4BB),
    ink3: Color(0xFF8C9F96),
    line: Color(0xFF26372F),
    line2: Color(0xFF1A2822),
    bg: Color(0xFF0C1411),
    surface: Color(0xFF15211C),
    amber: Color(0xFFFFB13D),
    amberTint: Color(0xFF3A2C10),
    amberInk: Color(0xFFF5C979),
    red: Color(0xFFFF5A6B),
    redTint: Color(0xFF3D161B),
    redInk: Color(0xFFFF9AA5),
    blue: Color(0xFF5B9BFF),
    blueTint: Color(0xFF14284A),
    blueInk: Color(0xFF9CC0FF),
    purple: Color(0xFF9B82FF),
    purpleTint: Color(0xFF2A2150),
    purpleInk: Color(0xFFC3B3FF),
    grad: [Color(0xFF004A2B), Color(0xFF00703F), Color(0xFF0E9A60)],
    gradStops: [0.0, 0.52, 1.0],
    gradBtn: [Color(0xFF00A862), Color(0xFF00713F)],
    gradCta: [Color(0xFF00B96A), Color(0xFF00814B)],
    shadow: Color(0xFF000000),
  );

  static QPalette of(QDesign design, {required bool night}) {
    if (design == QDesign.classic) return night ? classicNight : classic;
    return night ? emeraldNight : emerald;
  }
}

/// Ағымдағы дизайн күйі. [apply] шақырылған соң QoimaApp қайта құрылуы керек
/// (ол [QTheme.revision]-ді MaterialApp key-іне қосады).
class QTheme {
  QTheme._();
  static QDesign design = QDesign.emerald;
  static bool night = false;
  static QPalette p = QPalette.emerald;
  static int revision = 0;

  static bool get isV2 => p.v2;
  static bool get isDark => p.isDark;

  static void apply({required QDesign design, required bool night}) {
    QTheme.design = design;
    QTheme.night = night;
    p = QPalette.of(design, night: night);
    revision++;
  }
}

Color get cGreen => QTheme.p.green; // бренд түсі (иконка/акцент/мәтін)
Color get cGreenDeep => QTheme.p.greenDeep; // жасыл төсеніштегі мәтін
Color get cGreenBright => QTheme.p.greenBright; // жарқын акцент
Color get cGreenTint => QTheme.p.greenTint; // ашық жасыл төсеніш
Color get cGreenTint2 => QTheme.p.greenTint2; // тереңірек төсеніш/жиек
Color get cGold => QTheme.p.gold; // ою-өрнек
Color get cPanel => QTheme.p.panel; // қою панель (екі режимде де қою)
Color get cOnPanel => QTheme.p.onPanel; // қою панельдегі мәтін
Color get cCta => QTheme.p.cta; // басты түйме
Color get cGreenFill => QTheme.p.greenFill; // ақ мәтін астындағы жасыл фон
Color get cInkFill => QTheme.p.inkFill; // ақ мәтін астындағы қою фон

Color get cInk => QTheme.p.ink; // басты мәтін
Color get cInk2 => QTheme.p.ink2; // қосалқы мәтін (AA)
Color get cInk3 => QTheme.p.ink3; // белгі, иконка, hint
Color get cLine => QTheme.p.line; // жиек
Color get cLine2 => QTheme.p.line2; // ең жеңіл төсеніш
Color get cBg => QTheme.p.bg; // экран фоны
Color get cSurface => QTheme.p.surface; // карточка/парақ фоны

Color get cAmber => QTheme.p.amber;
Color get cAmberTint => QTheme.p.amberTint;
Color get cAmberInk => QTheme.p.amberInk;
Color get cRed => QTheme.p.red;
Color get cRedTint => QTheme.p.redTint;
Color get cRedInk => QTheme.p.redInk;
Color get cBlue => QTheme.p.blue;
Color get cBlueTint => QTheme.p.blueTint;
Color get cBlueInk => QTheme.p.blueInk;
Color get cPurple => QTheme.p.purple;
Color get cPurpleTint => QTheme.p.purpleTint;
Color get cPurpleInk => QTheme.p.purpleInk;

// ── Radius scale ──────────────────────────────────────────────────────────────
const double kR8 = 8;
const double kR12 = 12;
const double kR14 = 14;
const double kR16 = 16;
const double kR20 = 20;
const double kR24 = 24;
const double kRPill = 999;

// ── Gradients ─────────────────────────────────────────────────────────────────
/// Хедер градиенті.
LinearGradient get kGrad => LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: QTheme.p.grad,
      stops: QTheme.p.gradStops,
    );

/// Жасыл түйме/чип (ақ мәтінмен).
LinearGradient get kGradBtn => LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: QTheme.p.gradBtn,
    );

/// Басты әрекет түймесі (ақ мәтінмен).
LinearGradient get kGradCta => LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: QTheme.p.gradCta,
    );

/// Қауіпті әрекет батырмасы (өшіру/бас тарту).
const kGradDanger = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFFFF5A6B), Color(0xFFDE2038)],
);

// ── Shadows ───────────────────────────────────────────────────────────────────
// Екі қабатты: жақын «контакт» көлеңкесі + алыс жұмсақ «ортаң» көлеңкесі.
Color _sh(double a) => QTheme.p.shadow.withValues(alpha: QTheme.isDark ? a * 3 : a);

List<BoxShadow> get kShadowXs => [
      BoxShadow(color: _sh(0.04), blurRadius: 2, offset: const Offset(0, 1)),
    ];
List<BoxShadow> get kShadowSm => [
      BoxShadow(color: _sh(0.04), blurRadius: 3, offset: const Offset(0, 1)),
      BoxShadow(color: _sh(0.05), blurRadius: 12, offset: const Offset(0, 4)),
    ];
List<BoxShadow> get kShadowMd => [
      BoxShadow(color: _sh(0.05), blurRadius: 4, offset: const Offset(0, 2)),
      BoxShadow(color: _sh(0.08), blurRadius: 24, offset: const Offset(0, 10)),
    ];
List<BoxShadow> get kShadowLg => [
      BoxShadow(color: _sh(0.06), blurRadius: 8, offset: const Offset(0, 4)),
      BoxShadow(color: _sh(0.10), blurRadius: 40, offset: const Offset(0, 20)),
    ];

/// Түрлі-түсті «шуақ» — басты батырма мен жасыл беттердің астында.
List<BoxShadow> get kShadowGreen => [
      BoxShadow(
          color: QTheme.p.cta.withValues(alpha: 0.28),
          blurRadius: 22,
          offset: const Offset(0, 9)),
      BoxShadow(color: _sh(0.08), blurRadius: 3, offset: const Offset(0, 1)),
    ];
List<BoxShadow> get kShadowRed => [
      const BoxShadow(
          color: Color(0x40F23B4F), blurRadius: 22, offset: Offset(0, 9)),
      BoxShadow(color: _sh(0.08), blurRadius: 3, offset: const Offset(0, 1)),
    ];

// ── Typography ────────────────────────────────────────────────────────────────
// Атауы тарихи «manrope» болып қалды (мыңдаған шақыру орны бар), бірақ
// қаріп ІШКІ түрде Inter-ге ауыстырылды: Manrope-тің қазақ әріптері
// (ә і ң ғ ү ұ қ ө) орыс/латын әріптерімен салыстырғанда әлсіз көрінетін —
// Inter-дің кеңейтілген кириллица жиынтығы бұл әріптерді әлдеқайда сапалы
// жобалайды, ал жалпы стилі (геометриялық sans) Manrope-қа жақын қалады.
//
// letterSpacing/height берілмесе — өлшемге қарай АВТОМАТ таңдалады:
// ірі тақырыптар тығызырақ (теріс tracking), ұсақ мәтін кеңірек әрі
// жолдар арасы ауқымды. Осының арқасында 1600+ шақыру орнының бәрі
// бірден типографиялық ырғаққа түседі.
TextStyle manrope(double size, FontWeight weight,
        {Color? color, double? letterSpacing, double? height}) =>
    GoogleFonts.inter(
      fontSize: size,
      fontWeight: weight,
      color: color ?? cInk,
      letterSpacing: letterSpacing ?? _tracking(size),
      height: height ?? _leading(size),
    );

/// Әріп аралығы: қаріп неғұрлым ірі болса, соғұрлым тығыз (оптикалық түзету).
double _tracking(double s) {
  if (s >= 26) return -0.9;
  if (s >= 21) return -0.6;
  if (s >= 17) return -0.4;
  if (s >= 14) return -0.15;
  if (s >= 12) return 0;
  return 0.1;
}

/// Жол биіктігі: ұсақ мәтінге ауқымды, тақырыпқа жинақы.
double _leading(double s) {
  if (s >= 26) return 1.16;
  if (s >= 21) return 1.2;
  if (s >= 17) return 1.24;
  if (s >= 14) return 1.28;
  if (s >= 12) return 1.3;
  return 1.26;
}

// ── Money formatter ───────────────────────────────────────────────────────────
String money(double v) {
  final s = v.toStringAsFixed(0);
  final buf = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(' ');
    buf.write(s[i]);
  }
  buf.write(' ₸');
  return buf.toString();
}

// ── Pill ──────────────────────────────────────────────────────────────────────
class QPill extends StatelessWidget {
  final String label;
  final String tone; // green|amber|red|blue|purple|gray
  final Widget? icon;

  const QPill(this.label, {super.key, this.tone = 'green', this.icon});

  static _ToneColors _colors(String t) {
    switch (t) {
      case 'amber':
        return _ToneColors(cAmberTint, cAmberInk);
      case 'red':
        return _ToneColors(cRedTint, cRedInk);
      case 'blue':
        return _ToneColors(cBlueTint, cBlueInk);
      case 'purple':
        return _ToneColors(cPurpleTint, cPurpleInk);
      case 'gray':
        return _ToneColors(cLine2, cInk2);
      default:
        return _ToneColors(cGreenTint, cGreenDeep);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _colors(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: c.bg,
        // Толық дөңгелек «таблетка» — бұрышы 9px тіктөртбұрышқа қарағанда
        // жеңіл әрі заманауи көрінеді.
        borderRadius: BorderRadius.circular(kRPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[icon!, const SizedBox(width: 4)],
          Text(label,
              style: manrope(11.5, FontWeight.w700,
                  color: c.fg, letterSpacing: 0.1, height: 1.1)),
        ],
      ),
    );
  }
}

class _ToneColors {
  final Color bg, fg;
  const _ToneColors(this.bg, this.fg);
}

// ── TOP дүкен белгісі ─────────────────────────────────────────────────────────
/// Рейтингі жоғары әрі пікірі жеткілікті дүкендерге берілетін белгі
/// (шектер — StoreModel.isTopStore). Тізім, карта және дүкен бетінде
/// БІРДЕЙ көріну үшін бір ғана виджет.
class QTopStoreBadge extends StatelessWidget {
  /// true — ықшам нұсқа (тек ★ TOP), тізім карточкалары үшін.
  final bool compact;
  const QTopStoreBadge({super.key, this.compact = false});

  static const _gold = Color(0xFF9C6605);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: compact ? 7 : 10, vertical: compact ? 2.5 : 4),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            colors: [Color(0xFFFFF3D4), Color(0xFFFFE3AE)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(kRPill),
        border: Border.all(color: cAmber.withValues(alpha: 0.42)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.workspace_premium_rounded,
            size: compact ? 10.5 : 13, color: _gold),
        SizedBox(width: compact ? 2 : 4),
        Text('TOP',
            style: manrope(compact ? 9.5 : 11, FontWeight.w800,
                color: _gold, letterSpacing: 0.5, height: 1.1)),
      ]),
    );
  }
}

// ── SecLabel ──────────────────────────────────────────────────────────────────
class QSecLabel extends StatelessWidget {
  final String label;
  final Widget? action;
  const QSecLabel(this.label, {super.key, this.action});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Кішкене жасыл акцент — бөлім басы көзге бірден түседі.
          Container(
            width: 3,
            height: 13,
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
              color: cGreen,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Expanded(
            child: Text(
              label.toUpperCase(),
              style: manrope(11.5, FontWeight.w800,
                  color: cInk2, letterSpacing: 0.7, height: 1.2),
            ),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}

// ── IconTile ──────────────────────────────────────────────────────────────────
class QIconTile extends StatelessWidget {
  final Widget icon;
  final String tone;
  final double size;

  const QIconTile(
      {super.key, required this.icon, this.tone = 'green', this.size = 44});

  static Color _bg(String t) {
    switch (t) {
      case 'amber':
        return cAmberTint;
      case 'red':
        return cRedTint;
      case 'blue':
        return cBlueTint;
      case 'purple':
        return cPurpleTint;
      case 'ink':
        return cLine2;
      default:
        return cGreenTint;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg = _bg(tone);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        // Жеңіл градиент — жалпақ бір түстен гөрі «тірі» көрінеді.
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(bg, Colors.white, 0.45)!, bg],
        ),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Center(child: icon),
    );
  }
}

// ── Card ──────────────────────────────────────────────────────────────────────
class QCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final Border? border;
  final double radius;

  const QCard({
    super.key,
    required this.child,
    this.padding,
    this.color,
    this.border,
    this.radius = kR20,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color ?? cSurface,
        borderRadius: BorderRadius.circular(radius),
        border: border ?? Border.all(color: cLine),
        boxShadow: kShadowSm,
      ),
      // Мөлдір Material — карточка ішіндегі ListTile/InkWell басу толқынын
      // фонның ҮСТІНЕ салады. Онсыз толқын фонның астында қалып көрінбейді
      // (Flutter: «ListTile ... ink splashes may be invisible»).
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

// ── Shoe (product image placeholder / real image) ─────────────────────────────
class QShoeImage extends StatelessWidget {
  final String? imageUrl;
  final double height;
  final int tone;

  const QShoeImage(
      {super.key, this.imageUrl, this.height = 120, this.tone = 0});

  static const _gradients = [
    LinearGradient(
        colors: [Color(0xFFE9FBF2), Color(0xFFCCF0DF)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight),
    LinearGradient(
        colors: [Color(0xFFE8F1FF), Color(0xFFD2E4FF)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight),
    LinearGradient(
        colors: [Color(0xFFFFF4DE), Color(0xFFFDE7BF)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight),
    LinearGradient(
        colors: [Color(0xFFEFEAFF), Color(0xFFDFD6FF)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight),
    LinearGradient(
        colors: [Color(0xFFFFEBEE), Color(0xFFFCD6DC)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight),
  ];

  @override
  Widget build(BuildContext context) {
    if (imageUrl != null && imageUrl!.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(kR16),
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Gradient background — тек жүктелу/мөлдір аймақтар үшін fallback.
              // Фото 1:1 болғандықтан cover толық толтырады, фон көрінбейді.
              Container(
                decoration: BoxDecoration(
                  gradient: _gradients[tone % _gradients.length],
                ),
              ),
              Image.network(
                imageUrl!,
                fit: BoxFit.cover,
                loadingBuilder: (_, child, progress) =>
                    progress == null ? child : const SizedBox.shrink(),
                errorBuilder: (_, __, ___) => Center(
                  child: Icon(Icons.image_not_supported_outlined,
                      color: cInk.withValues(alpha: 0.22),
                      // height=infinity (Expanded ішінде) болса — тұрақты өлшем.
                      size: height.isFinite ? height * 0.28 : 34),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return _placeholder();
  }

  Widget _placeholder() => Container(
        height: height,
        decoration: BoxDecoration(
          gradient: _gradients[tone % _gradients.length],
          borderRadius: BorderRadius.circular(kR16),
        ),
        child: Center(
          child: Icon(Icons.inventory_2_outlined,
              color: cInk.withValues(alpha: 0.22),
              // height=infinity (Expanded ішінде) болса — тұрақты өлшем.
              size: height.isFinite ? height * 0.35 : 42),
        ),
      );
}

// ── Primary Button ────────────────────────────────────────────────────────────
/// Басты әрекет батырмасы: градиент бет + түрлі-түсті шуақ көлеңке +
/// басқандағы жинақталу анимациясы. Өшірулі күйде түсі де, көлеңкесі де
/// толық басылады — «басуға болмайтыны» бірден көрінеді.
class QPrimaryButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final Widget? icon;
  final double height;

  /// Қауіпті әрекет (өшіру/бас тарту) — қызыл градиент.
  final bool danger;

  const QPrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.isLoading = false,
    this.icon,
    this.height = 52,
    this.danger = false,
  });

  @override
  State<QPrimaryButton> createState() => _QPrimaryButtonState();
}

class _QPrimaryButtonState extends State<QPrimaryButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    // Басуға болатыны мен КӨРІНІСІ бөлек: жүктелу кезінде батырма
    // «сөнбейді» (әйтпесе ақ спиннер ашық сұр фонда көрінбей қалады) —
    // тек басу ғана бұғатталады.
    final tappable = widget.onPressed != null && !widget.isLoading;
    final lit = widget.onPressed != null || widget.isLoading;
    final radius = BorderRadius.circular(kR16);
    final fg = lit ? Colors.white : cInk3;

    return SizedBox(
      width: double.infinity,
      height: widget.height,
      child: AnimatedScale(
        scale: _down ? 0.975 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          decoration: BoxDecoration(
            gradient: lit ? (widget.danger ? kGradDanger : kGradCta) : null,
            color: lit ? null : cLine,
            borderRadius: radius,
            // Басқан сәтте шуақ басылады — батырма «батып» кеткендей әсер.
            boxShadow: lit && !_down
                ? (widget.danger ? kShadowRed : kShadowGreen)
                : null,
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: tappable
                  ? () {
                      HapticFeedback.lightImpact();
                      widget.onPressed!.call();
                    }
                  : null,
              onTapDown: tappable ? (_) => setState(() => _down = true) : null,
              onTapUp: tappable ? (_) => setState(() => _down = false) : null,
              onTapCancel:
                  tappable ? () => setState(() => _down = false) : null,
              borderRadius: radius,
              splashColor: Colors.white.withValues(alpha: 0.14),
              highlightColor: Colors.white.withValues(alpha: 0.07),
              child: Center(
                child: widget.isLoading
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            color: fg, strokeWidth: 2.2))
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.icon != null) ...[
                            IconTheme(
                              data: IconThemeData(color: fg, size: 19),
                              child: widget.icon!,
                            ),
                            const SizedBox(width: 9),
                          ],
                          Flexible(
                            child: Text(
                              widget.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: manrope(15.5, FontWeight.w700,
                                  color: fg, letterSpacing: 0.1, height: 1.1),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Soft Button ───────────────────────────────────────────────────────────────
/// Екінші дәрежелі әрекет: жасыл төсеніш + жиек, шуақ жоқ — басты
/// батырмамен бәсекелеспейді, бірақ жай мәтіннен айқын ажырайды.
class QSoftButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final Widget? icon;
  final double height;

  /// green|red|blue|amber|gray
  final String tone;

  const QSoftButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.height = 46,
    this.tone = 'green',
  });

  @override
  State<QSoftButton> createState() => _QSoftButtonState();
}

class _QSoftButtonState extends State<QSoftButton> {
  bool _down = false;

  ({Color bg, Color fg, Color line}) get _tone {
    switch (widget.tone) {
      case 'red':
        return (bg: cRedTint, fg: cRedInk, line: const Color(0xFFFAD4DA));
      case 'blue':
        return (bg: cBlueTint, fg: cBlueInk, line: const Color(0xFFD3E4FF));
      case 'amber':
        return (bg: cAmberTint, fg: cAmberInk, line: const Color(0xFFF8E3B8));
      case 'gray':
        return (bg: cLine2, fg: cInk2, line: cLine);
      default:
        return (bg: cGreenTint, fg: cGreenDeep, line: cGreenTint2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final t = _tone;
    final radius = BorderRadius.circular(kR16);
    final fg = enabled ? t.fg : cInk3;

    return SizedBox(
      width: double.infinity,
      height: widget.height,
      child: AnimatedScale(
        scale: _down ? 0.975 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: enabled ? t.bg : cLine2,
            borderRadius: radius,
            border: Border.all(color: enabled ? t.line : cLine),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onPressed,
              onTapDown: enabled ? (_) => setState(() => _down = true) : null,
              onTapUp: enabled ? (_) => setState(() => _down = false) : null,
              onTapCancel: enabled ? () => setState(() => _down = false) : null,
              borderRadius: radius,
              splashColor: t.fg.withValues(alpha: 0.08),
              highlightColor: t.fg.withValues(alpha: 0.05),
              child: Center(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.icon != null) ...[
                      IconTheme(
                        data: IconThemeData(color: fg, size: 18),
                        child: widget.icon!,
                      ),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: manrope(14.5, FontWeight.w700,
                            color: fg, height: 1.1),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Gradient Header ───────────────────────────────────────────────────────────
/// Экран басындағы жасыл хедер. Жаңарту: төменгі бұрыштары дөңгеленген,
/// астында жұмсақ көлеңке, оң жақ жоғарыда жарық «бликі» бар —
/// жалпақ тіктөртбұрышқа қарағанда әлдеқайда терең әрі жинақы көрінеді.
/// Алтын ромб өрнегі — қою жасыл беттердің үстіне жұқа төсеніш ретінде.
/// Мәтінге кедергі келтірмеу үшін әдейі әлсіз (alpha ≈ 0.2).
class QOrnament extends StatelessWidget {
  const QOrnament({super.key});

  @override
  Widget build(BuildContext context) => Positioned.fill(
        child: QTheme.isV2
            ? const IgnorePointer(
                child: CustomPaint(painter: _OrnamentPainter()))
            : const SizedBox.shrink(),
      );
}

class _OrnamentPainter extends CustomPainter {
  const _OrnamentPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const step = 28.0;
    final line = Paint()
      ..color = cGold.withValues(alpha: 0.24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final fill = Paint()..color = cGold.withValues(alpha: 0.18);
    for (double y = 0; y < size.height + step; y += step) {
      for (double x = 0; x < size.width + step; x += step) {
        final c = Offset(x + step / 2, y + step / 2);
        canvas.drawPath(_diamond(c, 12), line);
        canvas.drawPath(_diamond(c, 5), fill);
      }
    }
  }

  Path _diamond(Offset c, double r) => Path()
    ..moveTo(c.dx, c.dy - r)
    ..lineTo(c.dx + r, c.dy)
    ..lineTo(c.dx, c.dy + r)
    ..lineTo(c.dx - r, c.dy)
    ..close();

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class QGradientHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool showBack;
  final VoidCallback? onBack;
  final Widget? action;
  final List<Widget>? bottom;
  final bool compact;

  const QGradientHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.showBack = false,
    this.onBack,
    this.action,
    this.bottom,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final vPad = compact
        ? const EdgeInsets.fromLTRB(20, 6, 20, 20)
        : const EdgeInsets.fromLTRB(20, 8, 20, 24);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Жасыл хедердің үстіндегі жүйелік белгішелер АҚ болуы керек.
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Container(
        // clipBehavior — жарық блигі дөңгеленген төменгі бұрыштардан
        // сыртқа шықпауы үшін.
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: kGrad,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(kR24)),
          boxShadow: [
            BoxShadow(
                color: Color(0x2600713F), blurRadius: 20, offset: Offset(0, 8)),
          ],
        ),
        child: Stack(
          children: [
            const QOrnament(),
            // Жарық блигі — градиенттің үстінен жеңіл жарқырау.
            Positioned(
              top: -70,
              right: -50,
              child: Container(
                width: 210,
                height: 210,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    Colors.white.withValues(alpha: 0.18),
                    Colors.white.withValues(alpha: 0.0),
                  ]),
                ),
              ),
            ),
            SafeArea(
              bottom: false,
              child: Padding(
                padding: vPad,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      if (showBack)
                        _HeaderCircleBtn(
                          icon: Icons.arrow_back_rounded,
                          onTap: onBack ?? () => Navigator.maybePop(context),
                        ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title,
                                style: manrope(23, FontWeight.w800,
                                    color: Colors.white)),
                            if (subtitle != null) ...[
                              const SizedBox(height: 3),
                              Text(subtitle!,
                                  style: manrope(12.5, FontWeight.w600,
                                      color: Colors.white
                                          .withValues(alpha: 0.85))),
                            ],
                          ],
                        ),
                      ),
                      if (action != null) action!,
                    ]),
                    if (bottom != null) ...bottom!,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Хедердегі дөңгелек «артқа» батырмасы — басқанда сәл қараяды.
class _HeaderCircleBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _HeaderCircleBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

// ── MenuItem ──────────────────────────────────────────────────────────────────
class QMenuItem extends StatelessWidget {
  final IconData icon;
  final String tone; // green|blue|amber|red|ink|purple
  final String title;
  final String? subtitle;
  final String? value;
  final VoidCallback? onTap;
  final bool danger;

  /// Оқылмаған/күтілетін сан (мыс. жауапсыз пікір саны). null/0 — жасырын.
  /// Тізімдегі бүкіл ескерту белгілерінің БІРДЕЙ көрінуі үшін (мыс. басты
  /// беттегі «Онлайн-заказы» блогындағы дөңгелек саны) осы жерде де
  /// дәл сол қатты қызыл дөңгелек қолданылады — бұрын кейбір жерде
  /// (жеке _QMenuItem) ашық пінк «чип» болатын да, назар аудармайтын еді.
  final int? badgeCount;

  const QMenuItem({
    super.key,
    required this.icon,
    this.tone = 'green',
    required this.title,
    this.subtitle,
    this.value,
    this.onTap,
    this.danger = false,
    this.badgeCount,
  });

  Color _iconColor() {
    switch (tone) {
      case 'blue':
        return cBlue;
      case 'amber':
        return cAmber;
      case 'red':
        return cRed;
      case 'purple':
        return cPurple;
      case 'ink':
        return cInk2;
      default:
        return cGreen;
    }
  }

  @override
  Widget build(BuildContext context) {
    final iconColor = danger ? cRed : _iconColor();
    final radius = BorderRadius.circular(kR16);
    return Material(
      color: cSurface,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        splashColor: iconColor.withValues(alpha: 0.07),
        highlightColor: iconColor.withValues(alpha: 0.04),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: cLine),
          ),
          child: Row(children: [
            QIconTile(
              icon: Icon(icon, color: iconColor, size: 20),
              tone: danger ? 'red' : tone,
              size: 42,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: manrope(14.5, FontWeight.w700,
                          color: danger ? cRed : cInk)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!,
                        style: manrope(12, FontWeight.w500, color: cInk3),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                  ],
                ],
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: 8),
              Text(value!, style: manrope(13, FontWeight.w700, color: cInk2)),
              const SizedBox(width: 4),
            ],
            if ((badgeCount ?? 0) > 0) ...[
              Container(
                constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                    color: cRed, borderRadius: BorderRadius.circular(kRPill)),
                child: Center(
                  child: Text('$badgeCount',
                      style: manrope(11.5, FontWeight.w800,
                          color: Colors.white, height: 1.1)),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Icon(Icons.chevron_right_rounded,
                color: danger ? cRed.withValues(alpha: 0.5) : cInk3, size: 20),
          ]),
        ),
      ),
    );
  }
}

// ── Bottom-nav active pill ────────────────────────────────────────────────────
/// Төменгі навигациядағы белсенді табтың белгісі — иконканың астындағы
/// жұмсақ жасыл «таблетка». Тек түс ауысуынан гөрі, қай таб ашық екені
/// бір қарағанда көрінеді (клиент/админ/сатушы/қонақ — төртеуінде бірдей).
class QNavPill extends StatelessWidget {
  final bool active;
  final Widget child;
  const QNavPill({super.key, required this.active, required this.child});

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        decoration: BoxDecoration(
          color: active ? cGreenTint : Colors.transparent,
          borderRadius: BorderRadius.circular(kRPill),
        ),
        child: child,
      );
}

// ── Header icon button ────────────────────────────────────────────────────────
class QHeaderBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final int badge;

  const QHeaderBtn(this.icon, {super.key, this.onTap, this.badge = 0});

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          ),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Icon(icon, color: Colors.white, size: 19),
            ),
          ),
        ),
        if (badge > 0)
          Positioned(
            top: -4,
            right: -4,
            child: IgnorePointer(
              child: Container(
                constraints: const BoxConstraints(minWidth: 19, minHeight: 19),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: cRed,
                  borderRadius: BorderRadius.circular(kRPill),
                  border: Border.all(color: const Color(0xFF0A8050), width: 2),
                ),
                child: Center(
                  child: Text('$badge',
                      style: manrope(10, FontWeight.w800,
                          color: Colors.white, height: 1.1)),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
