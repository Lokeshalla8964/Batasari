import 'package:flutter/material.dart';

/// The Glass look: see-through surfaces over a slowly drifting aurora.
///
/// One design, in light and dark, following the phone's setting. Every
/// colour a screen paints comes from [GlassColors] through
/// `context.glass`, so the two modes never drift apart. app_theme.dart
/// stays for code that still reads it.
class GlassTheme {
  GlassTheme._();

  /// Headings: page titles, the greeting name, section and card titles.
  static const String display = "BricolageGrotesque";

  /// Everything else.
  static const String body = "PlusJakartaSans";

  static ThemeData get light => _build(GlassColors.light, Brightness.light);
  static ThemeData get dark => _build(GlassColors.dark, Brightness.dark);

  /// A heading in Bricolage Grotesque, letter-spacing -2%.
  static TextStyle heading(
    double size, {
    FontWeight weight = FontWeight.w700,
    Color? color,
    double? height,
  }) {
    return TextStyle(
      fontFamily: display,
      fontSize: size,
      fontWeight: weight,
      letterSpacing: -0.02 * size,
      color: color,
      height: height,
    );
  }

  static ThemeData _build(GlassColors g, Brightness brightness) {
    final dark = brightness == Brightness.dark;

    final scheme =
        ColorScheme.fromSeed(
          seedColor: const Color(0xFF021F4D),
          brightness: brightness,
        ).copyWith(
          primary: g.brand,
          onPrimary: dark ? const Color(0xFF06112A) : Colors.white,
          secondary: g.gold,
          onSecondary: g.goldInk,
          tertiary: g.sky,
          error: g.danger,
          // See-through: Android's page transition paints `surface` behind
          // the two pages while it runs, which would hide the aurora for a
          // moment. Everything that used to fall back to it - cards,
          // dialogs, sheets, menus, fields - has its colour set below.
          surface: Colors.transparent,
          onSurface: g.ink,
          onSurfaceVariant: g.ink2,
          surfaceTint: Colors.transparent,
          surfaceContainerLowest: g.groundSolid,
          surfaceContainerLow: g.groundSolid,
          surfaceContainer: g.groundSolid,
          surfaceContainerHigh: g.groundSolid,
          surfaceContainerHighest: g.groundSolid,
          outline: g.glassLine,
          outlineVariant: g.line,
          inverseSurface: g.ink,
          onInverseSurface: g.ground,
        );

    TextStyle jakarta(double size, FontWeight weight, Color color) => TextStyle(
      fontFamily: body,
      fontSize: size,
      fontWeight: weight,
      color: color,
    );

    final textTheme = TextTheme(
      displayLarge: heading(40, color: g.ink),
      displayMedium: heading(34, color: g.ink),
      displaySmall: heading(28, color: g.ink),
      headlineLarge: heading(28, color: g.ink),
      headlineMedium: heading(24, color: g.ink),
      headlineSmall: heading(22, color: g.ink),
      titleLarge: heading(21, color: g.ink),
      titleMedium: jakarta(16, FontWeight.w700, g.ink),
      titleSmall: jakarta(14, FontWeight.w700, g.ink),
      bodyLarge: jakarta(15, FontWeight.w500, g.ink),
      bodyMedium: jakarta(14.5, FontWeight.w500, g.ink),
      bodySmall: jakarta(12.5, FontWeight.w500, g.ink2),
      labelLarge: jakarta(14, FontWeight.w800, g.ink),
      labelMedium: jakarta(12.5, FontWeight.w700, g.ink2),
      labelSmall: jakarta(11, FontWeight.w700, g.ink3),
    );

    final roundedField = OutlineInputBorder(
      borderRadius: BorderRadius.circular(20),
      borderSide: BorderSide(color: g.glassLine),
    );

    // Material buttons can't paint a gradient from the theme. Screens
    // swap their main buttons to GlassButton; anything left on a
    // Material button still gets the navy glass colour and the shape.
    final navyFill = g.navyGlass.colors.first;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      extensions: [g],
      fontFamily: body,
      textTheme: textTheme,
      primaryTextTheme: textTheme,

      // The aurora behind the whole app shows through every page.
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: g.groundSolid,
      cardColor: g.groundSolid,
      dividerColor: g.line,
      splashFactory: InkSparkle.splashFactory,
      highlightColor: g.chip,
      hoverColor: g.chip,

      iconTheme: IconThemeData(color: g.ink),

      appBarTheme: AppBarTheme(
        // Clear over the aurora; frosted once the page scrolls under it,
        // so content doesn't stop at an invisible line.
        backgroundColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.scrolledUnder)
              ? g.glassStrong
              : Colors.transparent,
        ),
        surfaceTintColor: Colors.transparent,
        foregroundColor: g.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: g.ink),
        actionsIconTheme: IconThemeData(color: g.ink),
        titleTextStyle: heading(22, color: g.ink),
      ),

      cardTheme: CardThemeData(
        color: g.glass,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: g.glassLine),
        ),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: navyFill,
          foregroundColor: g.navyInk,
          shadowColor: Colors.transparent,
          minimumSize: const Size(44, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: g.navyBorder),
          ),
          textStyle: jakarta(14.5, FontWeight.w800, g.navyInk),
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: navyFill,
          foregroundColor: g.navyInk,
          minimumSize: const Size(44, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: g.navyBorder),
          ),
          textStyle: jakarta(14.5, FontWeight.w800, g.navyInk),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: g.sky,
          minimumSize: const Size(44, 44),
          textStyle: jakarta(14, FontWeight.w800, g.sky),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: g.ink,
          backgroundColor: g.glass,
          minimumSize: const Size(44, 48),
          side: BorderSide(color: g.glassLine),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          textStyle: jakarta(14, FontWeight.w800, g.ink),
        ),
      ),

      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: g.ink,
          minimumSize: const Size(44, 44),
        ),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: g.goldGlass.colors.first,
        foregroundColor: g.goldInk,
        elevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: g.goldBorder),
        ),
        extendedTextStyle: jakarta(14.5, FontWeight.w800, g.goldInk),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: g.glass,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        hintStyle: jakarta(13.5, FontWeight.w500, g.ink3),
        labelStyle: jakarta(13.5, FontWeight.w600, g.ink2),
        floatingLabelStyle: jakarta(13, FontWeight.w700, g.sky),
        helperStyle: jakarta(12, FontWeight.w500, g.ink3),
        errorStyle: jakarta(12, FontWeight.w600, g.danger),
        prefixIconColor: g.ink3,
        suffixIconColor: g.ink3,
        border: roundedField,
        enabledBorder: roundedField,
        disabledBorder: roundedField,
        focusedBorder: roundedField.copyWith(
          borderSide: BorderSide(color: g.sky, width: 1.5),
        ),
        errorBorder: roundedField.copyWith(
          borderSide: BorderSide(color: g.danger),
        ),
        focusedErrorBorder: roundedField.copyWith(
          borderSide: BorderSide(color: g.danger, width: 1.5),
        ),
      ),

      chipTheme: ChipThemeData(
        backgroundColor: g.glass,
        selectedColor: navyFill,
        disabledColor: g.chip,
        checkmarkColor: g.navyInk,
        side: BorderSide(color: g.glassLine),
        shape: const StadiumBorder(),
        labelStyle: jakarta(13, FontWeight.w700, g.ink),
        secondaryLabelStyle: jakarta(13, FontWeight.w700, g.navyInk),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        iconTheme: IconThemeData(color: g.ink2, size: 18),
      ),

      listTileTheme: ListTileThemeData(
        iconColor: g.sky,
        textColor: g.ink,
        tileColor: Colors.transparent,
        titleTextStyle: jakarta(14.5, FontWeight.w700, g.ink),
        subtitleTextStyle: jakarta(12.5, FontWeight.w500, g.ink2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),

      dividerTheme: DividerThemeData(color: g.line, thickness: 1, space: 1),

      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: g.snack,
        elevation: 0,
        contentTextStyle: jakarta(13.5, FontWeight.w600, g.ink),
        actionTextColor: g.sky,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: g.glassLine),
        ),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: g.groundSolid,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: g.glassLine),
        ),
        titleTextStyle: heading(21, color: g.ink),
        contentTextStyle: jakarta(14.5, FontWeight.w500, g.ink2),
        barrierColor: dark ? const Color(0x99000000) : const Color(0x590A1633),
      ),

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: g.groundSolid,
        modalBackgroundColor: g.groundSolid,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        dragHandleColor: g.ink3,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),

      popupMenuTheme: PopupMenuThemeData(
        color: g.groundSolid,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: g.glassLine),
        ),
        textStyle: jakarta(14, FontWeight.w600, g.ink),
        labelTextStyle: WidgetStatePropertyAll(
          jakarta(14, FontWeight.w600, g.ink),
        ),
      ),

      tabBarTheme: TabBarThemeData(
        labelColor: g.ink,
        unselectedLabelColor: g.ink2,
        indicatorColor: g.sky,
        dividerColor: Colors.transparent,
        labelStyle: jakarta(14, FontWeight.w800, g.ink),
        unselectedLabelStyle: jakarta(14, FontWeight.w600, g.ink2),
      ),

      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        indicatorColor: navyFill,
        height: 70,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => jakarta(
            11,
            states.contains(WidgetState.selected)
                ? FontWeight.w800
                : FontWeight.w600,
            states.contains(WidgetState.selected) ? g.ink : g.ink2,
          ),
        ),
      ),

      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: g.sky,
        linearTrackColor: g.chip,
        circularTrackColor: Colors.transparent,
      ),

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? Colors.white : g.ink3,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? g.sky : g.chip,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.transparent
              : g.glassLine,
        ),
      ),

      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? g.sky
              : Colors.transparent,
        ),
        checkColor: const WidgetStatePropertyAll(Colors.white),
        side: BorderSide(color: g.ink3, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),

      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? g.sky : g.ink3,
        ),
      ),

      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: g.ink,
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: jakarta(12, FontWeight.w600, g.ground),
      ),

      datePickerTheme: DatePickerThemeData(
        backgroundColor: g.groundSolid,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: navyFill,
        headerForegroundColor: g.navyInk,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        rangePickerBackgroundColor: g.groundSolid,
        rangePickerSurfaceTintColor: Colors.transparent,
        rangeSelectionBackgroundColor: g.chip,
      ),

      timePickerTheme: TimePickerThemeData(
        backgroundColor: g.groundSolid,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),

      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(g.groundSolid),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: g.glassLine),
            ),
          ),
        ),
      ),

      badgeTheme: BadgeThemeData(backgroundColor: g.danger),
    );
  }
}

