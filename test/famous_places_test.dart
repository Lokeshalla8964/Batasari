import 'dart:convert';

import 'package:batasari/data/destination_data.dart';
import 'package:batasari/data/india_places.dart';
import 'package:batasari/data/place_coordinates.dart';
import 'package:batasari/services/famous_places_service.dart';
import 'package:batasari/services/user_location.dart';
import 'package:batasari/widgets/famous_places.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// What the backend sends for places near Mumbai, cut down.
Map<String, dynamic> _place(
  String name, {
  String kind = "Fort",
  bool heritage = false,
  double km = 13,
  double? fromYou,
}) => {
  "id": "Q${name.hashCode.abs()}",
  "name": name,
  "description": "a ${kind.toLowerCase()} near Mumbai",
  "lat": 18.96,
  "lng": 72.93,
  "fame": 50,
  "wikipedia": "https://en.wikipedia.org/wiki/$name",
  "image": null,
  "imagePage": null,
  "kind": kind,
  "worldHeritage": heritage,
  "distanceKm": km,
  "fromYouKm": ?fromYou,
  "score": 4.1,
};

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {"content-type": "application/json; charset=utf-8"},
);

/// A 393-wide phone at 125% text, as in layout_overflow_test.dart.
Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1080, 2400 * 2);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(
        size: Size(1080 / 2.75, 2400 * 2 / 2.75),
        textScaler: TextScaler.linear(1.25),
      ),
      child: MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
}

