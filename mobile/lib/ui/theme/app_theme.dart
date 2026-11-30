import 'package:flutter/material.dart';

class AppTheme {
  // Figma Palette: Alabaster / White & Muted Crimson (Rouge Cassé)
  static const Color whiteBg = Color(0xFFFFFFFF);
  static const Color surfaceBg = Color(0xFFF8F9FA);
  static const Color cardBg = Color(0xFFFFFFFF);
  static const Color borderCol = Color(0xFFE2E8F0);

  // Brand Accents
  static const Color crimsonAccent = Color(0xFF9E2A2B); // Rouge Cassé
  static const Color crimsonLight = Color(0xFFFDF0EF);
  static const Color crimsonBadge = Color(0xFFFEE2E2);

  // Typography Inks
  static const Color inkPrimary = Color(0xFF0F172A); // Slate 900
  static const Color inkSecondary = Color(0xFF475569); // Slate 600
  static const Color inkMuted = Color(0xFF64748B); // Slate 500

  // Status & Verification Inks
  static const Color verifiedGreen = Color(0xFF166534);
  static const Color verifiedBg = Color(0xFFF0FDF4);
  static const Color verifiedBorder = Color(0xFFBBDECA);
  static const Color warningText = Color(0xFF9E2A2B);
  static const Color warningBg = Color(0xFFFEE2E2);

  // National Flag Accents (SlaveVoyages Standard)
  static const Color flagPortugal = Color(0xFF16A34A);
  static const Color flagUK = Color(0xFFDC2626);
  static const Color flagFrance = Color(0xFF2563EB);
  static const Color flagSpain = Color(0xFFF59E0B);
  static const Color flagNetherlands = Color(0xFFEA580C);
  static const Color flagUSA = Color(0xFF7C3AED);

  // Backwards compatibility aliases
  static const Color darkBg = whiteBg;
  static const Color amberAccent = crimsonAccent;
  static const Color cyanAccent = Color(0xFF2563EB);
  static const Color emeraldAccent = verifiedGreen;
  static const Color roseAccent = crimsonAccent;
  static const Color indigoAccent = Color(0xFF475569);

  static ThemeData get lightTheme {
    return ThemeData(
      brightness: Brightness.light,
      scaffoldBackgroundColor: whiteBg,
      primaryColor: crimsonAccent,
      colorScheme: const ColorScheme.light(
        primary: crimsonAccent,
        secondary: crimsonAccent,
        surface: whiteBg,
        error: crimsonAccent,
        onPrimary: Colors.white,
        onSurface: inkPrimary,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: whiteBg,
        elevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: inkPrimary),
        titleTextStyle: TextStyle(
          color: inkPrimary,
          fontSize: 18,
          fontWeight: FontWeight.bold,
          fontFamily: 'serif',
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: cardBg,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: borderCol, width: 1),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: whiteBg,
        selectedItemColor: crimsonAccent,
        unselectedItemColor: inkMuted,
        type: BottomNavigationBarType.fixed,
        selectedLabelStyle: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          fontFamily: 'sans-serif',
        ),
        unselectedLabelStyle: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.normal,
          fontFamily: 'sans-serif',
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        hintStyle: const TextStyle(color: inkMuted, fontSize: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: borderCol),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: borderCol),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: crimsonAccent, width: 1.5),
        ),
      ),
    );
  }

  // Default theme pointing to our new museum theme
  static ThemeData get darkTheme => lightTheme;
}