/// Every colour the Glass look uses, light and dark.
@immutable
class GlassColors extends ThemeExtension<GlassColors> {
  const GlassColors({
    required this.isDark,
    required this.ground,
    required this.groundSolid,
    required this.glass,
    required this.glassStrong,
    required this.glassLine,
    required this.glassHighlight,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.brand,
    required this.sky,
    required this.gold,
    required this.gold2,
    required this.goldInk,
    required this.chip,
    required this.line,
    required this.success,
    required this.successWash,
    required this.danger,
    required this.auroraA,
    required this.auroraB,
    required this.auroraC,
    required this.shadow,
    required this.goldGlass,
    required this.goldBorder,
    required this.goldGlow,
    required this.navyGlass,
    required this.navyBorder,
    required this.navyInk,
    required this.planGlass,
    required this.myBubble,
    required this.dangerGlass,
    required this.snack,
  });

  final bool isDark;

  /// The app background, under the aurora.
  final Color ground;

  /// Dialogs and sheets.
  final Color groundSolid;

  /// Card fill.
  final Color glass;

  /// Bars, sheets and menus.
  final Color glassStrong;

  /// The 1 px border of every glass surface.
  final Color glassLine;

  /// The 1 px light along a surface's top inside edge.
  final Color glassHighlight;

