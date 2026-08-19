import 'package:flutter/material.dart';

import '../models/trip_plan.dart';
import '../services/trip_generator.dart';
import '../widgets/book_trip_button.dart';
import '../widgets/itinerary_card.dart';
import '../widgets/recommendation_card.dart';
import '../widgets/trip_header_card.dart';
import '../widgets/trip_summary_card.dart';

class TripResultsScreen extends StatelessWidget {
  final TripPlan plan;

  const TripResultsScreen({super.key, required this.plan});

  @override
  Widget build(BuildContext context) {
    final itinerary = TripGenerator.buildItinerary(plan);
    final recommendations = TripGenerator.buildRecommendations(plan);

    return Scaffold(
      appBar: AppBar(title: const Text("Trip Results"), centerTitle: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TripHeaderCard(plan: plan),

            const SizedBox(height: 25),

            TripSummaryCard(plan: plan),

            const SizedBox(height: 25),

            const _SectionTitle("🗺 Your Itinerary"),

            const SizedBox(height: 12),

            for (final day in itinerary)
              ItineraryCard(day: day, initiallyExpanded: day.dayNumber == 1),

            const SizedBox(height: 15),

            const _SectionTitle("✨ Recommendations"),

            const SizedBox(height: 12),

            for (final recommendation in recommendations)
              RecommendationCard(recommendation: recommendation),

            const SizedBox(height: 20),

            BookTripButton(plan: plan),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;

  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
    );
  }
}
