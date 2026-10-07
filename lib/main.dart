import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'data/india_places.dart';
import 'routing/app_navigator.dart';
import 'routing/app_routes.dart';
import 'routing/payment_route_observer.dart';
import 'routing/url_strategy.dart';
import 'services/nearby_service.dart';
import 'services/supabase_config.dart';
import 'theme/glass_theme.dart';
import 'theme/theme_choice.dart';
import 'services/verified_gate.dart';
import 'widgets/support_chat_bubble.dart';
import 'widgets/glass/aurora_background.dart';
import 'widgets/web_layout.dart';
import 'services/premium_link.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Before runApp: the strategy decides how the first URL is read, so
  // setting it afterwards would mis-parse the path the app opened on.
  useCleanWebUrls();

  // Opened from the Android app's Premium button to pay on the website.
  PremiumLink.capture();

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

  // The Glass fonts' licences, shown wherever the app lists licences.
  LicenseRegistry.addLicense(() async* {
    for (final font in const ["BricolageGrotesque", "PlusJakartaSans"]) {
      final text = await rootBundle.loadString(
        "assets/fonts/licenses/$font-OFL.txt",
      );
      yield LicenseEntryWithLineBreaks([font], text);
    }
  });

  // Light, dark or the same as the phone, as picked in Settings.
  await ThemeChoice.load();

  // Verified to connect: follows sign-in, resume and "You're verified".
  try {
    VerifiedGate.start();
  } catch (e) {
    debugPrint("VerifiedGate.start: $e");
  }

  runApp(const Batasari());
}

class Batasari extends StatelessWidget {
  const Batasari({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeChoice.mode,
      builder: (context, themeMode, _) => _app(themeMode),
    );
  }

  Widget _app(ThemeMode themeMode) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Batasari',
      // On a wide browser window every page except the main tabs is
      // centred at a reading width - see web_layout.dart.
      //
      // Glass is the only design; light or dark follows the phone unless
      // Settings > Appearance says otherwise.
      theme: GlassTheme.light.copyWith(
        pageTransitionsTheme: webAwarePageTransitions(),
      ),
      darkTheme: GlassTheme.dark.copyWith(
        pageTransitionsTheme: webAwarePageTransitions(),
      ),
      themeMode: themeMode,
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
      // The aurora sits once behind the whole app; every page is see-
      // through over it.
      builder: (context, child) {
        return AuroraBackground(
          child: Stack(
            children: [
              child ?? const SizedBox.shrink(),
              const SupportChatBubble(),
            ],
          ),
        );
      },
    );
  }
}
