import 'package:batasari/data/destination_data.dart';
import 'package:batasari/models/trip_estimate.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group("formatRupees", () {
    test("Indian grouping", () {
      expect(formatRupees(0), "₹0");
      expect(formatRupees(999), "₹999");
      expect(formatRupees(2990), "₹2,990");
      expect(formatRupees(123456), "₹1,23,456");
      expect(formatRupees(10000000), "₹1,00,00,000");
      expect(formatRupees(840.4), "₹840");
    });
  });

  group("roadKmBetween", () {
    test("Hyderabad to a guide uses the guide's road distance, both ways", () {
      expect(roadKmBetween("Hyderabad", "Tirupati"), 560);
      expect(roadKmBetween("Tirupati", "Hyderabad"), 560);
      expect(roadKmBetween("Secunderabad", "Araku Valley"), 620);
    });

    test("same place is zero, unknown is null", () {
      expect(roadKmBetween("Tirupati", "tirupati"), 0);
      expect(roadKmBetween("Hyderabad", "Nowhere Town"), isNull);
      expect(roadKmBetween("", "Tirupati"), isNull);
    });

    // Real road distances, so the straight-line estimate stays honest.
    void near(String from, String to, int road) {
      final km = roadKmBetween(from, to);
      expect(km, isNotNull, reason: "$from -> $to");
      expect(
        (km! - road).abs() / road,
        lessThan(0.2),
        reason: "$from -> $to: estimated $km, road is about $road",
      );
    }

    test("estimates from positions are within 20% of real roads", () {
      near("Hyderabad", "Bengaluru", 570);
      near("Hyderabad", "Chennai", 630);
      near("Bengaluru", "Mysuru", 145);
      near("Chennai", "Tirupati", 135);
      near("Hyderabad", "Vijayawada", 275);
      near("Visakhapatnam", "Araku Valley", 115);
      near("Bengaluru", "Chennai", 345);
      near("Mumbai", "Pune", 150);
    });

    test("other spellings and 'Place, State' work", () {
      expect(
        roadKmBetween("Bangalore", "Mysore"),
        roadKmBetween("Bengaluru", "Mysuru"),
      );
      expect(roadKmBetween("Hyderabad", "Tirupati, Andhra Pradesh"), 560);
      expect(roadKmBetween("Hyderabad", "Gulbarga"), 220);
    });
  });

  group("TripEstimate", () {
    const twoOfUs = TripEstimate(
      days: 2,
      travellers: 2,
      trainOneWay: 420,
      roadKm: 560,
    );

    test("nights and rooms", () {
      expect(twoOfUs.nights, 1);
      expect(twoOfUs.rooms, 1);
      expect(const TripEstimate(days: 3, travellers: 5).rooms, 3);
      expect(const TripEstimate(days: 1, travellers: 1).nights, 0);
    });

    test("every way is there and back, per person", () {
      expect(twoOfUs.wayPerPerson(TravelWay.train), 840);
      expect(twoOfUs.wayPerPerson(TravelWay.flight), isNull);
      expect(twoOfUs.busRange, (1232.0, 2240.0));
      expect(twoOfUs.wayPerPerson(TravelWay.bus), 1736);
      // 560 x 2 x Rs 8, one car, split two ways.
      expect(twoOfUs.wayPerPerson(TravelWay.car), 4480);
    });

    test("five people need two cars and three rooms", () {
      const five = TripEstimate(days: 2, travellers: 5, roadKm: 560);
      expect(
        five.wayPerPerson(TravelWay.car),
        closeTo(560 * 2 * 8 * 2 / 5, 0.01),
      );
      expect(five.stayPerPerson(1200), closeTo(1200 * 3 / 5, 0.01));
    });

    test("stay and food are the traveller's own budget, per person", () {
      // Rs 1,200 a night for the room, shared by two.
      expect(twoOfUs.stayPerPerson(1200), 600);
      expect(twoOfUs.stayPerPerson(4500), 2250);
      // Rs 500 a day, two days.
      expect(twoOfUs.foodPerPerson(500), 1000);
      expect(twoOfUs.localPerPerson, 500);
    });

    test("a day trip has no stay, even with a stay budget", () {
      const dayTrip = TripEstimate(days: 1, travellers: 2, roadKm: 80);
      expect(dayTrip.stayPerPerson(2500), 0);
      final lines = dayTrip.lines(stay: 2500, food: 500);
      expect(lines.any((l) => l.kind == CostKind.stay), isFalse);
      expect(lines.any((l) => l.kind == CostKind.food), isTrue);
    });

    test("the receipt says what was budgeted; nothing or zero is left out", () {
      final lines = twoOfUs.lines(stay: 2500, food: 900);
      expect(lines.map((l) => l.label), [
        "Stay · ₹2,500 a night",
        "Food · ₹900 a day",
      ]);

      expect(twoOfUs.lines(stay: 0, food: 0), isEmpty);
      expect(twoOfUs.lines(stay: null, food: null), isEmpty);
    });

    test("stations or airports out of town add the road there and back", () {
      const munnar = TripEstimate(
        days: 2,
        travellers: 2,
        trainOneWay: 420,
        flightOneWay: 3200,
        roadKm: 560,
        trainRoadKm: 45,
        flightRoadKm: 110,
      );

      // Rs 1.55 a km, there and back.
      expect(munnar.roadPartPerPerson(45), closeTo(139.5, 0.01));
      expect(munnar.wayPerPerson(TravelWay.train), closeTo(840 + 139.5, 0.01));
      expect(munnar.wayPerPerson(TravelWay.flight), closeTo(6400 + 341, 0.01));
      // The bus and car go all the way already.
      expect(munnar.wayPerPerson(TravelWay.bus), 1736);
      expect(munnar.roadPartPerPerson(null), 0);
      expect(munnar.roadPartPerPerson(0), 0);
    });

    test("next door is local: no bus or car", () {
      const local = TripEstimate(days: 1, travellers: 2, roadKm: 0);
      expect(local.isLocal, isTrue);
      expect(local.availableWays, isEmpty);
      expect(local.cheapestWay, isNull);
    });

    test("cheapest way, and what each style picks", () {
      const withFlight = TripEstimate(
        days: 2,
        travellers: 2,
        trainOneWay: 420,
        flightOneWay: 3200,
        roadKm: 560,
      );

      expect(withFlight.cheapestWay, TravelWay.train);
      expect(withFlight.wayFor(TripStyle.budget), TravelWay.train);
      expect(withFlight.wayFor(TripStyle.comfort), TravelWay.train);
      expect(withFlight.wayFor(TripStyle.premium), TravelWay.flight);

      expect(withFlight.styleOf(TravelWay.flight), TripStyle.premium);
      // Budget and Comfort both pick the train: the first is shown.
      expect(withFlight.styleOf(TravelWay.train), TripStyle.budget);
      expect(withFlight.styleOf(TravelWay.bus), isNull);
      expect(withFlight.styleOf(null), isNull);

      // No flight: Premium falls to the car, Comfort to the bus.
      const noFlight = TripEstimate(days: 2, travellers: 2, roadKm: 560);
      expect(noFlight.wayFor(TripStyle.premium), TravelWay.car);
      expect(noFlight.wayFor(TripStyle.comfort), TravelWay.bus);
    });

    test("only what's picked counts", () {
      final lines = twoOfUs.lines(
        way: TravelWay.train,
        stay: 1200,
        food: 500,
        local: true,
        tickets: 50,
      );

      final total = lines.fold<double>(0, (s, l) => s + l.perPerson);
      expect(total, 840 + 600 + 1000 + 500 + 50);

      final nothing = twoOfUs.lines();
      expect(nothing, isEmpty);
    });
  });

  group("planDays", () {
    final tirupati = destinations.firstWhere((d) => d.name == "Tirupati");

    test("splits the guide's places across the days, nearest first", () {
      final days = planDays(tirupati, 2);
      expect(days.length, 2);
      expect(days.expand((d) => d).length, tirupati.nearbyPlaces.length);
      expect(days.first.first.name, "Tirumala Temple");
    });

    test("never plans more days than the trip has", () {
      expect(planDays(tirupati, 1).length, 1);
      expect(
        planDays(tirupati, 10).length,
        lessThanOrEqualTo(tirupati.nearbyPlaces.length),
      );
    });
  });

  test("guideFor finds guides by name and alias", () {
    expect(guideFor("tirupati")?.name, "Tirupati");
    expect(guideFor("Kalaburagi")?.name, "Gulbarga");
    expect(guideFor("Goa"), isNull);
  });
}
