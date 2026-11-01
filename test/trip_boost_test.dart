import 'package:batasari/models/companion_trip_model.dart';
import 'package:batasari/services/companion_trip_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// Trip boost (Premium, v19): a member's own trip at the top of the trip
/// lists for 24 hours, marked Boosted.

CompanionTrip _trip(String id, String date, {String? boostedUntil}) => CompanionTrip.fromJson({
  "id": id,
  "creator_id": "c-$id",
  "category": "Weekend Trips",
  "city": "Hyderabad",
  "destination": "Araku",
  "trip_date": date,
  "spots_total": 4,
  "spots_filled": 1,
  "status": "open",
  "created_at": "2026-11-01T10:00:00Z",
  "boosted_until": boostedUntil,
});

void main() {
  final now = DateTime.utc(2026, 11, 1, 12).toLocal();

  test("a trip knows when it is boosted", () {
    expect(_trip("a", "2026-11-05", boostedUntil: "2026-11-02T10:00:00Z").isBoosted(now), isTrue);
    expect(_trip("b", "2026-11-05", boostedUntil: "2026-11-01T10:00:00Z").isBoosted(now), isFalse);
    expect(_trip("c", "2026-11-05").isBoosted(now), isFalse);
  });

  test("boosted trips first; each group keeps its order", () {
    final trips = [
      _trip("soon", "2026-11-03"),
      _trip("later-boosted", "2026-11-20", boostedUntil: "2026-11-02T10:00:00Z"),
      _trip("next", "2026-11-04"),
      _trip("old-boost", "2026-11-05", boostedUntil: "2026-10-30T10:00:00Z"),
      _trip("also-boosted", "2026-11-25", boostedUntil: "2026-11-02T09:00:00Z"),
    ];

    expect(
      CompanionTripService.boostedFirst(trips, now).map((t) => t.id).toList(),
      ["later-boosted", "also-boosted", "soon", "next", "old-boost"],
    );
  });

  test("the boost survives a copy (stops, the creator's profile)", () {
    final boosted = _trip("a", "2026-11-05", boostedUntil: "2026-11-02T10:00:00Z");

    expect(boosted.withStops(const []).isBoosted(now), isTrue);
    expect(boosted.withCreatorProfile(name: "Asha").isBoosted(now), isTrue);
  });
}
