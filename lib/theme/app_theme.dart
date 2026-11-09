// CupertinoPageTransitionsBuilder кейбір Flutter SDK нұсқаларында (мыс. 3.44
// candidate) material.dart-тан осы файлға көшірілген; екеуін де импорттау SDK
// нұсқасына тәуелсіз derlenуін қамтамасыз етеді.
// ignore: unnecessary_import
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'qoima_design.dart';

/// Ескі экрандар үшін қалған алиастар. Түстердің ЖАЛҒЫЗ көзі —
/// theme/qoima_design.dart (ағымдағы палитра: ескі/жаңа/түнгі).
class AppTheme {
  static Color get primary => cGreen;
  static Color get textPrimary => cInk;
  static Color get textSecondary => cInk2;
  static Color get textHint => cInk3;

  static List<BoxShadow> get cardShadow => kShadowMd;
  static List<BoxShadow> get softShadow => kShadowSm;

  static const double radius = 16.0;
  static const double r12 = 12.0;

  // ── ThemeData ─────────────────────────────────────────────────────────────────
  static ThemeData get theme => ThemeData(
        useMaterial3: true,
        brightness: QTheme.isDark ? Brightness.dark : Brightness.light,
        scaffoldBackgroundColor: cBg,
        fontFamily: 'Roboto',
        // Material 3-тің Android әдепкі ZoomPageTransitionsBuilder-і жаңа
        // экранды ҚАРА фон үстінде «үлкейтіп» шығарады — push тапталғанда
        // (lib/core/push_navigation.dart) қара экран жарқ етіп көрінетін.
        // Cupertino стилі — жай ғана бүйірден жылжу, қара фон жоқ.
        pageTransitionsTheme: const PageTransitionsTheme(builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
        }),
        colorScheme: ColorScheme.fromSeed(
          seedColor: cGreen,
          brightness: QTheme.isDark ? Brightness.dark : Brightness.light,
          surface: cSurface,
          onSurface: cInk,
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: cPanel,
          foregroundColor: cOnPanel,
          elevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            color: cOnPanel,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
          iconTheme: IconThemeData(color: cOnPanel),
        ),
        cardTheme: CardThemeData(
          color: cSurface,
          elevation: 0,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius)),
          margin: EdgeInsets.zero,
        ),
        // Типографиялық баспалдақ: тақырып неғұрлым ірі болса, әріп аралығы
        // тығызырақ әрі жол биіктігі жинақы; кіші мәтінде — керісінше.
        textTheme: TextTheme(
          displayLarge: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              color: cInk,
              letterSpacing: -1.0,
              height: 1.14),
          headlineLarge: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: cInk,
              letterSpacing: -0.7,
              height: 1.18),
          headlineMedium: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: cInk,
              letterSpacing: -0.5,
              height: 1.2),
          titleLarge: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: cInk,
              letterSpacing: -0.4,
              height: 1.24),
          titleMedium: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: cInk,
              letterSpacing: -0.15,
              height: 1.28),
          bodyLarge: TextStyle(fontSize: 15, color: cInk, height: 1.4),
          bodyMedium: TextStyle(fontSize: 13, color: cInk2, height: 1.42),
          bodySmall: TextStyle(fontSize: 12, color: cInk2, height: 1.4),
          labelLarge: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: cInk,
              height: 1.3),
          labelSmall: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: cInk3,
              letterSpacing: 0.4,
              height: 1.3),
        ),
        // tileColor ӘДЕЙІ берілмеген: берілсе (тіпті transparent), түсті
        // контейнер ішіндегі ListTile Flutter ассерциясын тудырады.
        listTileTheme: ListTileThemeData(
          textColor: cInk,
          iconColor: cInk2,
        ),
        iconTheme: IconThemeData(color: cInk2),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: cCta,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radius)),
            textStyle:
                const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: cSurface,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(r12),
              borderSide: BorderSide(color: cLine)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(r12),
              borderSide: BorderSide(color: cLine)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(r12),
              borderSide: BorderSide(color: cGreen, width: 1.5)),
          errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(r12),
              borderSide: BorderSide(color: cRed)),
          labelStyle: TextStyle(color: cInk2, fontSize: 14),
          prefixIconColor: cGreen,
        ),
        bottomNavigationBarTheme: BottomNavigationBarThemeData(
          backgroundColor: cSurface,
          selectedItemColor: cGreen,
          unselectedItemColor: cInk3,
          type: BottomNavigationBarType.fixed,
          elevation: 0,
        ),
        chipTheme: ChipThemeData(
          backgroundColor: cSurface,
          selectedColor: cGreenTint,
          checkmarkColor: cGreenDeep,
          labelStyle: TextStyle(
              fontSize: 13, fontWeight: FontWeight.w600, color: cInk2),
          secondaryLabelStyle: TextStyle(
              fontSize: 13, fontWeight: FontWeight.w700, color: cGreenDeep),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          shape: StadiumBorder(side: BorderSide(color: cLine)),
          side: BorderSide.none,
        ),
        dividerTheme: DividerThemeData(
          color: cLine,
          thickness: 1,
          space: 0,
        ),
      );
}

// ── top-level backward-compat getters ────────────────────────────────────────
List<BoxShadow> get cardShadow => AppTheme.cardShadow;
List<BoxShadow> get softShadow => AppTheme.softShadow;
