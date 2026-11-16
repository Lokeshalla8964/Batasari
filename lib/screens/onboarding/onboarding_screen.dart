import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../auth/login_screen.dart';
import '../home/home_screen.dart';
import 'page_one.dart';
import 'page_two.dart';
import 'page_three.dart';
import '../../routing/app_routes.dart';
import '../../theme/look.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();

  int currentPage = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: PageView(
              controller: _controller,
              onPageChanged: (index) {
                setState(() {
                  currentPage = index;
                });
              },
              children: const [PageOne(), PageTwo(), PageThree()],
            ),
          ),

          // Where you are in the three pages.
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 3; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == currentPage ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == currentPage
                          ? context.look.navy
                          : context.look.rule,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
              ],
            ),
          ),

          // Above the phone's own navigation buttons: since 1.0.17 the
          // app draws under them on every Android version, and this
          // button sat half under Back / Home / Recents - the first
          // screen a new person sees (every_screen_layout_test, 14 Nov).
          SafeArea(
            top: false,
            minimum: const EdgeInsets.only(bottom: 20),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 54),
                ),
                onPressed: () {
                  if (currentPage < 2) {
                    _controller.nextPage(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeInOut,
                    );
                  } else {
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                    );
                  }
                },
                child: Text(currentPage == 2 ? "Get Started" : "Next"),
              ),
            ),
          ),

          // Web only.
          //
          // On the web a stranger follows a link to a bus route and is
          // asked for their email before being shown a single fare -
          // so they leave. Someone who has installed the Android app
          // has already decided to be here, and signing in up front is
          // what keeps their trips, groups and bookings attached to an
          // account from the first tap. The gate stays there.
          if (kIsWeb)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextButton(
                onPressed: () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      settings: const RouteSettings(name: AppRoutes.home),
                      builder: (_) => const HomeScreen(),
                    ),
                  );
                },
                child: const Text("Look around first"),
              ),
            ),
        ],
      ),
    );
  }
}
