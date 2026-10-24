import 'package:batasari/data/day_activities.dart';
import 'package:batasari/models/day_plan_model.dart';
import 'package:batasari/services/nearby_service.dart';
import 'package:flutter_test/flutter_test.dart';

LivePlace _place(String kind, int metres) => LivePlace(
  id: "node/$metres",
  name: "$kind $metres",
  kind: kind,
  lat: 17.36,
  lng: 78.47,
  distanceM: metres,
  notable: false,
);

void main() {
  group("Times", () {
    test("read and written as on the stop", () {
      expect(minutesOfDay("9:00 AM"), 540);
      expect(minutesOfDay("12:30 PM"), 750);
      expect(minutesOfDay("12:05 AM"), 5);
      expect(minutesOfDay(" 7:45 pm "), 1185);
      expect(minutesOfDay("noon"), isNull);
      expect(minutesOfDay(null), isNull);

      expect(timeOfDay(540), "9:00 AM");
      expect(timeOfDay(750), "12:30 PM");
      expect(timeOfDay(5), "12:05 AM");
      expect(timeOfDay(24 * 60 + 30), "11:59 PM");
    });
  });

  group("Travel between stops", () {
    const charminar = DayStop(
      activity: "Photo walk",
      placeLat: 17.3616,
      placeLng: 78.4747,
    );
    const zoo = DayStop(activity: "Zoo", placeLat: 17.3506, placeLng: 78.4510);

    test("road a third longer than the line, at city speed", () {
      final t = StopTravel.between(charminar, zoo);
      // About 2.8 km straight, so about 3.6 km by road and 10 minutes.
      expect(t.metres, inInclusiveRange(3300, 3900));
      expect(t.minutes, inInclusiveRange(9, 11));
      expect(t.label, contains("km"));
    });

    test("never under 5 minutes; nothing without a place", () {
      const next = DayStop(
        activity: "Cafe hopping",
        placeLat: 17.3617,
        placeLng: 78.4748,
      );
      expect(StopTravel.between(charminar, next).minutes, 5);
      expect(StopTravel.between(charminar, next).label, endsWith(" m"));
      expect(
        StopTravel.between(charminar, const DayStop(activity: "Lunch")).minutes,
        0,
      );
    });
  });

  group("A stop", () {
    test("from the server, with my tick", () {
      final s = DayStop.fromJson({
        "id": "s1",
        "activity": "Zoo",
        "place_name": "Nehru Zoological Park",
        "place_lat": 17.35,
        "place_lng": "78.45",
        "place_ref": "wikidata/Q3348205",
        "start_time": "2:00 PM",
        "reached_at": "2026-10-20T08:35:00Z",
        "by_hand": false,
      });

      expect(s.hasPlace, isTrue);
      expect(s.placeLng, 78.45);
      expect(s.ticked, isTrue);
      expect(s.byHand, isFalse);
      expect(s.where, "Nehru Zoological Park");
    });

    test("saves words and a place - never links", () {
      const s = DayStop(
        activity: " Lunch ",
        placeName: "Hotel Shadab",
        placeLat: 17.36,
        placeLng: 78.47,
        placeRef: "node/1",
      );
      final saved = s.toSave();

      expect(saved.containsKey("id"), isFalse);
      expect(saved["activity"], "Lunch");
      expect(saved.keys, isNot(contains("website")));
      expect(saved.keys, isNot(contains("whatsapp")));
    });

    test("copyWith clears the place or the tick", () {
      final s = DayStop(
        activity: "Movie",
        placeName: "Prasads",
        placeLat: 17.4,
        placeLng: 78.4,
        reachedAt: DateTime(2026, 10, 20, 19, 30),
        byHand: true,
      );

      final noPlace = s.copyWith(clearPlace: true);
      expect(noPlace.hasPlace, isFalse);
      expect(noPlace.where, "Movie");

      expect(s.copyWith(clearReached: true).ticked, isFalse);
    });
  });

  group("My day plan", () {
    final plan = MyDayPlan.fromJson({
      "id": "t1",
      "city": "Hyderabad",
      "notes": "A day in the Old City",
      "trip_date": "2026-10-20",
      "visibility": "private",
      "with_who": "friends",
      "going": 3,
      "stops": [
        {
          "id": "a",
          "activity": "Temple visit",
          "reached_at": "2026-10-20T03:38:00Z",
        },
        {"id": "b", "activity": "Lunch"},
        {"id": "c", "activity": "Zoo"},
      ],
    });

    test("reads the server's plan", () {
      expect(plan.isPrivate, isTrue);
      expect(plan.withWho, "friends");
      expect(plan.title, "A day in the Old City");
      expect(plan.going, 3);
      expect(plan.date, DateTime(2026, 10, 20));
    });

    test("counts what's done and knows what's next", () {
      expect(plan.done, 1);
      expect(plan.next?.id, "b");

      final allDone = plan.withStops([
        for (final s in plan.stops) s.copyWith(reachedAt: DateTime.now()),
      ]);
      expect(allDone.done, 3);
      expect(allDone.next, isNull);
    });
  });

  group("Activities", () {
    test("found by the words people use", () {
      expect(
        DayActivities.search("wonderla"),
        contains("Amusement or water park"),
      );
      expect(DayActivities.search("biryani"), containsAll(["Lunch", "Dinner"]));
      expect(DayActivities.search("PVR"), contains("Movie"));
      expect(DayActivities.search("falls"), contains("Waterfall"));
      expect(DayActivities.search("z"), isEmpty);
    });

    test("every activity is in one group, once", () {
      final all = DayActivities.all;
      expect(all.toSet().length, all.length);
      expect(all, containsAll(["Boating", "Zoo", "Caves", "Breakfast"]));
    });

    test("shown only where the city has the place", () {
      // Lists not known yet: shown.
      expect(DayActivities.isThere("Zoo", {}), isTrue);

      // The fun list came without a zoo: hidden.
      expect(
        DayActivities.isThere("Zoo", {
          "fun": [_place("Amusement park", 900)],
        }),
        isFalse,
      );

      // With one: shown.
      expect(
        DayActivities.isThere("Zoo", {
          "fun": [_place("Zoo", 4000)],
        }),
        isTrue,
      );

      // Lunch is everywhere.
      expect(DayActivities.isThere("Lunch", {"food": const []}), isTrue);
    });

    test("a stop's places: the right kind, nearest first", () {
      final places = DayActivities.placesFor("Movie", [
        _place("Cinema", 5000),
        _place("Mall", 100),
        _place("Cinema", 800),
      ]);

      expect(places.map((p) => p.distanceM), [800, 5000]);
    });

    test("Temple visit: every temple from Temples, the famous ones first", () {
      expect(DayActivities.sources["Temple visit"]?.$1, "temples");

      final famous = LivePlace(
        id: "wikidata/Q2",
        name: "Birla Mandir",
        kind: "Temple",
        lat: 17.40,
        lng: 78.46,
        distanceM: 4200,
        notable: true,
      );

      final places = DayActivities.placesFor("Temple visit", [
        _place("Temple", 300),
        famous,
        _place("Gurudwara", 900),
        _place("Mosque", 100),
      ]);

      expect(places.map((p) => p.name), [
        "Birla Mandir",
        "Temple 300",
        "Gurudwara 900",
      ]);
    });
  });
}
