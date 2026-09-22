import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Keeps the app readable when it is opened in a browser window.
///
/// Every screen in this app was laid out for a phone: cards, list rows
/// and body text all take whatever width they are given. On a phone
/// that is 400 logical pixels and the design works. Maximised on a
/// desktop monitor it is 1900, and the same screens become a single
/// column of text stretched across a metre of glass - a line of trip
/// description running the full width, a bottom navigation bar with
/// its five icons spread so far apart they stop reading as a group.
///
/// Nothing is broken, exactly. It just looks like a phone app that
/// nobody checked in a browser, which is the impression app.
/// batasariapp.com currently gives.
///
/// The fix that does not mean relaying out thirty screens is to stop
/// giving them the extra width. Above the breakpoint the app renders
/// in a centred column of phone width, on a backdrop, with the frame
/// edges drawn - so the narrow column reads as a deliberate app
/// surface rather than a page that failed to fill.
///
/// WHY NOT A DESKTOP LAYOUT
/// ------------------------
/// Because a real one is a different product: a two-pane explore
/// screen, a wider trip dashboard, a table where the phone has cards.
/// That is worth building for the screens people actually land on
/// from search, and this widget is deliberately not a substitute for
/// it. It is the thing that makes the web build presentable today,
/// screen by screen, without pretending those layouts exist.
class WebAppShell extends StatelessWidget {
  const WebAppShell({super.key, required this.child});

  final Widget child;

  /// Below this, the window is close enough to a phone that the
  /// existing layouts are already right - a narrow browser, a tablet
  /// in portrait, a phone. Constraining here would letterbox a screen
  /// that has nothing wrong with it.
  static const double _breakpoint = 720;

  /// Roughly a large phone. Wide enough that nothing in the existing
  /// screens wraps differently from how it was designed, narrow enough
  /// that body text keeps a comfortable measure.
  static const double _appWidth = 460;

  @override
  Widget build(BuildContext context) {
    // Android and iOS are the platforms these layouts were drawn for.
    // Nothing here should apply to them.
    if (!kIsWeb) {
      return child;
    }

    final media = MediaQuery.of(context);

    if (media.size.width < _breakpoint) {
      return child;
    }

    return ColoredBox(
      color: const Color(0xFFEDEFF5),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _appWidth),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppTheme.background,
              border: Border.symmetric(
                vertical: BorderSide(color: AppTheme.line),
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 24,
                  offset: Offset(0, 4),
                ),
              ],
            ),

            // The screens inside ask MediaQuery how wide they are -
            // compare_transport_screen switches layout on it. Without
            // this override they would be told the width of the whole
            // window and lay out for a space they were not given.
            child: MediaQuery(
              data: media.copyWith(
                size: Size(_appWidth, media.size.height),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
