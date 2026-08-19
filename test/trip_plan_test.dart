import 'package:flutter_test/flutter_test.dart';
import 'package:tripconnect/models/trip_plan.dart';
import 'package:tripconnect/utils/formatters.dart';

TripPlan buildPlan({
  String budget = "7000",
  DateTime? departureDate,
  DateTime? returnDate,
  int adults = 1,
  int children = 0,
  int infants = 0,
  List<String> interests = const [],
}) {
  return TripPlan(
    fromCity: "Hyderabad",
    destination: "Goa",
    budget: budget,
    departureDate: departureDate ?? DateTime(2026, 9, 10),
    returnDate: returnDate ?? DateTime(2026, 9, 13),
    tripType: "Friends",
    adults: adults,
    children: children,
    infants: infants,
    stayPreference: "Budget Hotel",
    transportPreference: "Train",
    foodPreference: "Veg",
    interests: interests,
  );
}

void main() {
  group("TripPlan", () {
    test("parses the budget and never throws on junk input", () {
      expect(buildPlan(budget: "7000").budgetAmount, 7000);
      expect(buildPlan(budget: " 7,000 ").budgetAmount, 7000);
      expect(buildPlan(budget: "").budgetAmount, 0);
      expect(buildPlan(budget: "abc").budgetAmount, 0);
    });

    test("counts both travel days", () {
      expect(
        buildPlan(
          departureDate: DateTime(2026, 9, 10),
          returnDate: DateTime(2026, 9, 13),
        ).durationDays,
        4,
      );

      expect(
        buildPlan(
          departureDate: DateTime(2026, 9, 10),
          returnDate: DateTime(2026, 9, 10),
        ).durationDays,
        1,
      );
    });

    test("a same-day trip has no nights", () {
      final plan = buildPlan(
        departureDate: DateTime(2026, 9, 10),
        returnDate: DateTime(2026, 9, 10),
      );

      expect(plan.nights, 0);
      expect(plan.stayBudgetPerNight, plan.stayBudget);
    });

    test("budget breakdown always adds back up to the total", () {
      for (final budget in ["7000", "6667", "1", "0", "99999999"]) {
        final plan = buildPlan(budget: budget);

        expect(
          plan.transportBudget +
              plan.stayBudget +
              plan.foodBudget +
              plan.activitiesBudget,
          plan.budgetAmount,
          reason: "breakdown must sum to the budget for $budget",
        );

        expect(plan.activitiesBudget, greaterThanOrEqualTo(0));
      }
    });

    test("splits a round budget by the expected shares", () {
      final plan = buildPlan(budget: "7000");

      expect(plan.transportBudget, 2100);
      expect(plan.stayBudget, 3500);
      expect(plan.foodBudget, 1050);
      expect(plan.activitiesBudget, 350);
    });

    test("labels travellers, skipping the empty groups", () {
      expect(buildPlan().travellersLabel, "1 Adult");
      expect(
        buildPlan(adults: 2, children: 1, infants: 1).travellersLabel,
        "2 Adults, 1 Child, 1 Infant",
      );
      expect(
        buildPlan(adults: 2, children: 3).travellersLabel,
        "2 Adults, 3 Children",
      );
    });

    test("interests cannot be mutated after the plan is built", () {
      final interests = ["🏖 Beaches"];
      final plan = buildPlan(interests: interests);

      interests.add("🥾 Trekking");

      expect(plan.interests, ["🏖 Beaches"]);
      expect(() => plan.interests.add("🎉 Nightlife"), throwsUnsupportedError);
    });
  });

  group("formatters", () {
    test("groups rupees the Indian way", () {
      expect(formatRupees(0), "₹0");
      expect(formatRupees(500), "₹500");
      expect(formatRupees(7000), "₹7,000");
      expect(formatRupees(105000), "₹1,05,000");
      expect(formatRupees(12345678), "₹1,23,45,678");
    });

    test("formats dates", () {
      expect(formatDate(DateTime(2026, 8, 19)), "19 Aug 2026");
      expect(formatShortDate(DateTime(2026, 8, 19)), "19/8/2026");
    });
  });
}
