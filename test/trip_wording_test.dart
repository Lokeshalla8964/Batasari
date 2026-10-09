import 'package:batasari/models/companion_trip_model.dart';
import 'package:batasari/screens/explore/companion_trip_detail_screen.dart';
import 'package:batasari/screens/home/home_page.dart';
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
              // Home's row is 172 tall.
              child: SizedBox(
                height: 172,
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
    expect(find.text("About ₹3000 each"), findsOneWidget);
    expect(find.text("Trending"), findsNothing);

    // Three or more people going there: the tag fits beside the name.
    PlaceService.debugSetTrending(["Secunderabad"]);
    addTearDown(() => PlaceService.debugSetTrending(const []));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text("Trending"), findsOneWidget);
    expect(find.text("Secunderabad"), findsOneWidget);
  });

  testWidgets("Your trips: each card says your part, and fits at large text", (
    tester,
  ) async {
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
            body: Column(
              children: [
                for (final role in ["organising", "waiting", "accepted"])
                  SizedBox(
                    // Home's row is 104 tall.
                    height: 104,
                    child: YourTripCard(
                      mine: (trip: trip(), role: role),
                      onTap: () {},
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text("You're organising"), findsOneWidget);
    expect(find.text("Asked to join"), findsOneWidget);
    expect(find.text("You're going"), findsOneWidget);
    expect(find.text("Sat 10 Oct"), findsNWidgets(3));
  });
}
