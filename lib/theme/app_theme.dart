import 'package:flutter/material.dart';

import 'look.dart';

/// The app's single source of visual truth: the Colour Editorial look
/// (look.dart) as Material themes, light and dark.
///
/// Screens read colours through `context.look`, which follows light and
/// dark. The constants below are the light look's, kept for the few
/// places with no BuildContext (and so no dark): prefer `context.look`.
class AppTheme {
  AppTheme._();

  // ============================================================
  // LIGHT CONSTANTS (prefer context.look)
  // ============================================================

  /// Navy, lifted from the logo (assets/brand/logo_trimmed.png).
  static const Color primary = Color(0xFF02204D);
  static const Color primarySoft = Color(0xFF17458F);
  static const Color primaryTint = Color(0xFFD5DEEE);
  static const Color primaryWash = Color(0xFFEDF1F8);

  static const Color background = Color(0xFFF4F5F8);
  static const Color ink = Color(0xFF0E1726);
  static const Color muted = Color(0xFF5C6372);
  static const Color line = Color(0xFFDFE2E8);

  /// Reserved for what the subscription actually buys. Not decoration.
  static const Color gold = Color(0xFFC07F17);

  static const Color danger = Color(0xFFC8372D);
  static const Color success = Color(0xFF1F7A55);

  /// Vermilion: a screen's main button and small labels.
  static const Color accent = Color(0xFFD9412B);

  // ============================================================
  // THEMES
  // ============================================================

  static ThemeData get light => _build(Look.light);
  static ThemeData get dark => _build(Look.dark);

  static ThemeData _build(Look l) {
    final scheme = ColorScheme(
      brightness: l.brightness,
      primary: l.navy,
      onPrimary: l.onNavy,
      primaryContainer: l.wash,
      onPrimaryContainer: l.ink,
      secondary: l.accent,
      onSecondary: l.onAccent,
      secondaryContainer: l.raised,
      onSecondaryContainer: l.ink,
      tertiary: l.gold,
      onTertiary: Colors.white,
      error: l.danger,
      onError: Colors.white,
      surface: l.surface,
      onSurface: l.ink,
      onSurfaceVariant: l.soft,
      surfaceContainerLowest: l.surface,
      surfaceContainerLow: l.surface,
      surfaceContainer: l.surface,
      surfaceContainerHigh: l.raised,
      surfaceContainerHighest: l.raised,
      outline: l.rule,
      outlineVariant: l.rule,
      inverseSurface: l.isDark ? l.navy : l.ink,
      onInverseSurface: l.isDark ? l.onNavy : Colors.white,
      shadow: const Color(0xFF0E1726),
      scrim: Colors.black,
    );

    TextStyle text(
      double size,
      FontWeight weight, {
      Color? color,
      double? height,
    }) => TextStyle(
      fontFamily: LookText.text,
      fontSize: size,
      fontWeight: weight,
      height: height,
      color: color ?? l.ink,
    );

    final textTheme = TextTheme(
      displayLarge: LookText.heading(40, color: l.ink),
      displayMedium: LookText.heading(34, color: l.ink),
      displaySmall: LookText.heading(30, color: l.ink),
      headlineLarge: LookText.heading(30, color: l.ink),
      headlineMedium: LookText.heading(26, color: l.ink),
      headlineSmall: LookText.heading(24, color: l.ink),
      titleLarge: LookText.heading(22, color: l.ink),
      titleMedium: text(16, FontWeight.w600),
      titleSmall: text(14, FontWeight.w600),
      bodyLarge: text(16, FontWeight.w400, height: 1.45),
      bodyMedium: text(14.5, FontWeight.w400, height: 1.45),
      bodySmall: text(12.5, FontWeight.w400, color: l.soft, height: 1.4),
      labelLarge: text(15, FontWeight.w600),
      labelMedium: text(13, FontWeight.w600),
      labelSmall: text(11.5, FontWeight.w600, color: l.soft),
    );

    final pill = const StadiumBorder();
    final buttonText = text(15.5, FontWeight.w600);

    OutlineInputBorder field(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: l.brightness,
      fontFamily: LookText.text,
      colorScheme: scheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: l.canvas,
      canvasColor: l.canvas,
      extensions: [l],

      appBarTheme: AppBarTheme(
        backgroundColor: l.canvas,
        surfaceTintColor: Colors.transparent,
        foregroundColor: l.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: LookText.heading(22, color: l.ink),
        iconTheme: IconThemeData(color: l.ink),
      ),

      iconTheme: IconThemeData(color: l.ink),

      cardTheme: CardThemeData(
        color: l.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: l.rule),
        ),
      ),

