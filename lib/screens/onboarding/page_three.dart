import 'package:flutter/material.dart';

import 'onboarding_page.dart';

class PageThree extends StatelessWidget {
  const PageThree({super.key});

  @override
  Widget build(BuildContext context) {
    return const OnboardingPage(
      photo: "assets/images/destinations/ananthagiri.jpg",
      place: "Ananthagiri Hills",
      step: 3,
      title: "Travel Safely",
      body:
          "SOS, live location sharing, women safety features, emergency contacts, and AI assistance for every journey.",
    );
  }
}
