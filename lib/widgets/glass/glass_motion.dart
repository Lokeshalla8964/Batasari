import 'package:flutter/widgets.dart';

/// The Glass look's timings and curves, in one place.
class GlassMotion {
  GlassMotion._();

  /// A spring with a little overshoot: presses, sliding pills, menus.
  static const Curve spring = Cubic(0.34, 1.56, 0.64, 1);

  /// A soft landing: sections rising into place.
  static const Curve rise = Cubic(0.16, 1, 0.3, 1);

  static const Duration press = Duration(milliseconds: 350);
  static const Duration slide = Duration(milliseconds: 600);
  static const Duration menu = Duration(milliseconds: 320);
  static const Duration riseIn = Duration(milliseconds: 750);
  static const Duration riseStagger = Duration(milliseconds: 60);
  static const Duration popIn = Duration(milliseconds: 400);

  /// What every animation shrinks to when the phone asks for less
  /// motion ("Remove animations" on Android, "Reduce Motion" on iOS).
  static const Duration reducedFade = Duration(milliseconds: 150);

  /// True when the phone asks for less motion.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}
