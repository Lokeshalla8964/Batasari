// flutter test test/temple_search_test.dart
//
// Home's search finds temples by the names people type (Lokesh, 4 Dec
// 2026: "if I was typing any temple name it was not showing... I typed
// the swaranagiri it not showed up").

import 'dart:io';

import 'package:batasari/data/destination_data.dart';
import 'package:batasari/data/india_places.dart';
import 'package:batasari/services/famous_places_service.dart';
import 'package:batasari/widgets/place_discovery.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final tsv = File("assets/data/india_places.tsv").readAsStringSync();

  setUpAll(() {
    IndiaPlaceIndex.use(mergePlaces(indiaPlaces, parsePlaceIndex(tsv)));
  });

  List<String> names(String q) => [
    for (final p in searchIndiaPlaces(q)) p.name,
  ];

  group("a guide's own sights", () {
    test("Swarnagiri, spelt as typed or as written", () {
      for (final typed in ["swaranagiri", "Swarnagiri", "swarnagiri temple"]) {
        final found = searchGuidePlaces(typed);

        expect(found, isNotEmpty, reason: typed);
        expect(found.first.$2.name, "Swarnagiri Temple", reason: typed);
        expect(found.first.$1.name, "Bhongir", reason: typed);
      }
    });

    test("a letter or two is left to the place list", () {
      expect(searchGuidePlaces("sw"), isEmpty);
      expect(searchGuidePlaces("swa"), isNotEmpty);
    });

    test("the guide it's in shows too", () {
      final guides = [
        for (final d in destinations)
          if (d.matchesQuery("swaranagiri")) d.name,
      ];

      expect(guides, contains("Bhongir"));
    });

    test("a near spelling is a weaker match than the real one", () {
      expect(nameMatch("Swarnagiri Temple", "swarnagiri"), 0);
      expect(nameMatch("Swarnagiri Temple", "swaranagiri"), 2);
      expect(nameMatch("Swarnagiri Temple", "temple"), 0);
      expect(nameMatch("Swarnagiri Temple", "charminar"), isNull);
      // Short words aren't guessed at: "sw" is only a start.
      expect(nameMatch("Swarnagiri Temple", "sx"), isNull);
    });
  });

  group("temples in the place list", () {
    test("Hyderabad's temples by the names people use", () {
      expect(names("Chilkur").first, "Chilkoor Balaji Temple");
      expect(names("Peddamma"), contains("Sri Peddamma Thalli Temple"));
      expect(names("Karmanghat"), contains("Karmanghat Hanuman Temple"));
      expect(names("Birla Mandir"), contains("Birla Mandir, Hyderabad"));
      expect(names("Ujjaini"), contains("Ujjaini Mahakali Temple"));
    });

    test("a near spelling doesn't stop the server being asked", () {
      // The server is asked about a name the list barely knows; places
      // that only sound alike mustn't count as knowing it.
      expect(countIndiaPlaces("swaranagiri", spelling: false), 0);
    });
  });

  testWidgets("Home's place list shows a guide's sight by its name", (
    tester,
  ) async {
    FamousPlacesService.client = MockClient(
      (_) async => http.Response('{"success": true, "places": []}', 200),
    );
    addTearDown(() => FamousPlacesService.client = null);

    var opened = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PlaceSuggestionList(
              query: "swaranagiri",
              guidePlaces: [
                (
                  name: "Swarnagiri Temple",
                  subtitle: "Temple · in the Bhongir guide",
                  icon: Icons.temple_hindu,
                  onTap: () => opened = true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.text("Swarnagiri Temple"), findsOneWidget);
    expect(find.text("Temple · in the Bhongir guide"), findsOneWidget);
    expect(find.textContaining("Nothing matches"), findsNothing);

    await tester.tap(find.text("Swarnagiri Temple"));
    expect(opened, isTrue);
  });
}
