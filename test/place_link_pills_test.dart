import 'dart:convert';

import 'package:batasari/models/day_plan_model.dart';
import 'package:batasari/services/day_plan_service.dart';
import 'package:batasari/services/nearby_service.dart';
import 'package:batasari/widgets/place_link_pills.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// A way to book every place (Lokesh, 24 Oct 2026): its official booking
// page, website, WhatsApp - and Google Maps.

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets(
    "a park with HMDA's page: Book tickets, and no Google Maps needed",
    (tester) async {
      await tester.pumpWidget(
        _host(
          const PlaceLinkPills(
            name: "Lumbini Park",
            lat: 17.4097,
            lng: 78.4728,
            booking: "https://bpp.hmda.gov.in/book",
          ),
        ),
      );

      expect(find.text("Book tickets"), findsOneWidget);
      expect(find.text("Google Maps"), findsNothing);
    },
  );

  testWidgets("a place with no links of its own still has Google Maps", (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const PlaceLinkPills(
          name: "Pitstop - Go Karting",
          lat: 17.45,
          lng: 78.39,
        ),
      ),
    );

    expect(find.text("Google Maps"), findsOneWidget);
  });

  testWidgets("in a list to choose from, Google Maps is on every place", (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const PlaceLinkPills(
          name: "Wonderla",
          lat: 17.2195,
          lng: 78.629,
          website: "https://www.wonderla.com/",
          whatsapp: "https://wa.me/919000000000",
          maps: MapsPill.always,
        ),
      ),
    );

    expect(find.text("Website"), findsOneWidget);
    expect(find.text("WhatsApp"), findsOneWidget);
    expect(find.text("Google Maps"), findsOneWidget);
  });

  test("a place's booking page travels with it, and back", () {
    final place = LivePlace.fromJson({
      "id": "way/1",
      "name": "Lumbini Park",
      "kind": "Park",
      "lat": 17.4097,
      "lng": 78.4728,
      "booking": "https://bpp.hmda.gov.in/book",
      "bookingBy": "HMDA",
    });

    expect(place.booking, "https://bpp.hmda.gov.in/book");
    expect(LivePlace.fromJson(place.toJson()).bookingBy, "HMDA");
    expect(place.measuredFrom(17.4, 78.4).booking, place.booking);
  });

  group("a day plan stop's links", () {
    late List<Uri> asked;

    setUp(() {
      DayPlanService.forgetLinks();
      asked = [];
      DayPlanService.httpClient = MockClient((request) async {
        asked.add(request.url);
        return http.Response(
          jsonEncode({
            "success": true,
            "website": null,
            "whatsapp": "919000000000",
            "booking": "https://bpp.hmda.gov.in/book",
            "bookingBy": "HMDA",
          }),
          200,
        );
      });
    });

    tearDown(() => DayPlanService.httpClient = null);

    test(
      "asked by map id with the stop's name and spot; the booking page comes back",
      () async {
        const stop = DayStop(
          activity: "Park or lake",
          placeName: "Lumbini Park",
          placeLat: 17.4097,
          placeLng: 78.4728,
          placeRef: "way/7",
        );

        final links = await DayPlanService.linksFor(
          stop.placeRef,
          name: stop.placeName,
          lat: stop.placeLat,
          lng: stop.placeLng,
        );

        expect(links.booking, "https://bpp.hmda.gov.in/book");
        expect(links.bookingBy, "HMDA");
        expect(asked.single.path, "/api/places/ref-links");
        expect(asked.single.queryParameters, {
          "ref": "way/7",
          "name": "Lumbini Park",
          "lat": "17.40970",
          "lng": "78.47280",
        });
      },
    );

    test(
      "a place added by hand (no map id) is asked by name and spot only",
      () async {
        await DayPlanService.linksFor(
          "added/lake-front-park",
          name: "Lake Front Park",
          lat: 17.435,
          lng: 78.4661,
        );

        expect(asked.single.path, "/api/places/links");
        expect(asked.single.queryParameters.containsKey("id"), isFalse);
        expect(asked.single.queryParameters["name"], "Lake Front Park");
      },
    );

    test("a stop with only words is never asked about", () async {
      final links = await DayPlanService.linksFor(null, name: "Roam the city");

      expect(links.booking, isNull);
      expect(asked, isEmpty);
    });
  });
}