  /// Main text.
  final Color ink;

  /// Secondary text.
  final Color ink2;

  /// Hints and captions.
  final Color ink3;

  /// The "Batasari" wordmark.
  final Color brand;

  /// Links and icons.
  final Color sky;

  final Color gold;
  final Color gold2;

  /// Text on gold.
  final Color goldInk;

  /// A quiet fill.
  final Color chip;

  /// Dividers.
  final Color line;

  final Color success;

  /// The wash behind green pills.
  final Color successWash;

  final Color danger;

  final Color auroraA;
  final Color auroraB;
  final Color auroraC;

  final List<BoxShadow> shadow;

  /// Main actions.
  final LinearGradient goldGlass;
  final Color goldBorder;
  final Color goldGlow;

  /// Selected tabs, chips and segments; small buttons.
  final LinearGradient navyGlass;
  final Color navyBorder;

  /// Text on navy glass.
  final Color navyInk;

  /// The Plan a trip card.
  final LinearGradient planGlass;

  /// My own chat messages.
  final LinearGradient myBubble;

  /// Call 112.
  final LinearGradient dangerGlass;

  /// Snackbars float over moving content without a blur, so they are
  /// glassStrong made nearly opaque to stay readable.
  final Color snack;

  /// The softer shadow for cards in feeds and strips: 0 8 18.
  List<BoxShadow> get softShadow => [
    BoxShadow(
      offset: const Offset(0, 8),
      blurRadius: 18,
      color: isDark
          ? Colors.black.withValues(alpha: 0.35)
          : const Color(0xFF0D2350).withValues(alpha: 0.11),
    ),
  ];

  /// Bars, sheets and menus where there is no live blur (the website):
  /// nearly solid, so content scrolling under them doesn't show through
  /// sharp.
  Color get barFill => groundSolid.withValues(alpha: 0.94);

