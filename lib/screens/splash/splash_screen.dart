import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'dart:async';
import '../../routing/app_routes.dart';
import '../../services/auth_service.dart';
import '../home/home_page.dart';
import '../home/home_screen.dart';
import '../onboarding/onboarding_screen.dart';
import '../../theme/look.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();

    // Home's trips, posts and squads start loading now, so Home opens on
    // them instead of a spinner.
    if (AuthService.isSignedIn || kIsWeb) HomePage.prefetch();

    // A website doesn't hold visitors on a splash screen, and the app
    // only long enough to see whose it is: it used to wait two seconds
    // on every launch.
    Timer(Duration(milliseconds: kIsWeb ? 150 : 700), () {
      if (!mounted) {
        return;
      }

      // Opened at an address of its own - a shared link to Explore, the
      // website's Sign in - that page is on top of this one: leave it,
      // and step out from under it. Replacing "the current page" used to
      // replace that page with Home, so every such link opened Home
      // (found checking every screen, 21 Oct 2026).
      final route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) {
        Navigator.of(context).removeRoute(route);
        return;
      }

      // Supabase restores a stored session during initialize(), so by
      // now this is the real answer.
      final signedIn = AuthService.isSignedIn;

      // On the web there are no intro slides: a visitor lands on Home
      // like on any website, and signs in when they want to do
      // something. The Android and iOS apps keep the introduction.
      final home = signedIn || kIsWeb;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          settings: RouteSettings(
            name: home ? AppRoutes.home : AppRoutes.welcome,
          ),
          builder: (_) => home ? const HomeScreen() : const OnboardingScreen(),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // The brand navy in light and dark alike: the first screen of the
      // app matches the mark, and the white mark always shows on it.
      backgroundColor: const Color(0xFF02204D),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // White variant: the mark is navy, which would disappear
            // against this background.
            const Image(
              image: AssetImage("assets/brand/logo_white.png"),
              width: 104,
              filterQuality: FilterQuality.high,
            ),
            const SizedBox(height: 24),
            Text("Batasari", style: LookText.heading(42, color: Colors.white)),
            const SizedBox(height: 10),
            Text(
              "Travel Together. Travel Better.",
              style: LookText.hint(
                size: 18,
                color: Colors.white.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 44),
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
