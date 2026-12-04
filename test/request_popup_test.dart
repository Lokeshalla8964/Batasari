import 'package:batasari/services/connect_service.dart';
import 'package:batasari/services/request_inbox.dart';
import 'package:batasari/widgets/request_popup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

String day(int fromToday) => DateTime.now()
    .add(Duration(days: fromToday))
    .toIso8601String()
    .substring(0, 10);

/// my_incoming_requests() as the server sends it: a connect request and
/// a trip request, newest first. Records every call.
class FakeInbox {
  final calls = <String>[];
  late final List<Map<String, dynamic>> rows = [
    {
      "kind": "connect",
      "request_id": "c1",
      "user_id": "u-meera",
      "name": "Meera",
      "verified": true,
      "age": 24,
      "gender": "woman",
      "home_city": "Hyderabad",
      "languages": "Telugu, English, Hindi",
      "about": "Explore the world, one weekend at a time.",
    },
    {
      "kind": "trip",
      "request_id": "r1",
      "user_id": "u-ravi",
      "name": "Ravi",
      "verified": true,
      "age": 29,
      "gender": "man",
      "home_city": "Hyderabad",
      "languages": "Telugu, English",
      "trip_id": "t1",
      "trip": "Araku Valley",
      "trip_date": "2026-10-17",
      "trip_category": "Weekend Trips",
    },
  ];

  Future<dynamic> call(String fn, Map<String, dynamic> params) async {
    calls.add(
      "$fn ${params.entries.map((e) => "${e.key}=${e.value}").join(" ")}"
          .trim(),
    );
    switch (fn) {
      case "my_incoming_requests":
        return rows;
      case "connect_respond":
        return params["p_accept"] == true ? "connected" : "none";
      default:
        return null;
    }
  }
}

void main() {
  late FakeInbox fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fake = FakeInbox();
    RequestInbox.debugRpc = fake.call;
    RequestInbox.debugUserId = () => "me";
    ConnectService.debugRpc = fake.call;
    RequestPopup.showing = false;
    RequestPopup.paused.value = false;
  });

  tearDown(() {
    RequestInbox.debugRpc = null;
    RequestInbox.debugUserId = null;
    ConnectService.debugRpc = null;
  });

  Future<void> open(WidgetTester t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () =>
                    RequestPopup.check(context, gap: Duration.zero),
                child: const Text("check"),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text("check"));
    await t.pumpAndSettle();
  }

  testWidgets("the card shows who is asking", (t) async {
    await open(t);

    expect(find.text("Wants to connect with you"), findsOneWidget);
    expect(find.text("Meera"), findsOneWidget);
    expect(find.text("24 · Female · Hyderabad"), findsOneWidget);
    expect(find.text("Telugu, English, Hindi"), findsOneWidget);
    expect(
      find.text("Explore the world, one weekend at a time."),
      findsOneWidget,
    );
    expect(find.text("Accept"), findsWidgets);
    expect(find.text("Decline"), findsWidgets);
    expect(find.text("1 of 2 · See all"), findsOneWidget);
  });

  testWidgets("Later moves to the next one and never shows it again", (
    t,
  ) async {
    await open(t);

    await t.tap(find.text("Later"));
    await t.pumpAndSettle();

    expect(find.text("Wants to join your trip"), findsOneWidget);
    expect(find.text("Ravi"), findsOneWidget);
    expect(find.text("29 · Male · Hyderabad"), findsOneWidget);
    expect(find.textContaining("Araku Valley · Sat 17 Oct"), findsOneWidget);

    await t.tap(find.text("Later"));
    await t.pumpAndSettle();
    expect(find.byType(RequestPopup), findsNothing);

    // Both were put off: checking again shows nothing.
    await t.tap(find.text("check"));
    await t.pumpAndSettle();
    expect(find.byType(RequestPopup), findsNothing);
  });

  testWidgets("Accept answers the request and moves on", (t) async {
    await open(t);

    await t.tap(find.text("Accept").first);
    await t.pumpAndSettle();

    expect(
      fake.calls,
      contains("connect_respond p_other=u-meera p_accept=true"),
    );
    expect(find.text("Meera"), findsNothing);
    expect(find.text("Ravi"), findsOneWidget);
  });

  testWidgets("Not interested asks first, then turns it down quietly", (
    t,
  ) async {
    await open(t);

    await t.tap(find.byTooltip("More").first);
    await t.pumpAndSettle();
    await t.tap(find.text("Not interested"));
    await t.pumpAndSettle();

    expect(find.text("Not interested?"), findsOneWidget);
    expect(find.textContaining("Meera isn't told"), findsOneWidget);

    await t.tap(find.widgetWithText(TextButton, "Not interested"));
    await t.pumpAndSettle();

    expect(
      fake.calls,
      contains("not_interested p_other=u-meera p_trip_request=null"),
    );
    expect(find.text("Meera"), findsNothing);
    expect(find.text("Ravi"), findsOneWidget);
  });

  testWidgets("the close button puts all of them off", (t) async {
    await open(t);

    await t.tap(find.byTooltip("Close").first);
    await t.pumpAndSettle();
    expect(find.byType(RequestPopup), findsNothing);

    await t.tap(find.text("check"));
    await t.pumpAndSettle();
    expect(find.byType(RequestPopup), findsNothing);
  });

  testWidgets("it waits while the app tour runs", (t) async {
    RequestPopup.paused.value = true;
    await open(t);
    expect(find.byType(RequestPopup), findsNothing);
  });

  test("a request from the server reads as the card needs", () {
    final r = IncomingRequest.fromJson({
      "kind": "trip",
      "request_id": "r9",
      "user_id": "u9",
      "trip_category": "City Plans",
      "trip_date": day(3),
    });
    expect(r.isTrip, isTrue);
    expect(r.isPlan, isTrue);
    expect(r.key, "trip:r9");
    expect(r.name, "A traveller");
  });
}
