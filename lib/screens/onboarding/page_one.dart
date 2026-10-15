import 'package:flutter/material.dart';

import 'onboarding_page.dart';

class PageOne extends StatelessWidget {
  const PageOne({super.key});

  @override
  Widget build(BuildContext context) {
    return const OnboardingPage(
      photo: "assets/images/destinations/araku.jpg",
      place: "Araku Valley",
      step: 1,
      title: "Find Travel Partners",
      body: "Meet verified travelers and explore the world together safely.",
    );
  }
}
