import 'dart:convert';
import 'dart:io';

import 'package:batasari/data/india_places.dart';
import 'package:batasari/services/famous_places_service.dart';
import 'package:batasari/widgets/place_discovery.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  setUpAll(() {
    final tsv = File("assets/data/india_places.tsv").readAsStringSync();
    IndiaPlaceIndex.use(mergePlaces(indiaPlaces, parsePlaceIndex(tsv)));
  });

  late List<String> asked;

  setUp(() {
    asked = [];
    FamousPlacesService.client = MockClient((request) async {
      asked.add(request.url.toString());

      return http.Response(
        jsonEncode({"success": true, "places": []}),
        200,
        headers: {"content-type": "application/json; charset=utf-8"},
      );
    });
  });

  Future<void> pump(WidgetTester tester, String query) async {
    tester.view.physicalSize = const Size(1080, 2400 * 2);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PlaceSuggestionList(query: query),
          ),
        ),
      ),
    );
  }

  testWidgets("two letters list places at once, with no request", (
    tester,
  ) async {
    await pump(tester, "ra");

    expect(find.text("Places"), findsOneWidget);
    expect(find.text("Rajasthan"), findsOneWidget);
    expect(find.text("State"), findsOneWidget);
    expect(find.text("Raipur"), findsOneWidget);
    expect(find.textContaining("more places"), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    expect(asked, isEmpty);

    // More on request.
    await tester.tap(find.textContaining("more places"));
    await tester.pump();
    expect(find.text("Rameswaram"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("a name the list barely knows asks the server too", (
    tester,
  ) async {
    await pump(tester, "zzqx");
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();

    expect(asked.single, contains("/api/places/suggest?q=zzqx"));
    expect(find.text("Nothing matches \"zzqx\""), findsOneWidget);
  });
}
