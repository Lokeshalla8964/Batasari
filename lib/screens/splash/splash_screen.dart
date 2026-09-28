import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'dart:async';
import '../../routing/app_routes.dart';
import '../../services/auth_service.dart';
import '../home/home_screen.dart';
import '../onboarding/onboarding_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();

    // A website doesn't hold visitors on a splash screen.
    Timer(Duration(milliseconds: kIsWeb ? 150 : 2000), () {
      if (!mounted) {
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
      // Brand navy rather than the old generic Material blue, so the
      // first screen of the app matches the mark and the rest of the
      // identity.
      backgroundColor: const Color(0xFF132A4C),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            // White variant: the mark is navy, which would disappear
            // against this background.
            Image(
              image: AssetImage("assets/brand/logo_white.png"),
              width: 110,
              filterQuality: FilterQuality.high,
            ),
            SizedBox(height: 22),
            Text(
              "Batasari",
              style: TextStyle(
                color: Colors.white,
                fontSize: 34,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 10),
            Text(
              "Travel Together. Travel Better.",
              style: TextStyle(color: Colors.white70, fontSize: 18),
            ),
            SizedBox(height: 40),
            CircularProgressIndicator(color: Colors.white),
          ],
        ),
      ),
    );
  }
}
