import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemNavigator;

import '../screens/auth/login_screen.dart';
import '../screens/home/home_screen.dart';
import '../screens/onboarding/onboarding_screen.dart';
import '../screens/splash/splash_screen.dart';
import '../screens/plan/plan_link_screen.dart';
import '../screens/safety/safe_link_screen.dart';

/// The URLs the app answers to in a browser.
///
/// Every screen in this app is reached by pushing a MaterialPageRoute
/// with constructor arguments, which works and is worth leaving alone.
/// It does mean the browser only ever saw one URL - "/" - and that has
/// three consequences on the web that it does not have on a phone:
///
///   - Refreshing threw the person back to the splash screen, whatever
///     they were looking at.
///   - A URL copied out of the address bar and sent to a friend opened
///     the app at the beginning, not at what was being shared.
///   - The marketing site had no way to link into the app beyond its
///     front door, which is most of the point of having both.
///
/// What this adds is deliberately small: the screens someone can
/// legitimately *arrive* at get a URL. Everything deeper - a trip, a
/// seat map, checkout - stays imperative, because those screens are
/// reached by making choices, and a URL for one is a promise the app
/// cannot keep yet (it has no way to rebuild the state behind it).
///
/// So this is not a router. It is a front door with more than one key.
class AppRoutes {
  const AppRoutes._();

  /// Decides between onboarding and Home based on the stored session.
  static const String root = "/";

  static const String home = "/home";

  /// Which main tab is showing - the tabs live in one route, so a route
  /// observer can't tell them apart. Dari's button shows on Home only.
  static final ValueNotifier<String> currentTabPath = ValueNotifier(home);
  static const String explore = "/explore";
  static const String connect = "/connect";
  static const String trips = "/trips";
  static const String chat = "/chat";

  static const String login = "/login";

  /// The start of a private live-location link: /safe/<link>.
  static const String safeLink = "/safe/";

  /// A private day plan's link: /plan/<code> (supabase/v13).
  static const String planLink = "/plan/";
  static const String welcome = "/welcome";

  /// The sign-in code and the new-account details screens. Pushed, not
  /// generated from a URL - named so the web layout keeps them at the
  /// same narrow width as sign-in (see web_layout.dart).
  static const String loginCode = "/login/code";
  static const String loginDetails = "/login/details";

  /// In the order HomeScreen's bottom navigation shows them, because
  /// the index into this list *is* the tab index.
  static const List<String> tabPaths = <String>[
    home,
    explore,
    connect,
    trips,
    chat,
  ];

  static Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    final path = settings.name ?? root;

    final tab = tabPaths.indexOf(path);

    if (tab != -1) {
      return _page(HomeScreen(initialTab: tab), settings);
    }

    // A traveller's private live-location link, opened by family - no
    // sign-in (supabase/v10).
    if (path.startsWith(safeLink)) {
      return _page(
        SafeLinkScreen(token: path.substring(safeLink.length)),
        settings,
      );
    }

    // A private day plan, from its link.
    if (path.startsWith(planLink)) {
      return _page(
        PlanLinkScreen(code: path.substring(planLink.length)),
        settings,
      );
    }

    switch (path) {
      case login:
        return _page(const LoginScreen(), settings);

      case welcome:
        return _page(const OnboardingScreen(), settings);

      case root:
        return _page(const SplashScreen(), settings);
    }

    // An unknown path - a stale link, or a typo. The splash screen
    // already knows how to decide where someone belongs, so send them
    // through it rather than showing a 404 for a URL that may simply
    // be from a version of the app that has moved on.
    return _page(const SplashScreen(), const RouteSettings(name: root));
  }

  /// Whether the app opening at [route] shows that page on its own: a
  /// family link (safeLink). Flutter would put the splash screen under
  /// it, and the splash moves whatever is on top along to Home - so
  /// family would never see where the traveller is.
  static bool opensAlone(String route) =>
      route.startsWith(safeLink) || route.startsWith(planLink);

  /// The page alone, for MaterialApp.onGenerateInitialRoutes.
  static List<Route<dynamic>> aloneRoutes(String route) => [
    onGenerateRoute(RouteSettings(name: route))!,
  ];

  static MaterialPageRoute<dynamic> _page(
    Widget child,
    RouteSettings settings,
  ) {
    return MaterialPageRoute<dynamic>(
      builder: (_) => child,
      settings: settings,
    );
  }

  /// Points the address bar at [path] without touching the navigation
  /// stack.
  ///
  /// Used when the tab changes. The tabs are an IndexedStack inside a
  /// single route, not routes themselves, so there is nothing to push -
  /// but the URL should still say where you are, or copying it sends
  /// your friend somewhere you are not.
  ///
  /// replace: true on purpose. Adding a history entry per tab tap would
  /// mean the browser's Back button walks back through every tab you
  /// touched before it leaves the app, which is not what Back means to
  /// anyone.
  static void syncBrowserUrl(String path) {
    currentTabPath.value = path;

    if (!kIsWeb) {
      return;
    }

    SystemNavigator.routeInformationUpdated(
      uri: Uri.parse(path),
      replace: true,
    );
  }
}
