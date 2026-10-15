import 'package:flutter/material.dart';

/// The Colour Editorial look - themes 2 and 4 mixed, approved by Lokesh on
/// 2026-10-14 for the app and the website, in light and dark.
///
/// From theme 2 (Premium Colour): a light page, rounded cards (24) and
/// photos (20), pill buttons, and every place carries a deep colour taken
/// from its photo (place_colours.dart). From theme 4 (Editorial): headings
/// in Batasari Display (Playfair Display), text in General Sans, hairline
/// rules above sections, italic serif hints and small-caps labels.
///
/// Colour lock: vermilion ([accent]) only for a screen's main button and
/// small labels; navy for text emphasis and selected states; place colours
/// only on place content. In dark, the page is near-black, selected states
/// turn into light pills, and the logo is white.
///
/// Every screen reads its colours from here, through `context.look`, so
/// light and dark both work.
@immutable
class Look extends ThemeExtension<Look> {
  const Look({
    required this.brightness,
    required this.canvas,
    required this.surface,
    required this.raised,
    required this.ink,
    required this.soft,
    required this.faint,
    required this.rule,
    required this.navy,
    required this.onNavy,
    required this.brand,
    required this.brandSoft,
    required this.accent,
    required this.onAccent,
    required this.wash,
    required this.success,
    required this.danger,
    required this.gold,
    required this.shadow,
  });

  final Brightness brightness;

  /// The page, behind everything.
  final Color canvas;

  /// Cards, sheets and the tab bar.
  final Color surface;

  /// A step up from a card: chips, inputs, quiet buttons.
  final Color raised;

  /// Text.
  final Color ink;

  /// Second-line text: meta, hints, captions.
  final Color soft;

  /// Placeholders and disabled things.
  final Color faint;

  /// Hairlines between and above sections.
  final Color rule;

  /// Selected states, links and the brand. In dark it is a light tone, so
  /// a selected chip becomes a light pill.
  final Color navy;
  final Color onNavy;

  /// A deep navy card or band with white text on it: stays deep in dark,
  /// where [navy] turns light. [brandSoft] is its gradient's far end.
  final Color brand;
  final Color brandSoft;

  /// Vermilion: a screen's main button, and small labels.
  final Color accent;
  final Color onAccent;

  /// A tinted background for highlighted rows and notes.
  final Color wash;

  final Color success;
  final Color danger;

  /// What Premium buys. Not decoration.
  final Color gold;

  /// Under cards in light; in dark, cards sit on a hairline instead.
  final List<BoxShadow> shadow;

  bool get isDark => brightness == Brightness.dark;

