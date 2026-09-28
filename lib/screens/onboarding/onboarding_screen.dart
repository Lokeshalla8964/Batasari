import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../auth/login_screen.dart';
import '../home/home_screen.dart';
import 'page_one.dart';
import 'page_two.dart';
import 'page_three.dart';
import '../../routing/app_routes.dart';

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

          Padding(
            padding: const EdgeInsets.all(20),
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 55),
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
              child: Text(
                currentPage == 2 ? "Get Started" : "Next",
                style: const TextStyle(fontSize: 18),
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
