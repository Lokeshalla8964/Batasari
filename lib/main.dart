import 'package:flutter/material.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'data/india_places.dart';
import 'routing/app_navigator.dart';
import 'routing/app_routes.dart';
import 'routing/payment_route_observer.dart';
import 'routing/url_strategy.dart';
import 'services/connect_service.dart';
import 'services/nearby_service.dart';
import 'services/appearance.dart';
import 'services/supabase_config.dart';
import 'services/verified_gate.dart';
import 'theme/app_theme.dart';
import 'widgets/support_chat_bubble.dart';
import 'widgets/web_layout.dart';
import 'services/premium_link.dart';
import 'services/live_location_service.dart';
import 'services/safe_mode_service.dart';
import 'services/session_watch.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Before runApp: the strategy decides how the first URL is read, so
  // setting it afterwards would mis-parse the path the app opened on.
  useCleanWebUrls();

  // Opened from the Android app's Premium button to pay on the website.
  PremiumLink.capture();

  // Light or dark, as chosen in Settings (light by default).
  // Before the first frame, so it doesn't flash the wrong one.
  await Appearance.load();

  // Wrapped: a failed init used to take the whole app down before
  // the first frame. The app still opens offline - it just cannot sign
  // anyone in, which AuthService reports plainly.
  try {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.publishableKey,
    );
  } catch (e) {
    debugPrint("Supabase init failed: $e");
  }

  // Not awaited: neither may hold up the first frame. Search offers the
  // hand-picked places until the full index is in, and Near you fetches
  // as before until its kept lists are read.
  IndiaPlaceIndex.load();
  NearbyService.restore();

  // A sign-in that ends on its own goes back to the start, saying so.
  try {
    SessionWatch.start();
  } catch (e) {
    debugPrint("SessionWatch.start: $e");
  }

  // Verified to connect: follows sign-in, resume and "You're verified".
  try {
    VerifiedGate.start();
  } catch (e) {
    debugPrint("VerifiedGate.start: $e");
  }

  // Safe Mode's saved choice, and live location that's still running
  // carrying on (supabase/v10).
  SafeModeService.load();
  try {
    LiveLocationService.watchSignIn();
  } catch (e) {
    debugPrint("LiveLocationService.watchSignIn: $e");
  }

  // "Online now" in Connect, while the app is open.
  try {
    OnlineNow.start();
  } catch (e) {
    debugPrint("OnlineNow.start: $e");
  }

  runApp(const Batasari());
}

class Batasari extends StatelessWidget {
  const Batasari({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: Appearance.mode,
      builder: (context, mode, _) => _app(mode),
    );
  }

  Widget _app(ThemeMode mode) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Batasari',
      // On a wide browser window every page except the main tabs is
      // centred at a reading width - see web_layout.dart.
      theme: AppTheme.light.copyWith(
        pageTransitionsTheme: webAwarePageTransitions(),
      ),
      // The Colour Editorial look in dark: as the phone is set, unless
      // Settings -> Appearance says otherwise.
      darkTheme: AppTheme.dark.copyWith(
        pageTransitionsTheme: webAwarePageTransitions(),
      ),
      themeMode: mode,
      navigatorKey: appNavigatorKey,
      navigatorObservers: [PaymentRouteObserver()],

      // "/" is the splash screen, which decides where the person
      // belongs; the tabs and the auth screens have their own URLs so
      // a refresh or a shared link lands somewhere real. See
      // AppRoutes.
      //
      // initialRoute is deliberately not set. It overrides the route
      // the platform started with - which on the web is the path in
      // the address bar - so pinning it to "/" would send someone who
      // opened /explore to the splash screen instead, defeating the
      // point of having URLs at all. Left unset, it defaults to
      // PlatformDispatcher.defaultRouteName: the browser's path on the
      // web, and "/" on Android and iOS.
      onGenerateRoute: AppRoutes.onGenerateRoute,
      // A family link opens on its own, with no splash screen under it
      // (AppRoutes.opensAlone); every other path as before.
      onGenerateInitialRoutes:
          AppRoutes.opensAlone(
            WidgetsBinding.instance.platformDispatcher.defaultRouteName,
          )
          ? AppRoutes.aloneRoutes
          : null,
      builder: (context, child) {
        return Stack(
          children: [
            child ?? const SizedBox.shrink(),
            const SupportChatBubble(),
          ],
        );
      },
    );
  }
}
