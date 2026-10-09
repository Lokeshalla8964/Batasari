import 'package:batasari/models/companion_trip_model.dart';
import 'package:batasari/screens/explore/companion_trip_detail_screen.dart';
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
    expect(trip().goingLine, "1 going · 3 spots left");
    expect(trip(filled: 2).goingLine, "3 going · 1 spot left");
    expect(trip(filled: 3).goingLine, "4 going · Full");
    expect(trip(status: "full").goingLine, "1 going · Full");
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
}
