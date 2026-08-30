import 'package:flutter/material.dart';

/// The app's single source of visual truth.
///
/// Before this existed there was no ThemeData at all - MaterialApp set a
/// title and a home screen and nothing else. Two consequences:
///
///  1. The app rendered in whatever font each phone was set to, so it
///     looked different on every device and hand-drawn on any phone with
///     a decorative system font.
///  2. Every screen re-declared its own colours, which is how the app
///     ended up with two visual languages at once.
class AppTheme {
  AppTheme._();

  // ============================================================
  // PALETTE
  // ============================================================

  static const Color primary = Color(0xFF2563EB);
  static const Color background = Color(0xFFF7F8FC);
  static const Color ink = Color(0xFF172033);
  static const Color muted = Color(0xFF6B7280);
  static const Color line = Color(0xFFE5E7EB);

  /// Reserved for what the subscription actually buys. Not decoration.
  static const Color gold = Color(0xFFE0921E);

  static const Color danger = Color(0xFFDC2626);
  static const Color success = Color(0xFF059669);

  // ============================================================
  // THEME
  // ============================================================

  static ThemeData get light {
    final base = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,

      // Bundled, so the app looks the same on every phone rather than
      // inheriting the user's system font.
      fontFamily: "Inter",

      colorScheme: base.copyWith(
        primary: primary,
        error: danger,
        surface: Colors.white,
      ),

      scaffoldBackgroundColor: background,

      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: ink,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: "Inter",
          fontSize: 17,
          fontWeight: FontWeight.w800,
          color: ink,
        ),
      ),

      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: line),
        ),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: "Inter",
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          textStyle: const TextStyle(
            fontFamily: "Inter",
            fontWeight: FontWeight.w800,
          ),
        ),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: background,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 13,
          vertical: 13,
        ),
        hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: primary),
        ),
      ),

      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFFEFF6FF),
        height: 70,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: "Inter",
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w800
                : FontWeight.w600,
            color: states.contains(WidgetState.selected) ? primary : muted,
          ),
        ),
      ),

      dividerTheme: const DividerThemeData(color: line, thickness: 1),

      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        contentTextStyle: const TextStyle(
          fontFamily: "Inter",
          fontSize: 13,
          color: Colors.white,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }
}
