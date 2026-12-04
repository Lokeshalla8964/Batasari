// flutter test test/trip_cost_split_test.dart
//
// How a trip's cost divides between the people who go (Lokesh's notes,
// 3 Dec 2026: "per person cost and for all the split... built carefully
// and very logically, no mistakes in it"). One rule for Plan a trip and
// for a posted trip, so the two always agree.

import 'package:batasari/models/companion_trip_model.dart';
import 'package:batasari/models/trip_estimate.dart';
import 'package:flutter_test/flutter_test.dart';

CompanionTrip trip({
  double transport = 0,
  double hotel = 0,
  double each = 0,
  double room = 0,
  double car = 0,
  int spots = 3,
  int filled = 0,
  String status = "open",
}) => CompanionTrip(
  id: "t",
  creatorId: "c",
  category: "Weekend Trips",
  city: "Hyderabad",
  destination: "Goa",
  tripDate: DateTime(2026, 12, 20),
  transportCost: transport,
  hotelCost: hotel,
  costEach: each,
  roomCost: room,
  carCost: car,
  spotsTotal: spots,
  spotsFilled: filled,
  status: status,
  createdAt: DateTime(2026, 12, 3),
);

void main() {
  group("CostSplit", () {
    // A train ticket and food of ₹3,000 each; a room at ₹3,000 a night
    // for two nights, two to a room.
    const goa = CostSplit(each: 3000, room: 6000);

    test("own costs stay the same, a room is shared two to a room", () {
      expect(goa.perPersonFor(1), 9000);
      expect(goa.perPersonFor(2), 6000);
      // Three need two rooms: each pays a third of both.
      expect(goa.perPersonFor(3), 7000);
      expect(goa.perPersonFor(4), 6000);
      expect(goa.perPersonFor(5), closeTo(6600, 0.01));
    });

    test("the total is everyone's own costs and everything shared", () {
      expect(goa.totalFor(1), 9000);
      expect(goa.totalFor(4), 24000);
      for (var n = 1; n <= 20; n++) {
        expect(goa.totalFor(n), closeTo(goa.perPersonFor(n) * n, 0.001));
      }
    });

    test("a car is four to a car, a fifth person means a second car", () {
      // Hyderabad to Tirupati, 560 km, at ₹8 a km there and back.
      const car = CostSplit(car: 8960);

      expect(car.perPersonFor(1), 8960);
      expect(car.perPersonFor(2), 4480);
      expect(car.perPersonFor(4), 2240);
      expect(car.perPersonFor(5), closeTo(17920 / 5, 0.001));
    });

    test("a booking for the group is split however many go", () {
      const villa = CostSplit(fixed: 12000);

      expect(villa.perPersonFor(1), 12000);
      expect(villa.perPersonFor(3), 4000);
      expect(villa.perPersonFor(6), 2000);
    });

    test("nothing shared is the same for everyone, however many go", () {
      const tickets = CostSplit(each: 2500);

      expect(tickets.isEven, isTrue);
      expect(tickets.perPersonFor(1), 2500);
      expect(tickets.perPersonFor(9), 2500);
      expect(goa.isEven, isFalse);
      expect(const CostSplit().isEmpty, isTrue);
    });

    test("never divides by nobody", () {
      expect(goa.perPersonFor(0), goa.perPersonFor(1));
      expect(goa.shareFor(-2), goa.shareFor(1));
    });
  });

  group("TripEstimate.split", () {
    // Every way and every number going: the split comes to the plan's
    // own receipt lines.
    for (final way in [TravelWay.train, TravelWay.bus, TravelWay.car, null]) {
      test("agrees with the plan's lines - ${way?.label ?? "no travel"}", () {
        for (var n = 1; n <= 12; n++) {
          final est = TripEstimate(
            days: 3,
            travellers: n,
            trainOneWay: 640,
            roadKm: 560,
          );
          final lines = est.lines(
            way: way,
            stay: 2500,
            food: 600,
            tickets: 150,
          );
          final sum = lines.fold<double>(0, (s, l) => s + l.perPerson);
          final split = est.split(
            way: way,
            stay: 2500,
            food: 600,
            tickets: 150,
          );

          expect(split.perPersonFor(n), closeTo(sum, 0.001), reason: "$n going");
        }
      });
    }

    test("own costs are the ticket, food and entry - the car is shared", () {
      const est = TripEstimate(
        days: 2,
        travellers: 4,
        trainOneWay: 600,
        roadKm: 560,
      );

      final byTrain = est.split(way: TravelWay.train, stay: 3000, food: 500);
      expect(byTrain.each, 1200 + 1000);
      expect(byTrain.room, 3000);
      expect(byTrain.car, 0);

      final byCar = est.split(way: TravelWay.car, tickets: 100);
      expect(byCar.each, 100);
      expect(byCar.car, 560 * 2 * TripRates.carPerKm);
    });

    test("a day trip has no room to share", () {
      const est = TripEstimate(days: 1, travellers: 2, roadKm: 120);

      expect(est.split(stay: 4000).room, 0);
    });
  });

  group("A posted trip", () {
    test("from a plan for four: the plan's figure once four are going", () {
      const est = TripEstimate(
        days: 3,
        travellers: 4,
        trainOneWay: 640,
        roadKm: 560,
      );
      final lines = est.lines(way: TravelWay.train, stay: 2500, food: 600);
      final planned = lines.fold<double>(0, (s, l) => s + l.perPerson);
      final split = est.split(way: TravelWay.train, stay: 2500, food: 600);

      final posted = trip(
        each: split.each,
        room: split.room,
        spots: 3,
        filled: 3,
      );

      expect(posted.going, 4);
      expect(posted.costPerPerson, closeTo(planned, 0.001));
    });

    test("each figure moves as people join - never four tickets each", () {
      // Own costs ₹3,000 (a ₹1,200 return ticket and food), a room
      // ₹6,000 for the stay. Posted alone, it used to show the group's
      // four tickets as one person's cost.
      final alone = trip(each: 3000, room: 6000);
      final two = trip(each: 3000, room: 6000, filled: 1);
      final full = trip(each: 3000, room: 6000, filled: 3);

      expect(alone.costPerPerson, 9000);
      expect(two.costPerPerson, 6000);
      expect(full.costPerPerson, 6000);
    });

    test("someone deciding to join sees the figure with them in", () {
      final alone = trip(each: 3000, room: 6000);

      expect(alone.costIfYouJoin, 6000);

      final manual = trip(transport: 4000, hotel: 6000);
      expect(manual.costPerPerson, 10000);
      expect(manual.costIfYouJoin, 5000);

      // A full trip has no room for them: what each pays now.
      final full = trip(each: 3000, room: 6000, filled: 3);
      expect(full.canJoin, 0);
      expect(full.costIfYouJoin, full.costPerPerson);
    });

    test("paying the organiser covers only what's shared", () {
      final posted = trip(each: 3000, room: 6000, filled: 1);

      // Their own ticket and food are theirs to pay; half the room is
      // the organiser's to collect.
      expect(posted.sharePerPerson, 3000);
      expect(posted.costPerPerson, 6000);

      final manual = trip(transport: 4000, hotel: 6000, filled: 1);
      expect(manual.sharePerPerson, manual.costPerPerson);
    });

    test("a trip posted without a plan works as before", () {
      final manual = trip(transport: 1500, hotel: 4500, filled: 2);

      expect(manual.hasPlanCosts, isFalse);
      expect(manual.costPerPerson, 2000);
    });

    test("reads the plan's costs, and older rows without them", () {
      final row = {
        "id": "t",
        "creator_id": "c",
        "category": "Weekend Trips",
        "city": "Hyderabad",
        "trip_date": "2026-12-20",
        "transport_cost": 0,
        "hotel_cost": "0",
        "cost_each": "3000",
        "room_cost": 6000,
        "car_cost": 0,
        "spots_total": 3,
        "spots_filled": 1,
        "status": "open",
      };

      final posted = CompanionTrip.fromJson(row);
      expect(posted.costEach, 3000);
      expect(posted.roomCost, 6000);
      expect(posted.hasPlanCosts, isTrue);
      expect(posted.costPerPerson, 6000);

      final older = CompanionTrip.fromJson(
        Map.of(row)
          ..remove("cost_each")
          ..remove("room_cost")
          ..remove("car_cost"),
      );
      expect(older.hasPlanCosts, isFalse);
      expect(older.costPerPerson, 0);
    });
  });
}