      // The main button: vermilion pill.
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: l.accent,
          foregroundColor: l.onAccent,
          disabledBackgroundColor: l.raised,
          disabledForegroundColor: l.faint,
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          shape: pill,
          textStyle: buttonText,
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: l.navy,
          foregroundColor: l.onNavy,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: pill,
          textStyle: buttonText,
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: l.ink,
          side: BorderSide(color: l.ink.withValues(alpha: 0.85), width: 1.4),
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: pill,
          textStyle: buttonText,
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: l.navy,
          shape: pill,
          textStyle: text(14.5, FontWeight.w600),
        ),
      ),

      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: l.ink),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: l.accent,
        foregroundColor: l.onAccent,
        elevation: 2,
        shape: pill,
      ),

      chipTheme: ChipThemeData(
        backgroundColor: l.isDark ? l.raised : l.surface,
        selectedColor: l.navy,
        disabledColor: l.raised,
        checkmarkColor: l.onNavy,
        // A chosen chip's words in the colour on navy: chips resolve the
        // label's colour by state, and one plain colour left the words
        // ink on navy.
        labelStyle: text(
          14,
          FontWeight.w600,
          color: WidgetStateColor.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) ? l.onNavy : l.ink,
          ),
        ),
        secondaryLabelStyle: text(14, FontWeight.w600, color: l.onNavy),
        side: BorderSide(color: l.rule),
        shape: pill,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        showCheckmark: true,
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: l.isDark ? l.raised : l.surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        hintStyle: text(14.5, FontWeight.w400, color: l.faint),
        labelStyle: text(14.5, FontWeight.w500, color: l.soft),
        floatingLabelStyle: text(13, FontWeight.w600, color: l.navy),
        prefixIconColor: l.soft,
        suffixIconColor: l.soft,
        border: field(l.rule),
        enabledBorder: field(l.rule),
        focusedBorder: field(l.navy, 1.6),
        errorBorder: field(l.danger),
        focusedErrorBorder: field(l.danger, 1.6),
      ),

      // The app's own floating tab bar (look_widgets.dart) replaces this
      // where it can; kept matching for any other NavigationBar.
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: l.surface,
        indicatorColor: l.navy,
        height: 66,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? l.onNavy : l.soft,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text(
            11.5,
            states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w600,
            color: states.contains(WidgetState.selected) ? l.ink : l.soft,
          ),
        ),
      ),

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: l.surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: l.surface,
        dragHandleColor: l.faint,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: l.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        titleTextStyle: LookText.heading(22, color: l.ink),
        contentTextStyle: text(14.5, FontWeight.w400, height: 1.5),
      ),

      popupMenuTheme: PopupMenuThemeData(
        color: l.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: text(14.5, FontWeight.w500),
      ),

      dividerTheme: DividerThemeData(color: l.rule, thickness: 1, space: 1),

      listTileTheme: ListTileThemeData(
        iconColor: l.soft,
        textColor: l.ink,
        titleTextStyle: text(15.5, FontWeight.w600),
        subtitleTextStyle: text(
          13,
          FontWeight.w400,
          color: l.soft,
          height: 1.35,
        ),
      ),

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? l.onNavy
              : (l.isDark ? l.soft : Colors.white),
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? l.navy : l.raised,
        ),
        trackOutlineColor: WidgetStateProperty.all(l.rule),
      ),

      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? l.navy
              : Colors.transparent,
        ),
        checkColor: WidgetStateProperty.all(l.onNavy),
        side: BorderSide(color: l.soft, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),

      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? l.navy : l.soft,
        ),
      ),

      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: l.surface,
          foregroundColor: l.ink,
          selectedBackgroundColor: l.navy,
          selectedForegroundColor: l.onNavy,
          side: BorderSide(color: l.rule),
          textStyle: text(13.5, FontWeight.w600),
        ),
      ),

      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: l.isDark ? l.ink : l.navy,
        linearTrackColor: l.raised,
        circularTrackColor: Colors.transparent,
      ),

      tabBarTheme: TabBarThemeData(
        labelColor: l.ink,
        unselectedLabelColor: l.soft,
        indicatorColor: l.accent,
        dividerColor: l.rule,
        labelStyle: text(14.5, FontWeight.w700),
        unselectedLabelStyle: text(14.5, FontWeight.w600),
      ),

      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: l.isDark ? l.raised : l.ink,
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: text(
          12.5,
          FontWeight.w500,
          color: l.isDark ? l.ink : Colors.white,
        ),
      ),

      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: l.isDark ? l.raised : l.ink,
        contentTextStyle: text(
          14,
          FontWeight.w500,
          color: l.isDark ? l.ink : Colors.white,
        ),
        actionTextColor: l.isDark ? l.accent : const Color(0xFFFF9A84),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),

      badgeTheme: BadgeThemeData(
        backgroundColor: l.accent,
        textColor: l.onAccent,
      ),
    );
  }
}