  static const light = Look(
    brightness: Brightness.light,
    canvas: Color(0xFFF4F5F8),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFF1F3F7),
    ink: Color(0xFF0E1726),
    soft: Color(0xFF5C6372),
    faint: Color(0xFF9AA1AE),
    rule: Color(0xFFDFE2E8),
    navy: Color(0xFF02204D),
    onNavy: Color(0xFFFFFFFF),
    brand: Color(0xFF02204D),
    brandSoft: Color(0xFF17458F),
    accent: Color(0xFFD9412B),
    onAccent: Color(0xFFFFFFFF),
    wash: Color(0xFFEDF1F8),
    success: Color(0xFF1F7A55),
    danger: Color(0xFFC8372D),
    gold: Color(0xFFC07F17),
    shadow: [
      BoxShadow(
        color: Color(0x120E1726),
        blurRadius: 26,
        offset: Offset(0, 10),
      ),
    ],
  );

  static const dark = Look(
    brightness: Brightness.dark,
    canvas: Color(0xFF0B0F17),
    surface: Color(0xFF151B26),
    raised: Color(0xFF1D2431),
    ink: Color(0xFFEEF1F6),
    soft: Color(0xFF9DA6B5),
    faint: Color(0xFF677184),
    rule: Color(0xFF2A3242),
    navy: Color(0xFFE7ECF5),
    onNavy: Color(0xFF0B0F17),
    brand: Color(0xFF1B2D52),
    brandSoft: Color(0xFF2A4475),
    accent: Color(0xFFEF5A42),
    onAccent: Color(0xFFFFFFFF),
    wash: Color(0xFF1A2333),
    success: Color(0xFF45C08A),
    danger: Color(0xFFF2705E),
    gold: Color(0xFFE5A83E),
    shadow: [],
  );

  @override
  Look copyWith({
    Brightness? brightness,
    Color? canvas,
    Color? surface,
    Color? raised,
    Color? ink,
    Color? soft,
    Color? faint,
    Color? rule,
    Color? navy,
    Color? onNavy,
    Color? brand,
    Color? brandSoft,
    Color? accent,
    Color? onAccent,
    Color? wash,
    Color? success,
    Color? danger,
    Color? gold,
    List<BoxShadow>? shadow,
  }) {
    return Look(
      brightness: brightness ?? this.brightness,
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      raised: raised ?? this.raised,
      ink: ink ?? this.ink,
      soft: soft ?? this.soft,
      faint: faint ?? this.faint,
      rule: rule ?? this.rule,
      navy: navy ?? this.navy,
      onNavy: onNavy ?? this.onNavy,
      brand: brand ?? this.brand,
      brandSoft: brandSoft ?? this.brandSoft,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      wash: wash ?? this.wash,
      success: success ?? this.success,
      danger: danger ?? this.danger,
      gold: gold ?? this.gold,
      shadow: shadow ?? this.shadow,
    );
  }

  @override
  Look lerp(Look? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return Look(
      brightness: t < 0.5 ? brightness : other.brightness,
      canvas: c(canvas, other.canvas),
      surface: c(surface, other.surface),
      raised: c(raised, other.raised),
      ink: c(ink, other.ink),
      soft: c(soft, other.soft),
      faint: c(faint, other.faint),
      rule: c(rule, other.rule),
      navy: c(navy, other.navy),
      onNavy: c(onNavy, other.onNavy),
      brand: c(brand, other.brand),
      brandSoft: c(brandSoft, other.brandSoft),
      accent: c(accent, other.accent),
      onAccent: c(onAccent, other.onAccent),
      wash: c(wash, other.wash),
      success: c(success, other.success),
      danger: c(danger, other.danger),
      gold: c(gold, other.gold),
      shadow: t < 0.5 ? shadow : other.shadow,
    );
  }

  /// A card's paint: white on a soft shadow in light, a hairline in dark.
  BoxDecoration card({double radius = 24, Color? color}) => BoxDecoration(
    color: color ?? surface,
    borderRadius: BorderRadius.circular(radius),
    boxShadow: isDark ? null : shadow,
    border: isDark ? Border.all(color: rule) : null,
  );
}

/// The two typefaces and the look's three special styles.
abstract final class LookText {
  /// Batasari Display (Playfair Display): headings and hints.
  static const display = "Batasari Display";

  /// General Sans: everything else.
  static const text = "General Sans";

  /// A magazine heading.
  static TextStyle heading(double size, {Color? color, double height = 1.1}) =>
      TextStyle(
        fontFamily: display,
        fontSize: size,
        fontWeight: FontWeight.w700,
        height: height,
        letterSpacing: -0.2,
        color: color,
      );

  /// The italic serif line under a heading: "Leaving Friday to Sunday."
  static TextStyle hint({Color? color, double size = 15}) => TextStyle(
    fontFamily: display,
    fontStyle: FontStyle.italic,
    fontWeight: FontWeight.w600,
    fontSize: size,
    height: 1.3,
    color: color,
  );

  /// Small capitals: "ORGANISED BY", "WHO CAN JOIN". Write the words in
  /// capitals; the spacing comes from here.
  static TextStyle caps({Color? color, double size = 11}) => TextStyle(
    fontFamily: text,
    fontWeight: FontWeight.w600,
    fontSize: size,
    letterSpacing: size * 0.14,
    height: 1.2,
    color: color,
  );
}

extension LookOf on BuildContext {
  /// The look in force here: light or dark.
  Look get look => Theme.of(this).extension<Look>() ?? Look.light;
}
