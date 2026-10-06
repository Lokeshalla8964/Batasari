import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../routing/app_routes.dart';
import '../theme/glass_theme.dart';

/// How the app lays itself out as a website on a wide browser window.
///
/// This replaced WebAppShell, which drew the whole app as a 460-pixel
/// phone column in the middle of the screen - fine as a stopgap, but on
/// a laptop it read as a phone app in a frame rather than a website.
/// Now, above [breakpoint]:
///
///  - the main tabs get a website header with the navigation across
///    the top (see HomeScreen), and their content is centred at a wide
///    measure, with Explore and Home using more columns;
///  - every other page (a destination, a trip, compare costs, sign in)
///    is centred at [pageWidth], a comfortable reading width, by
///    [WebPageTransitionsBuilder] - one place, instead of editing
///    thirty screens.
///
/// Below the breakpoint - phones, a narrow window - and in the Android
/// and iOS apps, nothing here changes anything.
class WebLayout {
  const WebLayout._();

  static const double breakpoint = 900;

  /// Main tabs: Home and Explore.
  static const double wideWidth = 1200;

  /// Every other page.
  static const double pageWidth = 960;

  /// Sign-in and the screens that follow it: a form, which reads best
  /// as a narrow centred column.
  static const double formWidth = 520;

  static bool isWide(BuildContext context) =>
      kIsWeb && MediaQuery.sizeOf(context).width >= breakpoint;
}

/// Centres [child] at [maxWidth] on a wide browser window, and tells it
/// (through MediaQuery) the width it really has, so screens that size
/// themselves from MediaQuery lay out for their column, not the window.
class WebWidth extends StatelessWidget {
  const WebWidth({super.key, required this.maxWidth, required this.child});

  final double maxWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!WebLayout.isWide(context)) return child;

    final media = MediaQuery.of(context);
    final width = media.size.width < maxWidth ? media.size.width : maxWidth;

    return Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: width,
        child: MediaQuery(
          data: media.copyWith(size: Size(width, media.size.height)),
          child: child,
        ),
      ),
    );
  }
}

/// Page transitions for the web build: a quick fade, as a website
/// would, and every page except the main tabs centred at
/// [WebLayout.pageWidth] on a wide window.
class WebPageTransitionsBuilder extends PageTransitionsBuilder {
  const WebPageTransitionsBuilder();

  /// Glass: a page opens by fading in and rising 10 px over 600 ms.
  @override
  Duration get transitionDuration => const Duration(milliseconds: 600);

  /// Routes that lay themselves out for the full window - the tabs,
  /// which have their own website header, and the splash screen.
  static bool _fullWidth(PageRoute<dynamic> route) {
    final name = route.settings.name;

    return name == AppRoutes.root ||
        name == AppRoutes.home ||
        name == AppRoutes.login ||
        AppRoutes.tabPaths.contains(name);
  }

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // Pages are see-through over the aurora, so the page being covered
    // fades out as the new one fades in and rises - otherwise the two
    // would show through each other.
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final opening = CurvedAnimation(parent: animation, curve: Curves.easeOut);
    final covered = CurvedAnimation(
      parent: secondaryAnimation,
      curve: const Interval(0, 0.4, curve: Curves.easeOut),
    );

    final faded = FadeTransition(
      opacity: opening,
      child: FadeTransition(
        opacity: ReverseAnimation(covered),
        child: reduced
            ? child
            : AnimatedBuilder(
                animation: opening,
                builder: (context, page) => Transform.translate(
                  offset: Offset(0, 10 * (1 - opening.value)),
                  child: page,
                ),
                child: child,
              ),
      ),
    );

    if (!WebLayout.isWide(context) || _fullWidth(route)) return faded;

    final name = route.settings.name ?? "";
    final form =
        name == AppRoutes.welcome || name.startsWith("${AppRoutes.login}/");

    // The sign-in code and account details: a centred card on the
    // page, the way a website shows a short form. (Sign-in itself lays
    // out its own side-by-side page - see LoginScreen.)
    if (form) {
      final size = MediaQuery.sizeOf(context);
      final height = (size.height - 96).clamp(420.0, 760.0);

      final g = context.glass;

      return Center(
        child: SizedBox(
          width: WebLayout.formWidth,
          height: height,
          child: Material(
            color: g.groundSolid,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
              side: BorderSide(color: g.glassLine),
            ),
            clipBehavior: Clip.antiAlias,
            child: MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(size: Size(WebLayout.formWidth, height)),
              child: faded,
            ),
          ),
        ),
      );
    }

    return WebWidth(
      maxWidth: WebLayout.pageWidth,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.symmetric(
            vertical: BorderSide(color: context.glass.line),
          ),
        ),
        child: faded,
      ),
    );
  }
}

/// The transitions theme for the whole app: [WebPageTransitionsBuilder]
/// on the web, Flutter's defaults everywhere else.
PageTransitionsTheme webAwarePageTransitions() {
  if (!kIsWeb) return const PageTransitionsTheme();

  return PageTransitionsTheme(
    builders: {
      for (final platform in TargetPlatform.values)
        platform: const WebPageTransitionsBuilder(),
    },
  );
}

/// One item in the website header's navigation.
class WebNavItem extends StatelessWidget {
  const WebNavItem({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;

    // The selected item sits on a navy glass pill, as the phone's tab
    // bar does.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: selected ? g.navyGlass : null,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? g.navyBorder : Colors.transparent,
          ),
        ),
        child: TextButton.icon(
          onPressed: onTap,
          icon: Icon(icon, size: 19),
          label: Text(label),
          style: TextButton.styleFrom(
            foregroundColor: selected ? g.navyInk : g.ink,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            textStyle: TextStyle(
              fontFamily: GlassTheme.body,
              fontSize: 15,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
