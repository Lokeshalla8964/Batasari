import 'dart:convert';

import 'package:batasari/services/place_search_service.dart';
import 'package:batasari/widgets/meet_place_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// "Where to meet" in Plan a day out: places in the plan's city, from the
// server's place search (Lokesh, 24 Oct 2026: it offered other cities).

const _inorbit = {
  "success": true,
  "places": [
    {
      "id": "way/1",
      "name": "Inorbit Mall Cyberabad",
      "kind": "Mall",
      "area": "Madhapur, Hyderabad",
      "lat": 17.4344,
      "lng": 78.3866,
    },
  ],
};

void main() {
  late List<Uri> asked;

  setUp(() {
    asked = [];
    PlaceSearchService.forget();
    PlaceSearchService.client = MockClient((request) async {
      asked.add(request.url);
      return http.Response(jsonEncode(_inorbit), 200);
    });
  });

  tearDown(() => PlaceSearchService.client = null);

  test(
    "asks near the city, rounded so a city shares answers, and keeps them",
    () async {
      final found = await PlaceSearchService.near(
        "inorbit",
        lat: 17.3850,
        lng: 78.4867,
      );

      expect(found.single.name, "Inorbit Mall Cyberabad");
      expect(found.single.kind, "Mall");
      expect(found.single.area, "Madhapur, Hyderabad");
      expect(asked.single.path, "/api/places/search");
      expect(asked.single.queryParameters, {
        "q": "inorbit",
        "lat": "17.4",
        "lng": "78.5",
      });

      await PlaceSearchService.near("Inorbit", lat: 17.39, lng: 78.49);
      expect(asked, hasLength(1));
    },
  );

  test(
    "a failing server or one letter gives no suggestions, not an error",
    () async {
      PlaceSearchService.client = MockClient(
        (_) async => http.Response("busy", 502),
      );

      expect(
        await PlaceSearchService.near("inorbit", lat: 17.38, lng: 78.48),
        isEmpty,
      );
      expect(
        await PlaceSearchService.near("i", lat: 17.38, lng: 78.48),
        isEmpty,
      );
    },
  );

  testWidgets("typing a place in the city offers it; tapping fills the box", (
    tester,
  ) async {
    final city = TextEditingController(text: "Hyderabad");
    final meet = TextEditingController();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: MeetPlaceField(controller: meet, city: city),
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextFormField), "inor");
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();

    expect(find.text("Inorbit Mall Cyberabad"), findsOneWidget);
    expect(find.text("Mall · Madhapur, Hyderabad"), findsOneWidget);
    expect(asked.single.queryParameters["lat"], "17.4");

    await tester.tap(find.text("Inorbit Mall Cyberabad"));
    await tester.pump(const Duration(milliseconds: 400));

    expect(meet.text, "Inorbit Mall Cyberabad");
    // Picked: not searched again.
    expect(asked, hasLength(1));
  });
}
