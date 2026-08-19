import 'package:flutter/material.dart';

import '../models/itinerary_day.dart';
import '../models/recommendation.dart';
import '../models/trip_plan.dart';
import '../utils/formatters.dart';

/// Turns a [TripPlan] into the day-by-day plan and the suggestions shown on
/// the results screen.
///
/// This is a local, deterministic stand-in for the trip service: the same plan
/// always produces the same itinerary, and nothing here talks to a network.
class TripGenerator {
  const TripGenerator._();

  /// Activity ideas keyed by the interest they belong to. The keys match the
  /// labels offered in the planner (minus their emoji).
  static const Map<String, List<String>> _activitiesByInterest = {
    "Beaches": [
      "Sunrise walk along the main beach",
      "Water sports session (kayaking / parasailing)",
      "Sunset at a quiet beach shack",
    ],
    "Mountains": [
      "Early drive up to the best viewpoint",
      "Picnic lunch at a mountain meadow",
      "Bonfire and stargazing after dark",
    ],
    "Nature": [
      "Morning visit to a nearby nature reserve",
      "Slow walk through the local gardens or falls",
      "Golden hour at a lakeside spot",
    ],
    "Trekking": [
      "Guided trek on a beginner-friendly trail",
      "Packed lunch at the summit",
      "Easy evening — stretch and rest the legs",
    ],
    "Shopping": [
      "Local market run for handicrafts",
      "Lunch at a café in the shopping district",
      "Evening at the night bazaar",
    ],
    "Nightlife": [
      "Late start — relaxed brunch",
      "Sunset drinks with a view",
      "Live music or a club night with the group",
    ],
    "Historical Places": [
      "Guided tour of the old town",
      "Museum stop after lunch",
      "Heritage walk as the crowds thin out",
    ],
    "Photography": [
      "Blue hour shoot at the best vantage point",
      "Street photography through the old quarter",
      "Sunset long exposures",
    ],
    "Food Tour": [
      "Breakfast where the locals eat",
      "Street food crawl with a guide",
      "Dinner at a signature regional restaurant",
    ],
    "Adventure": [
      "Adventure activity of the day (zip-line / rafting)",
      "Refuel with a hearty local lunch",
      "Sunset ride back to the stay",
    ],
    "Temples": [
      "Morning darshan at the main temple",
      "Walk the temple complex with a guide",
      "Evening aarti before dinner",
    ],
    "Family Fun": [
      "Family-friendly attraction in the morning",
      "Relaxed lunch with a play area nearby",
      "Boat ride or amusement park in the evening",
    ],
  };

  static const List<String> _defaultActivities = [
    "Explore the top sights with a local guide",
    "Lunch at a well-reviewed local spot",
    "Free evening to wander at your own pace",
  ];

  /// Interests as selected in the planner carry an emoji prefix
  /// ("🏖 Beaches"); this maps them back to the plain keys above.
  static List<String> _interestKeys(TripPlan plan) {
    return _activitiesByInterest.keys
        .where((key) => plan.interests.any((i) => i.contains(key)))
        .toList();
  }

  static List<ItineraryDay> buildItinerary(TripPlan plan) {
    final days = <ItineraryDay>[];
    final total = plan.durationDays;

    final arrival = <String>[
      "Depart ${plan.fromCity} by ${_transportLabel(plan)}",
      "Check in to your ${plan.stayPreference.toLowerCase()} in ${plan.destination}",
      "Easy evening — local dinner and an early night",
    ];

    if (total == 1) {
      days.add(
        ItineraryDay(
          dayNumber: 1,
          date: plan.departureDate,
          title: "${plan.destination} in a day",
          activities: [
            arrival.first,
            ..._themeActivities(plan, 0).take(2),
            "Head back to ${plan.fromCity}",
          ],
        ),
      );
      return days;
    }

    days.add(
      ItineraryDay(
        dayNumber: 1,
        date: plan.departureDate,
        title: "Arrival in ${plan.destination}",
        activities: arrival,
      ),
    );

    // Everything between arrival and departure gets a theme drawn from the
    // selected interests.
    for (var day = 2; day < total; day++) {
      final themeIndex = day - 2;

      days.add(
        ItineraryDay(
          dayNumber: day,
          date: plan.departureDate.add(Duration(days: day - 1)),
          title: _themeTitle(plan, themeIndex),
          activities: _themeActivities(plan, themeIndex),
        ),
      );
    }

    days.add(
      ItineraryDay(
        dayNumber: total,
        date: plan.returnDate,
        title: "Departure day",
        activities: [
          "Breakfast and check out",
          "Last stop for souvenirs",
          "Return to ${plan.fromCity} by ${_transportLabel(plan)}",
        ],
      ),
    );

    return days;
  }