void main() {
  late int calls;

  setUp(() {
    calls = 0;
    FamousPlacesService.forget();
    UserLocation.position.value = null;
  });

  tearDown(() {
    FamousPlacesService.client = null;
    UserLocation.position.value = null;
  });

  group("FamousPlacesService", () {
    test("reads places, and asks once for the same spot", () async {
      FamousPlacesService.client = MockClient((request) async {
        calls++;
        expect(request.url.path, "/api/places/famous");
        expect(request.url.queryParameters["lat"], "19.07");

        return _json({
          "success": true,
          "places": [
            _place("Elephanta Caves", kind: "Cave", heritage: true),
            {"broken": true},
            _place("Gateway of India", kind: "Monument", km: 15),
          ],
        });
      });

      final result = await FamousPlacesService.near(lat: 19.0712, lng: 72.88);

      expect(result.places.map((p) => p.name), [
        "Elephanta Caves",
        "Gateway of India",
      ]);
      expect(result.places.first.worldHeritage, isTrue);
      expect(result.places.first.summary, "A cave near Mumbai");
      expect(result.place, isNull);

      await FamousPlacesService.near(lat: 19.0712, lng: 72.88);
      expect(calls, 1);
    });

    test("a search names its place, or falls back to the words", () async {
      FamousPlacesService.client = MockClient((request) async {
        expect(request.url.queryParameters["q"], "goa");
        expect(request.url.queryParameters["lat"], "17.39");

        return _json({
          "success": true,
          "place": {"id": "Q1171", "name": null, "lat": 15.4, "lng": 74.0},
          "places": [_place("Fort Aguada", km: 30, fromYou: 560)],
        });
      });

      final result = await FamousPlacesService.search(
        " goa ",
        lat: 17.39,
        lng: 78.49,
      );

      expect(result.place?.name, "goa");
      expect(result.places.single.fromYouKm, 560);
    });

    test("not found carries the server's words", () async {
      FamousPlacesService.client = MockClient(
        (_) async => _json({
          "success": false,
          "message": "We couldn't find that place in India.",
        }, 404),
      );

      expect(
        () => FamousPlacesService.search("Xyzzy"),
        throwsA(
          isA<FamousPlacesException>()
              .having((e) => e.notFound, "notFound", isTrue)
              .having((e) => e.message, "message", contains("couldn't find")),
        ),
      );
    });

    test("anything else is a plain try-again", () async {
      FamousPlacesService.client = MockClient(
        (_) async => _json({"success": false, "message": "busy"}, 502),
      );

      expect(
        () => FamousPlacesService.near(lat: 13.08, lng: 80.27),
        throwsA(
          isA<FamousPlacesException>()
              .having((e) => e.notFound, "notFound", isFalse)
              .having(
                (e) => e.message,
                "message",
                FamousPlacesService.failedMessage,
              ),
        ),
      );
    });

    test("an empty answer is not kept", () async {
      FamousPlacesService.client = MockClient((_) async {
        calls++;
        return _json({"success": true, "places": []});
      });

      await FamousPlacesService.near(lat: 26.9, lng: 75.8);
      await FamousPlacesService.near(lat: 26.9, lng: 75.8);
      expect(calls, 2);
    });

    test("distances read naturally", () {
      expect(FamousPlace.kmLabel(0.42), "420 m");
      expect(FamousPlace.kmLabel(6.5), "6.5 km");
      expect(FamousPlace.kmLabel(4), "4 km");
      expect(FamousPlace.kmLabel(42.4), "42 km");
    });
  });

  group("nearest town", () {
    test("a sight is planned as a trip to its city", () {
      // Elephanta Caves, Golconda Fort.
      expect(nearestKnownPlace(18.963, 72.931, citiesOnly: true), "Mumbai");
      expect(nearestKnownPlace(17.383, 78.401, citiesOnly: true), "Hyderabad");
    });

    test("nowhere near anything known is null", () {
      // The middle of the Bay of Bengal.
      expect(nearestKnownPlace(15.0, 88.0), isNull);
    });
  });

  group("guides from where you are", () {
    final ananthagiri = destinations.firstWhere(
      (d) => d.name == "Ananthagiri Hills",
    );

    test("unknown location: no distance shown, rules use Hyderabad", () {
      expect(ananthagiri.fromYouLabel, isNull);
      expect(ananthagiri.tripKm, 80);
      expect(ananthagiri.isInCategory("Weekend Trips"), isTrue);
    });

    test("in Mumbai, Ananthagiri is far and not a weekend trip", () {
      UserLocation.publish(19.07, 72.88);

      expect(ananthagiri.kmFromYou, greaterThan(600));
      expect(ananthagiri.fromYouLabel, endsWith("km from you"));
      expect(ananthagiri.isInCategory("Weekend Trips"), isFalse);
    });

    test("in Hyderabad, close to the guide's own figure", () {
      UserLocation.publish(17.39, 78.49);

      expect((ananthagiri.kmFromYou! - 80).abs(), lessThanOrEqualTo(20));
    });
  });

  group("screens", () {
    testWidgets("famous places near you, at large text", (tester) async {
      UserLocation.publish(19.07, 72.88);
      FamousPlacesService.client = MockClient(
        (_) async => _json({
          "success": true,
          "places": [
            _place(
              "Chhatrapati Shivaji Maharaj Terminus",
              kind: "World Heritage Site",
              heritage: true,
            ),
            _place("Elephanta Caves", kind: "Cave", heritage: true),
            _place("Haji Ali Dargah", kind: "Mosque", km: 120),
          ],
        }),
      );

      await _pump(tester, const FamousPlacesNearYou());
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text("Famous places near you"), findsOneWidget);
      expect(find.text("Chhatrapati Shivaji Maharaj Terminus"), findsOneWidget);
      expect(find.text("World Heritage"), findsWidgets);
      // The credit is a small (i) now, not words over the page.
      // The photo credit is on each photo, not under the list.
      expect(find.byTooltip("About these photos"), findsNothing);

      // The sheet: what it is, and the four things to do about it.
      await tester.tap(find.text("Chhatrapati Shivaji Maharaj Terminus"));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text("Directions"), findsOneWidget);
      expect(find.text("Read more"), findsOneWidget);
      expect(find.text("Find people going"), findsOneWidget);
      expect(find.text("Plan a trip"), findsOneWidget);
      expect(find.text("13 km away"), findsWidgets);
    });

    testWidgets("a failed load offers a retry that works", (tester) async {
      UserLocation.publish(13.08, 80.27);

      var fail = true;
      FamousPlacesService.client = MockClient(
        (_) async => fail
            ? _json({"success": false}, 502)
            : _json({
                "success": true,
                "places": [_place("Marina Beach", kind: "Beach", km: 4)],
              }),
      );

      await _pump(tester, const FamousPlacesNearYou());
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();

      expect(find.text(FamousPlacesService.failedMessage), findsOneWidget);

      fail = false;
      await tester.tap(find.text("Retry"));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();

      expect(find.text("Marina Beach"), findsOneWidget);
      expect(find.text("4 km away"), findsOneWidget);
    });

    testWidgets("no location: asks to turn it on", (tester) async {
      // Tests have no location plugin, so finding a position fails -
      // over a few turns of the platform channel.
      await _pump(tester, const FamousPlacesNearYou());
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }

      expect(tester.takeException(), isNull);
      expect(
        find.text("Turn on location to see famous places near you"),
        findsOneWidget,
      );
    });

    testWidgets("a place named in full shows its sights after a pause", (
      tester,
    ) async {
      final asked = <String>[];

      FamousPlacesService.client = MockClient((request) async {
        final q = request.url.queryParameters;
        asked.add(q["id"] ?? q["q"]!);

        if (q["q"] == "Xyzzy") {
          return _json({
            "success": false,
            "message": "We couldn't find that place in India.",
          }, 404);
        }

        return _json({
          "success": true,
          "place": {"name": "Goa", "lat": 15.4, "lng": 74.0},
          "places": [_place("Fort Aguada"), _place("Dudhsagar Falls")],
        });
      });

      const goa = IndiaPlace(
        "Goa",
        "",
        PlaceKind.city,
        label: "State",
        wikidata: "Q1171",
      );

      Widget box(String q, {int submitted = 0, IndiaPlace? place}) =>
          FamousSearchResults(query: q, submitted: submitted, place: place);

      // Part of a word looks nothing up, however long the pause: "ram"
      // used to show the sights around Ram Mandir mid-way to
      // "Rameswaram".
      await _pump(tester, box("Go"));
      await _pump(tester, box("Ram"));
      await tester.pump(const Duration(seconds: 2));
      expect(asked, isEmpty);

      // A place named exactly is looked up by its id, after a pause.
      await _pump(tester, box("Goa", place: goa));
      await tester.pump(const Duration(milliseconds: 100));
      expect(asked, isEmpty);

      await tester.pump(FamousSearchResults.pause);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();

      expect(asked, ["Q1171"]);
      expect(find.text("Famous places in Goa"), findsOneWidget);
      expect(find.text("Dudhsagar Falls"), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Submitting looks up whatever was typed, at once, and a miss
      // says what to try.
      await _pump(tester, box("Xyzzy", submitted: 1));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();

      expect(asked.last, "Xyzzy");
      expect(find.textContaining("couldn't find that place"), findsOneWidget);
    });
  });
}
