import 'package:flutter/foundation.dart' show kIsWeb;

/// How much live effect the glass draws.
///
/// On the web every blurred pane and every moving background frame makes
/// the browser re-render the whole page, and on phones that made
/// scrolling stutter. So the website draws the same glass without live
/// blur (bars and labels are a little more solid instead) and without
/// ambient motion (the aurora stands still, photos don't drift, the
/// avatar doesn't pulse). Colours, shapes and layout are the same; the
/// Android app keeps every effect.
abstract final class GlassPerf {
  /// True on the web.
  static const bool lite = kIsWeb;
}
