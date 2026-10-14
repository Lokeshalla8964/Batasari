import 'package:batasari/models/companion_trip_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test("every day-out activity is in one group; Something else comes last", () {
    final grouped = [
      for (final (_, items) in CompanionTrip.activityGroups) ...items,
    ];

    // No activity twice, none left out (the database check allows
    // exactly CompanionTrip.activities - see supabase v11, item 19).
    expect(grouped.toSet().length, grouped.length);
    expect({...grouped, "Something else"}, CompanionTrip.activities.toSet());
    expect(CompanionTrip.activities.last, "Something else");
    expect(CompanionTrip.activityGroups.map((g) => g.$1), [
      "Fun",
      "Food",
      "Chill",
      "Active",
      "Explore",
    ]);
  });

  test("the plans already posted keep their activity", () {
    for (final old in [
      "Roam the city",
      "Shopping",
      "Movie",
      "Food walk",
      "Cafe hopping",
      "Sports",
      "Event or concert",
      "Something else",
    ]) {
      expect(CompanionTrip.activities, contains(old));
    }
  });

  test("a new activity names the plan on its card", () {
    CompanionTrip plan(String? activity) => CompanionTrip.fromJson({
      "id": "p1",
      "creator_id": "u1",
      "category": CompanionTrip.cityPlansCategory,
      "activity": activity,
      "city": "Hyderabad",
      "trip_date": "2026-10-20",
      "spots_total": 4,
      "spots_filled": 0,
      "status": "open",
    });

    expect(plan("Go-karting").headline, "Go-karting in Hyderabad");
    expect(plan("Temple visit").headline, "Temple visit in Hyderabad");
    expect(plan("Something else").headline, "Day out in Hyderabad");
  });
}
