import 'package:flutter/material.dart';

import 'onboarding_page.dart';

class PageTwo extends StatelessWidget {
  const PageTwo({super.key});

  @override
  Widget build(BuildContext context) {
    return const OnboardingPage(
      photo: "assets/images/destinations/warangal.jpg",
      place: "Warangal",
      step: 2,
      title: "Plan Amazing Trips",
      body:
          "Create or join trips with like-minded travelers and make unforgettable memories.",
    );
  }
}
