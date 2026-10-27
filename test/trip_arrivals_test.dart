import 'package:batasari/models/companion_trip_model.dart';
import 'package:batasari/services/trip_arrivals.dart';
import 'package:flutter_test/flutter_test.dart';

/// Which trips count towards "Trips completed", on which days, and
/// where the phone has to be (Lokesh, 27 Oct 2026: only when the
/// traveller was really there; hangouts in the city never count).
CompanionTrip _trip({
  String category = "Weekend Trips",
  String city = "Hyderabad",
  String? destination = "Gandikota",
  required DateTime date,
  DateTime? returnDate,
}) => CompanionTrip(
  id: "t1",
  creatorId: "me",
  category: category,
  city: city,
  destination: destination,
  tripDate: date,
  returnDate: returnDate,
  transportCost: 0,
  hotelCost: 0,
  spotsTotal: 4,
  spotsFilled: 0,
  status: "open",
  createdAt: DateTime(2026, 10, 1),
);

void main() {
  final today = DateTime(2026, 10, 30);

  group("a trip somewhere", () {
    test("a weekend trip with a destination counts", () {
      expect(TripArrivals.countsAsTrip(_trip(date: today)), isTrue);
    });

    test("a day out in the city doesn't", () {
      final dayOut = _trip(
        date: today,
        category: CompanionTrip.cityPlansCategory,
        destination: null,
      );
      expect(TripArrivals.countsAsTrip(dayOut), isFalse);
    });

    test("Hidden Gems doesn't", () {
      final gems = _trip(
        date: today,
        category: "Hidden Gems",
        destination: null,
      );
      expect(TripArrivals.countsAsTrip(gems), isFalse);
    });

    test("a blank destination doesn't", () {
      expect(
        TripArrivals.countsAsTrip(_trip(date: today, destination: "  ")),
        isFalse,
      );
    });
  });

  group("the trip's days", () {
    test("a one-day trip: that day only, whatever the time", () {
      final trip = _trip(date: today);
      expect(
        TripArrivals.onTripDay(trip, DateTime(2026, 10, 30, 23, 59)),
        isTrue,
      );
      expect(TripArrivals.onTripDay(trip, DateTime(2026, 10, 29)), isFalse);
      expect(TripArrivals.onTripDay(trip, DateTime(2026, 10, 31)), isFalse);
    });

    test("a trip over a weekend: first day to last", () {
      final trip = _trip(date: today, returnDate: DateTime(2026, 11, 1));
      expect(TripArrivals.onTripDay(trip, DateTime(2026, 10, 30)), isTrue);
      expect(TripArrivals.onTripDay(trip, DateTime(2026, 10, 31)), isTrue);
      expect(TripArrivals.onTripDay(trip, DateTime(2026, 11, 1)), isTrue);
      expect(TripArrivals.onTripDay(trip, DateTime(2026, 11, 2)), isFalse);
    });
  });

  group("away from where it starts", () {
    test("Hyderabad to Gandikota is a trip", () {
      expect(TripArrivals.isAway(_trip(date: today)), isTrue);
    });

    test("to your own city isn't", () {
      expect(
        TripArrivals.isAway(_trip(date: today, destination: "Hyderabad")),
        isFalse,
      );
    });

    test("to somewhere in it isn't", () {
      final oldCity = _trip(date: today, destination: "Hyderabad Old City");
      expect(TripArrivals.isAway(oldCity), isFalse);

      final twin = _trip(
        date: today,
        city: "Secunderabad",
        destination: "Hyderabad",
      );
      expect(TripArrivals.isAway(twin), isFalse);
    });

    test("a destination the map doesn't know can't be checked", () {
      expect(
        TripArrivals.isAway(_trip(date: today, destination: "Nowhereville")),
        isFalse,
      );
    });

    test("a start the map doesn't know: a known, different place will do", () {
      expect(
        TripArrivals.isAway(_trip(date: today, city: "Some Village")),
        isTrue,
      );
    });
  });

  group("at the destination", () {
    final trip = _trip(date: today);

    test("at Gandikota, or around it", () {
      expect(TripArrivals.isThere(trip, 14.81, 78.29), isTrue);
      // About 10 km north.
      expect(TripArrivals.isThere(trip, 14.90, 78.29), isTrue);
    });

    test("40 km off, or still at home, isn't there", () {
      expect(TripArrivals.isThere(trip, 15.17, 78.29), isFalse);
      expect(TripArrivals.isThere(trip, 17.39, 78.49), isFalse);
    });
  });
}
