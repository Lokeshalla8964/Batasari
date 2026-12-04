// flutter test test/request_card_test.dart
//
// One request card for a person asking to connect - on the pop-up and in
// Connect > Requests - with Accept | Decline and a ⋮ menu of Not
// interested, Report and Block (Lokesh's notebook, 4 Dec 2026).

import 'package:batasari/screens/chat/connections_screen.dart';
import 'package:batasari/services/connect_service.dart';
import 'package:batasari/services/request_inbox.dart';
import 'package:batasari/widgets/request_popup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeServer {
  final calls = <String>[];
  var rows = <Map<String, dynamic>>[
    {
      "kind": "connect",
      "request_id": "c1",
      "user_id": "u-meera",
      "name": "Meera",
      "verified": true,
      "age": 24,
      "gender": "woman",
      "home_city": "Hyderabad",
      "languages": "Telugu, English",
      "about": "Explore the world, one weekend at a time.",
    },
    {
      "kind": "trip",
      "request_id": "r1",
      "user_id": "u-ravi",
      "name": "Ravi",
      "trip_id": "t1",
      "trip": "Araku Valley",
      "trip_date": "2026-12-20",
      "trip_category": "Weekend Trips",
    },
  ];

  Future<dynamic> call(String fn, Map<String, dynamic> params) async {
    calls.add(fn);
    switch (fn) {
      case "my_incoming_requests":
        return rows;
      case "connect_respond":
        // Answered: it's no longer waiting.
        rows = [for (final r in rows) if (r["user_id"] != params["p_other"]) r];
        return params["p_accept"] == true ? "connected" : "none";
      default:
        return null;
    }
  }
}

void main() {
  late FakeServer server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = FakeServer();
    RequestInbox.debugRpc = server.call;
    RequestInbox.debugUserId = () => "me";
    ConnectService.debugRpc = server.call;
    RequestPopup.showing = false;
    RequestPopup.paused.value = false;
  });

  tearDown(() {
    RequestInbox.debugRpc = null;
    RequestInbox.debugUserId = null;
    ConnectService.debugRpc = null;
  });

  testWidgets("the pop-up card: Accept, Decline, and Report in the menu", (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => RequestPopup.check(context, gap: Duration.zero),
                child: const Text("check"),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text("check"));
    await tester.pumpAndSettle();

    expect(find.text("Meera"), findsOneWidget);
    expect(find.text("Accept"), findsWidgets);
    expect(find.text("Decline"), findsWidgets);
    expect(find.text("Reject"), findsNothing);

    await tester.tap(find.byTooltip("More").first);
    await tester.pumpAndSettle();
    expect(find.text("Not interested"), findsOneWidget);
    expect(find.text("Report"), findsOneWidget);
    expect(find.text("Block"), findsOneWidget);

    await tester.tap(find.text("Report"));
    await tester.pumpAndSettle();
    expect(find.text("Report Meera?"), findsOneWidget);
    await tester.tap(find.text("Cancel"));
    await tester.pumpAndSettle();
  });

  testWidgets("Connect > Requests shows the same card for each person", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(home: ConnectionsScreen(requestsFirst: true)),
    );
    await tester.pumpAndSettle();

    // Meera asked to connect; Ravi's trip request belongs to the trip.
    expect(find.text("Requests (1)"), findsOneWidget);
    expect(find.text("Asked you"), findsOneWidget);
    expect(find.text("Meera"), findsOneWidget);
    expect(find.text("Ravi"), findsNothing);
    expect(find.text("Telugu, English"), findsOneWidget);
    expect(find.text("Decline"), findsOneWidget);

    await tester.tap(find.byTooltip("More"));
    await tester.pumpAndSettle();
    expect(find.text("Report"), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    await tester.tap(find.text("Accept"));
    await tester.pumpAndSettle();

    expect(server.calls, contains("connect_respond"));
    expect(find.text("You're connected with Meera."), findsOneWidget);
    expect(find.text("Meera"), findsNothing);
    expect(find.text("No requests"), findsOneWidget);
  });
}
