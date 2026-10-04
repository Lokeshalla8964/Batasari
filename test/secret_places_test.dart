import 'dart:convert';

import 'package:batasari/services/nearby_service.dart';
import 'package:batasari/services/secret_place_service.dart';
import 'package:batasari/widgets/secret_places.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

SecretPlace _place({List<SecretRisk> risks = const []}) => SecretPlace.fromJson({
  "id": "6f1b2c3d-0000-4000-8000-000000000001",
  "name": "Sunset rock above Kotha Cheruvu",
  "about": "Ten minutes up the path behind the temple.",
  "lat": 17.41,
  "lng": 78.36,
  "photo_url": "https://example.test/secret-places/u1/1.jpg",
  "risks": [for (final r in risks) r.key],
  "author_id": "u1",
  "author_name": "Ravi",
  "created_at": "2026-10-04T09:30:00Z",
}, distanceM: 2400);

void main() {
  group("rules said before uploading", () {
    test("a name, and no phone numbers or links", () {
      expect(SecretPlaceService.problemWith("ab", ""), contains("3 letters"));
      expect(SecretPlaceService.problemWith("Sunset rock", ""), isNull);
      expect(
        SecretPlaceService.problemWith("Sunset rock", "Open 6.00-18.00, built in 1857"),
        isNull,
      );
      expect(
        SecretPlaceService.problemWith("Sunset rock", "Guide: call 98480 12345"),
        contains("phone numbers"),
      );
      expect(
        SecretPlaceService.problemWith("Sunset rock", "photos at insta.com/xyz"),
        contains("links"),
      );
    });

    test("only the month is shown, never the time it was shared", () {
      final place = _place();

      expect(place.sharedLabel, "Shared by Ravi in October 2026");
      expect(place.distanceLabel, "2.4 km");
    });

    test("unknown risks from the database are skipped", () {
      final place = SecretPlace.fromJson({
        ..._jsonOf(_place()),
        "risks": ["deep_water", "lava"],
      });

      expect(place.risks, [SecretRisk.deepWater]);
    });
  });

  group("on screen", () {
    testWidgets("a risky place warns in its tile and its sheet", (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SecretPlaceTile(
              place: _place(risks: [SecretRisk.deepWater, SecretRisk.slippery]),
            ),
          ),
        ),
      );

      expect(find.text("Sunset rock above Kotha Cheruvu"), findsOneWidget);
      expect(find.text("2.4 km · by Ravi"), findsOneWidget);
      expect(find.text("Deep water · Slippery rocks"), findsOneWidget);

      await tester.tap(find.byType(SecretPlaceTile));
      await tester.pumpAndSettle();

      expect(find.text("Directions"), findsOneWidget);
      expect(find.text("Report"), findsOneWidget);
      expect(find.textContaining("Go with others"), findsOneWidget);
      expect(find.textContaining("October 2026"), findsOneWidget);
    });
  });

  group("See all places around here", () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      NearbyService.forget();
    });

    test("the well known from the server, the small places from the map", () async {
      final asked = <String>[];

      NearbyService.client = MockClient((request) async {
        if (request.url.host.contains("overpass")) {
          asked.add("map ${request.url.host}");

          return http.Response(
            jsonEncode({
              "elements": [
                {"type": "node", "id": 9, "lat": 17.37, "lon": 78.48, "tags": {"name": "Secret Hill Viewpoint", "tourism": "viewpoint"}},
                {"type": "way", "id": 10, "center": {"lat": 17.365, "lon": 78.47}, "tags": {"name": "Kotha Cheruvu", "natural": "water", "water": "lake"}},
                // Already in the famous list, and a name that says nothing.
                {"type": "node", "id": 11, "lat": 17.3616, "lon": 78.4747, "tags": {"name": "Charminar", "tourism": "attraction"}},
                {"type": "node", "id": 12, "lat": 17.36, "lon": 78.47, "tags": {"name": "Temple", "historic": "temple"}},
              ],
            }),
            200,
            headers: {"content-type": "application/json"},
          );
        }

        asked.add("server ${request.url.queryParameters["category"]}");

        return http.Response(
          jsonEncode({
            "success": true,
            "attribution": "Places: Wikidata",
            "places": [
              {"id": "wikidata/Q1", "name": "Charminar", "kind": "Monument", "lat": 17.3616, "lng": 78.4747, "notable": true, "image": "https://x.test/c.jpg"},
            ],
          }),
          200,
          headers: {"content-type": "application/json"},
        );
      });

      final all = await NearbyService.fetch(
        lat: 17.3616,
        lng: 78.4747,
        category: NearbyService.allSights,
      );

      // The famous first, with its photo; then the small ones, nearest
      // first, with names of their own.
      expect(all!.partial, isFalse);
      expect(all.places.map((p) => p.name), ["Charminar", "Kotha Cheruvu", "Secret Hill Viewpoint"]);
      expect(all.places.first.image, "https://x.test/c.jpg");
      expect(all.places[1].kind, "Lake");
      expect(asked.first, "server sights");
      expect(asked.where((a) => a.startsWith("map")), isNotEmpty);

      // Kept as a list of its own.
      expect(
        NearbyService.peek(lat: 17.3616, lng: 78.4747, category: NearbyService.allSights)!.places.length,
        3,
      );
    });

    test("when the map can't be reached: the well known, marked partial, not kept", () async {
      NearbyService.client = MockClient((request) async {
        if (request.url.host.contains("overpass")) return http.Response("busy", 504);

        return http.Response(
          jsonEncode({
            "success": true,
            "places": [
              {"id": "wikidata/Q1", "name": "Charminar", "kind": "Monument", "lat": 17.3616, "lng": 78.4747, "notable": true},
            ],
          }),
          200,
          headers: {"content-type": "application/json"},
        );
      });

      final all = await NearbyService.fetch(lat: 17.3616, lng: 78.4747, category: NearbyService.allSights);

      expect(all!.partial, isTrue);
      expect(all.places.single.name, "Charminar");
      expect(NearbyService.peek(lat: 17.3616, lng: 78.4747, category: NearbyService.allSights), isNull);
    });
  });
}

Map<String, dynamic> _jsonOf(SecretPlace p) => {
  "id": p.id,
  "name": p.name,
  "about": p.about,
  "lat": p.lat,
  "lng": p.lng,
  "photo_url": p.photoUrl,
  "risks": [for (final r in p.risks) r.key],
  "author_id": p.authorId,
  "author_name": p.authorName,
  "created_at": p.createdAt.toIso8601String(),
};
