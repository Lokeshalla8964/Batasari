import 'package:flutter_test/flutter_test.dart';
import 'package:tripconnect/models/trip_plan.dart';
import 'package:tripconnect/services/trip_generator.dart';

TripPlan buildPlan({
  DateTime? departureDate,
  DateTime? returnDate,
  String transportPreference = "Train",
  String stayPreference = "Budget Hotel",
  List<String> interests = const ["🏖 Beaches", "🍜 Food Tour"],
}) {
  return TripPlan(
    fromCity: "Hyderabad",
    destination: "Goa",
    budget: "20000",
    departureDate: departureDate ?? DateTime(2026, 9, 10),
    returnDate: returnDate ?? DateTime(2026, 9, 14),
    tripType: "Friends",
    adults: 2,
    children: 0,
    infants: 0,
    stayPreference: stayPreference,
    transportPreference: transportPreference,
    foodPreference: "Veg",
    interests: interests,
  );
}

void main() {
  group("TripGenerator.buildItinerary", () {
    test("covers every day of the trip, in order", () {
      final plan = buildPlan();
      final itinerary = TripGenerator.buildItinerary(plan);

      expect(itinerary.length, plan.durationDays);
      expect(itinerary.first.dayNumber, 1);
      expect(itinerary.first.date, plan.departureDate);
      expect(itinerary.last.dayNumber, plan.durationDays);
      expect(itinerary.last.date, plan.returnDate);

      for (var i = 0; i < itinerary.length; i++) {
        expect(itinerary[i].dayNumber, i + 1);
        expect(itinerary[i].activities, isNotEmpty);
      }
    });

    test("opens with the outbound leg and closes with the return leg", () {
      final itinerary = TripGenerator.buildItinerary(buildPlan());

      expect(itinerary.first.title, contains("Goa"));
      expect(itinerary.first.activities.first, contains("Hyderabad"));
      expect(itinerary.last.title, "Departure day");
      expect(itinerary.last.activities.last, contains("Hyderabad"));
    });

    test("a same-day trip is a single day", () {
      final itinerary = TripGenerator.buildItinerary(
        buildPlan(
          departureDate: DateTime(2026, 9, 10),
          returnDate: DateTime(2026, 9, 10),
        ),
      );

      expect(itinerary.length, 1);
      expect(itinerary.single.dayNumber, 1);
    });

    test("themes the middle days around the selected interests", () {
      final itinerary = TripGenerator.buildItinerary(buildPlan());
      final middleTitles = itinerary
          .sublist(1, itinerary.length - 1)
          .map((day) => day.title)
          .toList();

      expect(middleTitles, isNotEmpty);
      expect(middleTitles.first, "Beaches in Goa");
      expect(middleTitles, contains("Food Tour in Goa"));
    });

    test("falls back to generic days when no interest is selected", () {
      final itinerary = TripGenerator.buildItinerary(
        buildPlan(interests: const []),
      );

      expect(itinerary[1].title, "Discover Goa");
    });

    test("picks a transport mode when the user has no preference", () {
      final itinerary = TripGenerator.buildItinerary(
        buildPlan(transportPreference: "Cheapest Available"),
      );

      // 30% of ₹20,000 is ₹6,000 — train money, not flight money.
      expect(itinerary.first.activities.first, contains("train"));
    });
  });

  group("TripGenerator.buildRecommendations", () {
    test("covers stay, transport, food and activities", () {
      final recommendations = TripGenerator.buildRecommendations(buildPlan());

      expect(recommendations.map((r) => r.category), [
        "Stay",
        "Transport",
        "Food",
        "Activities",
      ]);

      for (final recommendation in recommendations) {
        expect(recommendation.title, isNotEmpty);
        expect(recommendation.subtitle, isNotEmpty);
      }
    });

    test("suggests a stay that fits the per-night budget", () {
      final recommendations = TripGenerator.buildRecommendations(
        buildPlan(stayPreference: "No Preference"),
      );

      // ₹10,000 of stay budget over 4 nights is ₹2,500 a night.
      expect(recommendations.first.title, "3-Star Hotel");
      expect(recommendations.first.priceHint, "₹2,500 / night");
    });

    test("drops the nightly price for a day trip", () {
      final recommendations = TripGenerator.buildRecommendations(
        buildPlan(
          departureDate: DateTime(2026, 9, 10),
          returnDate: DateTime(2026, 9, 10),
        ),
      );

      expect(recommendations.first.priceHint, isNull);
      expect(recommendations.first.subtitle, contains("Day trip"));
    });
  });
}