  static String _themeTitle(TripPlan plan, int index) {
    final keys = _interestKeys(plan);
    if (keys.isEmpty) return "Discover ${plan.destination}";
    return "${keys[index % keys.length]} in ${plan.destination}";
  }

  static List<String> _themeActivities(TripPlan plan, int index) {
    final keys = _interestKeys(plan);
    if (keys.isEmpty) return _defaultActivities;
    return _activitiesByInterest[keys[index % keys.length]]!;
  }

  static String _transportLabel(TripPlan plan) {
    if (plan.transportPreference != "Cheapest Available") {
      return plan.transportPreference.toLowerCase();
    }
    // No preference given: pick what the transport budget realistically buys.
    if (plan.transportBudget >= 8000) return "flight";
    if (plan.transportBudget >= 2000) return "train";
    return "bus";
  }

  static IconData _transportIcon(String label) {
    switch (label) {
      case "flight":
        return Icons.flight;
      case "train":
        return Icons.train;
      case "car":
        return Icons.directions_car;
      default:
        return Icons.directions_bus;
    }
  }

  static List<Recommendation> buildRecommendations(TripPlan plan) {
    final transport = _transportLabel(plan);
    final stay = plan.stayPreference == "No Preference"
        ? _stayForBudget(plan.stayBudgetPerNight)
        : plan.stayPreference;

    final recommendations = <Recommendation>[
      Recommendation(
        category: "Stay",
        title: stay,
        subtitle:
            "${plan.nights == 0 ? "Day trip — no stay needed" : "${plan.nights} ${plan.nights == 1 ? "night" : "nights"}"} in ${plan.destination}",
        icon: Icons.hotel,
        priceHint: plan.nights == 0
            ? null
            : "${formatRupees(plan.stayBudgetPerNight)} / night",
      ),
      Recommendation(
        category: "Transport",
        title: "${transport[0].toUpperCase()}${transport.substring(1)}",
        subtitle: "${plan.fromCity} → ${plan.destination} and back",
        icon: _transportIcon(transport),
        priceHint: "${formatRupees(plan.transportBudget)} total",
      ),
      Recommendation(
        category: "Food",
        title: plan.foodPreference == "No Preference"
            ? "Local favourites"
            : "${plan.foodPreference} spots",
        subtitle: "Places to eat around ${plan.destination}",
        icon: Icons.restaurant,
        priceHint: "${formatRupees(plan.foodBudgetPerDay)} / day",
      ),
    ];

    final keys = _interestKeys(plan);
    recommendations.add(
      Recommendation(
        category: "Activities",
        title: keys.isEmpty ? "Top sights" : keys.first,
        subtitle: keys.isEmpty
            ? "The highlights of ${plan.destination}"
            : "Built around your interest in ${keys.first.toLowerCase()}",
        icon: Icons.local_activity,
        priceHint: "${formatRupees(plan.activitiesBudget)} set aside",
      ),
    );

    return recommendations;
  }

  static String _stayForBudget(int perNight) {
    if (perNight >= 8000) return "5-Star Hotel";
    if (perNight >= 5000) return "4-Star Hotel";
    if (perNight >= 2500) return "3-Star Hotel";
    if (perNight >= 1200) return "Budget Hotel";
    if (perNight >= 700) return "Homestay";
    return "Hostel";
  }
}
