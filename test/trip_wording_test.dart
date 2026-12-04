import 'package:batasari/models/companion_trip_model.dart';
import 'package:batasari/screens/explore/companion_trip_detail_screen.dart';
import 'package:batasari/screens/home/home_page.dart';
import 'package:batasari/services/companion_trip_service.dart';
import 'package:batasari/services/place_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

CompanionTrip trip({int spots = 3, int filled = 0, String status = "open"}) =>
    CompanionTrip.fromJson({
      "id": "t1",
      "creator_id": "u1",
      "category": "Weekend Trips",
      "city": "Hyderabad",
      "destination": "Secunderabad",
      "trip_date": "2026-10-10",
      "return_date": "2026-10-11",
      "spots_total": spots,
      "spots_filled": filled,
      "status": status,
    }).withCreatorProfile(name: "Ntr Ai", avatarUrl: null, verified: true);

void main() {
  test("how many are going, in words - the organiser is one of them", () {
    expect(trip().goingLine, "1 going · 3 more can join");
    // Someone accepted: both numbers move.
    expect(trip(filled: 1).goingLine, "2 going · 2 more can join");
    expect(trip(filled: 2).goingLine, "3 going · 1 more can join");
    expect(trip(filled: 3).goingLine, "4 going · Full");
    expect(trip(status: "full").goingLine, "1 going · Full");
    expect(trip(filled: 3).canJoin, 0);
  });

  testWidgets("organiser: Verified and Message never overlap at large text", (
    tester,
  ) async {
    // A narrow phone with text at 130%, like the tester's in Lokesh's
    // screenshot, where Verified slid under Message.
    tester.view.physicalSize = const Size(360 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 800),
          textScaler: TextScaler.linear(1.3),
        ),
        child: MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(32),
              child: TripOrganiserHeader(
                trip: trip(),
                isMine: false,
                onMessage: () {},
                menu: const Icon(Icons.more_vert),
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);

    final verified = tester.getRect(find.text("Verified"));
    final message = tester.getRect(find.text("Message"));

    expect(verified.overlaps(message), isFalse);
    // Message has its own line, under the name.
    expect(message.top, greaterThan(verified.bottom));
  });

  testWidgets("your own trip: no Message, no menu", (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TripOrganiserHeader(
            trip: trip(),
            isMine: true,
            onMessage: () {},
            menu: const Icon(Icons.more_vert),
          ),
        ),
      ),
    );

    expect(find.text("Message"), findsNothing);
    expect(find.byIcon(Icons.more_vert), findsNothing);
    expect(find.text("Ntr Ai"), findsOneWidget);
  });

  testWidgets("Home's trip card: date and who can join fit at large text", (
    tester,
  ) async {
    // Every line showing, the cost too.
    final costly = CompanionTrip.fromJson({
      "id": "t2",
      "creator_id": "u1",
      "category": "Weekend Trips",
      "city": "Hyderabad",
      "destination": "Secunderabad",
      "trip_date": "2026-10-10",
      "spots_total": 3,
      "spots_filled": 0,
      "transport_cost": 1200,
      "hotel_cost": 1800,
    }).withCreatorProfile(name: "Ntr Ai", avatarUrl: null, verified: true);

    tester.view.physicalSize = const Size(360 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 800),
          textScaler: TextScaler.linear(1.3),
        ),
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              // Home's row: as tall as HomeTripCard.heightFor at 130%.
              child: SizedBox(
                height: 294,
                child: HomeTripCard(trip: costly, onTap: () {}),
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text("Sat 10 Oct"), findsOneWidget);
    expect(find.text("3 more can join"), findsOneWidget);
    // ₹3,000 split between the organiser and whoever is looking - what
    // they'd pay if they joined (3 Dec 2026). It used to say ₹3,000 each.
    expect(find.text("About ₹1500 each"), findsOneWidget);
    expect(find.text("Trending"), findsNothing);

    // Three or more people going there: the tag fits beside the name.
    PlaceService.debugSetTrending(["Secunderabad"]);
    addTearDown(() => PlaceService.debugSetTrending(const []));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text("Trending"), findsOneWidget);
    expect(find.text("Secunderabad"), findsOneWidget);
  });

  test("This weekend is this Friday to Sunday", () {
    String day(DateTime d) =>
        "${d.year}-${d.month.toString().padLeft(2, "0")}-"
        "${d.day.toString().padLeft(2, "0")}";

    // Wednesday 7 Oct 2026: Friday 9th to Sunday 11th.
    final wed = CompanionTripService.weekend(DateTime(2026, 10, 7));
    expect(day(wed.from), "2026-10-09");
    expect(day(wed.before), "2026-10-12");

    // Saturday: today and Sunday.
    final sat = CompanionTripService.weekend(DateTime(2026, 10, 10));
    expect(day(sat.from), "2026-10-10");
    expect(day(sat.before), "2026-10-12");

    // Sunday: just today.
    final sun = CompanionTripService.weekend(DateTime(2026, 10, 11));
    expect(day(sun.from), "2026-10-11");
    expect(day(sun.before), "2026-10-12");

    // Monday: the coming Friday to Sunday.
    final mon = CompanionTripService.weekend(DateTime(2026, 10, 12));
    expect(day(mon.from), "2026-10-16");
    expect(day(mon.before), "2026-10-19");

    // Across a month's end: Thursday 29 Oct.
    final thu = CompanionTripService.weekend(DateTime(2026, 10, 29));
    expect(day(thu.from), "2026-10-30");
    expect(day(thu.before), "2026-11-02");
  });

  testWidgets("Home's shortcuts: one line each on a phone, tiles on the web", (
    tester,
  ) async {
    final shortcuts = <HomeShortcut>[
      for (final label in ["Safety", "Nearby", "Post", "My trips", "Bikers"])
        (
          label: label,
          icon: Icons.circle_outlined,
          tint: Colors.white,
          fg: Colors.black,
          onTap: () {},
        ),
    ];

    Future<void> pumpAt(double width, double scale) async {
      tester.view.physicalSize = Size(width * 3, 800 * 3);
      tester.view.devicePixelRatio = 3;

      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(
            size: Size(width, 800),
            textScaler: TextScaler.linear(scale),
          ),
          child: MaterialApp(
            home: Scaffold(body: HomeShortcuts(shortcuts: shortcuts)),
          ),
        ),
      );
    }

    addTearDown(tester.view.reset);

    // A small phone with large text.
    await pumpAt(340, 1.3);
    expect(tester.takeException(), isNull);
    final label = tester.getRect(find.text("My trips"));
    final icon = tester.getRect(find.byIcon(Icons.circle_outlined).at(3));
    // On one line, under its icon.
    expect(label.height, lessThan(icon.height));
    expect(label.top, greaterThan(icon.bottom));

    // The website's width.
    await pumpAt(1000, 1.0);
    expect(tester.takeException(), isNull);
    expect(find.text("Bikers"), findsOneWidget);
  });

  testWidgets("Home's trip card: your own trip, what each pays now", (
    tester,
  ) async {
    final mine = CompanionTrip.fromJson({
      "id": "t3",
      "creator_id": "u1",
      "category": "Weekend Trips",
      "city": "Hyderabad",
      "destination": "Goa",
      "trip_date": "2026-10-10",
      "spots_total": 3,
      "spots_filled": 0,
      "transport_cost": 1200,
      "hotel_cost": 1800,
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              height: 294,
              child: HomeTripCard(trip: mine, onTap: () {}, mine: true),
            ),
          ),
        ),
      ),
    );

    // Only the organiser going: the whole ₹3,000 is theirs for now.
    expect(find.text("About ₹3000 each"), findsOneWidget);
  });
}