  /// The navy glass as one colour, for selected things drawn with a
  /// plain fill; text on it is [navyInk].
  Color get navyFill => navyGlass.colors.first;

  /// Gold at a whisper, for gold-tinted pills.
  Color get goldWash => gold.withValues(alpha: isDark ? 0.16 : 0.18);

  /// Sky at a whisper, for sky-tinted pills.
  Color get skyWash => sky.withValues(alpha: isDark ? 0.16 : 0.12);

  /// Danger at a whisper, for red-tinted notices.
  Color get dangerWash => danger.withValues(alpha: isDark ? 0.18 : 0.10);

  /// Orange, for "Requested" and pending states - dark enough in light
  /// mode to read at 4.5:1 on glass and on its own tint.
  Color get orange =>
      isDark ? const Color(0xFFFFB45C) : const Color(0xFF9F4F08);

  Color get orangeWash =>
      const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.16 : 0.14);

  static const _sh = Color(0xFF0D2350);

  static final GlassColors light = GlassColors(
    isDark: false,
    ground: const Color(0xFFE9EFF8),
    groundSolid: const Color(0xFFF6F9FE),
    glass: Colors.white.withValues(alpha: 0.52),
    glassStrong: Colors.white.withValues(alpha: 0.80),
    glassLine: Colors.white.withValues(alpha: 0.90),
    glassHighlight: Colors.white.withValues(alpha: 0.95),
    ink: const Color(0xFF0A1633),
    ink2: const Color(0xFF4A5776),
    ink3: const Color(0xFF56627D),
    brand: const Color(0xFF021F4D),
    sky: const Color(0xFF1D4ED8),
    gold: const Color(0xFFF7AE2B),
    gold2: const Color(0xFFEA8A0A),
    goldInk: const Color(0xFF231400),
    chip: const Color.fromRGBO(10, 22, 51, 0.06),
    line: const Color.fromRGBO(10, 22, 51, 0.08),
    success: const Color(0xFF066339),
    successWash: const Color(0xFF066339).withValues(alpha: 0.12),
    danger: const Color(0xFFDC2626),
    auroraA: const Color.fromRGBO(86, 145, 255, 0.55),
    auroraB: const Color.fromRGBO(255, 186, 90, 0.55),
    auroraC: const Color.fromRGBO(26, 64, 160, 0.28),
    shadow: [
      BoxShadow(
        offset: const Offset(0, 14),
        blurRadius: 34,
        color: _sh.withValues(alpha: 0.12),
      ),
      BoxShadow(
        offset: const Offset(0, 2),
        blurRadius: 6,
        color: _sh.withValues(alpha: 0.06),
      ),
    ],
    goldGlass: const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.fromRGBO(255, 196, 84, 0.80),
        Color.fromRGBO(234, 138, 10, 0.70),
      ],
    ),
    goldBorder: const Color.fromRGBO(255, 232, 180, 0.8),
    goldGlow: const Color.fromRGBO(234, 138, 10, 0.32),
    navyGlass: const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.fromRGBO(2, 31, 77, 0.82),
        Color.fromRGBO(29, 78, 216, 0.82),
      ],
    ),
    navyBorder: const Color.fromRGBO(170, 198, 255, 0.5),
    navyInk: Colors.white,
    planGlass: _planLight,
    myBubble: const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.fromRGBO(43, 91, 200, 0.80),
        Color.fromRGBO(2, 31, 77, 0.74),
      ],
    ),
    dangerGlass: _dangerLight,
    snack: Colors.white.withValues(alpha: 0.94),
  );

  static final GlassColors dark = GlassColors(
    isDark: true,
    ground: const Color(0xFF050B19),
    groundSolid: const Color(0xFF0A1226),
    glass: const Color.fromRGBO(20, 32, 64, 0.42),
    glassStrong: const Color.fromRGBO(14, 24, 52, 0.76),
    glassLine: Colors.white.withValues(alpha: 0.12),
    glassHighlight: Colors.white.withValues(alpha: 0.14),
    ink: const Color(0xFFF1F5FF),
    ink2: const Color(0xFFA9B6D4),
    ink3: const Color(0xFF7D8BAD),
    brand: const Color(0xFF9CC0FF),
    sky: const Color(0xFF6EA4FF),
    gold: const Color(0xFFFFC04D),
    gold2: const Color(0xFFF59E0B),
    goldInk: const Color(0xFF211300),
    chip: Colors.white.withValues(alpha: 0.07),
    line: Colors.white.withValues(alpha: 0.08),
    success: const Color(0xFF34D399),
    successWash: const Color(0xFF34D399).withValues(alpha: 0.14),
    danger: const Color(0xFFDC2626),
    auroraA: const Color.fromRGBO(45, 105, 230, 0.55),
    auroraB: const Color.fromRGBO(247, 166, 35, 0.26),
    auroraC: const Color.fromRGBO(30, 60, 150, 0.60),
    shadow: [
      BoxShadow(
        offset: const Offset(0, 18),
        blurRadius: 44,
        color: Colors.black.withValues(alpha: 0.5),
      ),
    ],
    goldGlass: const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.fromRGBO(255, 204, 102, 0.93),
        Color.fromRGBO(245, 158, 11, 0.84),
      ],
    ),
    goldBorder: const Color.fromRGBO(255, 230, 170, 0.7),
    goldGlow: const Color.fromRGBO(245, 158, 11, 0.32),
    navyGlass: const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.fromRGBO(241, 245, 255, 0.86),
        Color.fromRGBO(186, 206, 255, 0.62),
      ],
    ),
    navyBorder: Colors.white.withValues(alpha: 0.7),
    navyInk: const Color(0xFF06112A),
    planGlass: _plan,
    myBubble: const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.fromRGBO(61, 115, 230, 0.72),
        Color.fromRGBO(28, 60, 148, 0.68),
      ],
    ),
    dangerGlass: _danger,
    snack: const Color.fromRGBO(14, 24, 52, 0.96),
  );

  static const LinearGradient _plan = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color.fromRGBO(2, 31, 77, 0.80),
      Color.fromRGBO(31, 79, 168, 0.70),
      Color.fromRGBO(58, 120, 232, 0.60),
    ],
  );

  /// Light mode's plan glass: the same blues, deeper at the light end
  /// so white words on it read at 4.5:1 or better.
  static const LinearGradient _planLight = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color.fromRGBO(2, 31, 77, 0.84),
      Color.fromRGBO(27, 66, 150, 0.82),
      Color.fromRGBO(33, 85, 195, 0.84),
    ],
  );

  static const LinearGradient _danger = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color.fromRGBO(239, 68, 68, 0.82),
      Color.fromRGBO(185, 28, 28, 0.74),
    ],
  );

  /// Light mode's red glass, deeper for the same reason.
  static const LinearGradient _dangerLight = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color.fromRGBO(205, 35, 35, 0.92),
      Color.fromRGBO(153, 27, 27, 0.86),
    ],
  );

  @override
  GlassColors copyWith() => this;

  @override
  GlassColors lerp(ThemeExtension<GlassColors>? other, double t) {
    if (other is! GlassColors) return this;

    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    LinearGradient gr(LinearGradient a, LinearGradient b) =>
        LinearGradient.lerp(a, b, t)!;

    return GlassColors(
      isDark: t < 0.5 ? isDark : other.isDark,
      ground: c(ground, other.ground),
      groundSolid: c(groundSolid, other.groundSolid),
      glass: c(glass, other.glass),
      glassStrong: c(glassStrong, other.glassStrong),
      glassLine: c(glassLine, other.glassLine),
      glassHighlight: c(glassHighlight, other.glassHighlight),
      ink: c(ink, other.ink),
      ink2: c(ink2, other.ink2),
      ink3: c(ink3, other.ink3),
      brand: c(brand, other.brand),
      sky: c(sky, other.sky),
      gold: c(gold, other.gold),
      gold2: c(gold2, other.gold2),
      goldInk: c(goldInk, other.goldInk),
      chip: c(chip, other.chip),
      line: c(line, other.line),
      success: c(success, other.success),
      successWash: c(successWash, other.successWash),
      danger: c(danger, other.danger),
      auroraA: c(auroraA, other.auroraA),
      auroraB: c(auroraB, other.auroraB),
      auroraC: c(auroraC, other.auroraC),
      shadow: BoxShadow.lerpList(shadow, other.shadow, t) ?? other.shadow,
      goldGlass: gr(goldGlass, other.goldGlass),
      goldBorder: c(goldBorder, other.goldBorder),
      goldGlow: c(goldGlow, other.goldGlow),
      navyGlass: gr(navyGlass, other.navyGlass),
      navyBorder: c(navyBorder, other.navyBorder),
      navyInk: c(navyInk, other.navyInk),
      planGlass: gr(planGlass, other.planGlass),
      myBubble: gr(myBubble, other.myBubble),
      dangerGlass: gr(dangerGlass, other.dangerGlass),
      snack: c(snack, other.snack),
    );
  }
}

extension GlassContext on BuildContext {
  /// The Glass colours for the current light or dark mode.
  GlassColors get glass =>
      Theme.of(this).extension<GlassColors>() ?? GlassColors.light;
}
