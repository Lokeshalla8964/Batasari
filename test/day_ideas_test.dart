import 'dart:convert';

import 'package:batasari/data/day_activities.dart';
import 'package:batasari/data/day_ideas.dart';
import 'package:batasari/services/nearby_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Ready-made days (Lokesh, 24 Oct 2026: "Plan a day for all those
// go-kartings, whatever in it, give them"): sensible days, filled with
// real places near the stop before.

Map<String, dynamic> _place(
  String name,
  String kind,
  double lat,
  double lng, {
  bool notable = false,
}) => {
  "id": "node/${name.hashCode.abs()}",
  "name": name,
  "kind": kind,
  "lat": lat,
  "lng": lng,
  "distanceM": 0,
  "notable": notable,
};

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {"content-type": "application/json; charset=utf-8"},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group("the ideas", () {
    test("every stop is a real activity, once, at times that go forward", () {
      final titles = <String>{};

      for (final idea in DayIdeas.all) {
        expect(titles.add(idea.title), isTrue, reason: idea.title);

        final activities = [for (final s in idea.stops) s.$1];
        expect(DayActivities.all, containsAll(activities), reason: idea.title);
        expect(
          activities.toSet().length,
          activities.length,
          reason: idea.title,
        );

        for (var i = 1; i < idea.stops.length; i++) {
          expect(
            idea.stops[i].$2,
            greaterThan(idea.stops[i - 1].$2),
            reason: idea.title,
          );
        }
      }

      expect(
        DayIdeas.all.first.line,
        "Go-karting · Lunch · Bowling or gaming · Dinner",
      );
    });

    test("shown only where every stop's kind of place is in the city", () {
      final funAndGames = DayIdeas.all.firstWhere(
        (i) => i.title == "Fun and games",
      );
      LivePlace fun(String kind) => LivePlace(
        id: "node/$kind",
        name: kind,
        kind: kind,
        lat: 17.4,
        lng: 78.4,
        distanceM: 1000,
        notable: false,
      );

      // Lists not known yet: shown.
      expect(DayIdeas.fits(funAndGames, {}), isTrue);

      // A Fun list without go-karting: not shown.
      expect(
        DayIdeas.fits(funAndGames, {
          "fun": [fun("Bowling")],
        }),
        isFalse,
      );

      expect(
        DayIdeas.fits(funAndGames, {
          "fun": [fun("Go-karting"), fun("Bowling")],
        }),
        isTrue,
      );
    });
  });

  group("a whole day", () {
    late Map<String, int> asked;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      NearbyService.forget();
      asked = {};

      NearbyService.client = MockClient((request) async {
        final category = request.url.queryParameters["category"] ?? "";
        asked[category] = (asked[category] ?? 0) + 1;

        return _json({
          "success": true,
          "attribution": "© OpenStreetMap contributors",
          "places": switch (category) {
            // The track nearer the middle of the city is 26 km from the
            // only bowling alley; the other is 3 km from it.
            "fun" => [
              _place("Track 9 Go-Karting", "Go-karting", 17.2403, 78.4294),
              _place("Speed Arena Karting", "Go-karting", 17.4400, 78.3489),
              _place("Strike Zone Bowling", "Bowling", 17.4648, 78.3640),
            ],
            "food" => [
              _place("Kart Side Meals", "Restaurant", 17.4405, 78.3495),
              _place("Bowl Side Bites", "Restaurant", 17.4650, 78.3645),
            ],
            _ => [],
          },
        });
      });
    });

    tearDown(() => NearbyService.client = null);

    test(
      "go-karting and bowling close together, each meal by the stop before",
      () async {
        final found = <int, String?>{};

        await DayIdeas.fill(
          ["Go-karting", "Lunch", "Bowling or gaming", "Dinner"],
          cityLat: 17.36,
          cityLng: 78.47,
          onPlace: (i, p) => found[i] = p?.name,
        );

        expect(found, {
          0: "Speed Arena Karting",
          2: "Strike Zone Bowling",
          1: "Kart Side Meals",
          3: "Bowl Side Bites",
        });

        // The city's Fun list once, for both city-wide stops.
        expect(asked["fun"], 1);
      },
    );

    test("a meal first thing goes by the stop after it", () async {
      final found = <int, String?>{};

      await DayIdeas.fill(
        ["Lunch", "Go-karting"],
        cityLat: 17.44,
        cityLng: 78.349,
        onPlace: (i, p) => found[i] = p?.name,
      );

      expect(found[1], "Speed Arena Karting");
      expect(found[0], "Kart Side Meals");
    });
  });

  group("a place for each stop", () {
    late List<Uri> asked;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      NearbyService.forget();
      asked = [];

      NearbyService.client = MockClient((request) async {
        asked.add(request.url);
        final category = request.url.queryParameters["category"];

        return _json({
          "success": true,
          "attribution": "© OpenStreetMap contributors",
          "places": switch (category) {
            "food" => [
              _place("Corner Tiffins", "Restaurant", 17.4401, 78.3801),
              _place(
                "Paradise Biryani",
                "Restaurant",
                17.4420,
                78.3820,
                notable: true,
              ),
              _place(
                "Far Famous Mess",
                "Restaurant",
                17.4900,
                78.3800,
                notable: true,
              ),
            ],
            "temples" => [
              _place("Street Shrine Temple", "Temple", 17.4401, 78.3801),
              _place("Birla Mandir", "Temple", 17.4062, 78.4691, notable: true),
              _place("Old Mosque", "Mosque", 17.4402, 78.3802),
            ],
            "fun" => [
              _place("Pitstop - Go Karting", "Go-karting", 17.4500, 78.3900),
              _place(
                "Wonderla",
                "Amusement park",
                17.2195,
                78.6290,
                notable: true,
              ),
            ],
            _ => [],
          },
        });
      });
    });

    tearDown(() => NearbyService.client = null);

    test("lunch: a famous place close by, else the nearest", () async {
      final lunch = await DayIdeas.placeFor("Lunch", lat: 17.44, lng: 78.38);

      // Paradise is famous and 300 m away; the mess is famous but 5.5 km.
      expect(lunch?.name, "Paradise Biryani");
      expect(asked.single.queryParameters["category"], "food");

      final next = await DayIdeas.placeFor(
        "Lunch",
        lat: 17.44,
        lng: 78.38,
        used: {lunch!.id},
      );
      expect(next?.name, "Corner Tiffins");
    });

    test("a temple visit: the famous temple first, never a mosque", () async {
      final temple = await DayIdeas.placeFor(
        "Temple visit",
        lat: 17.44,
        lng: 78.38,
      );

      expect(temple?.name, "Birla Mandir");
    });

    test(
      "go-karting from the Fun list, and nothing for a stop without places",
      () async {
        expect(
          (await DayIdeas.placeFor("Go-karting", lat: 17.44, lng: 78.38))?.name,
          "Pitstop - Go Karting",
        );
        expect(
          await DayIdeas.placeFor("Movie", lat: 17.44, lng: 78.38),
          isNull,
        );
        expect(
          await DayIdeas.placeFor("Roam the city", lat: 17.44, lng: 78.38),
          isNull,
        );
      },
    );
  });
}
