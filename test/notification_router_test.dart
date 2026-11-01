import 'package:batasari/services/notification_router.dart';
import 'package:batasari/services/request_inbox.dart';
import 'package:batasari/widgets/request_popup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group("payload", () {
    test("keeps what a tap needs, nothing else", () {
      final payload = NotificationRouter.payloadFor({
        "kind": "request",
        "id": "req-1",
        "title": "Ravi wants to join your trip",
        "body": "Araku Valley. Open Batasari to accept or decline.",
        "trip_id": "t1",
        "request_id": "r1",
        "user_id": "u1",
        "squad_id": null,
        "at": "2026-10-14T10:00:00Z",
      });

      expect(NotificationRouter.parse(payload), {
        "kind": "request",
        "trip_id": "t1",
        "request_id": "r1",
        "user_id": "u1",
      });
    });

    test("a fun nudge keeps its place", () {
      final payload = NotificationRouter.payloadFor({
        "id": "nudge-20",
        "kind": "nudge",
        "title": "Everyone is talking about Gokarna",
        "place": "Gokarna",
      });
      expect(NotificationRouter.parse(payload), {
        "kind": "nudge",
        "place": "Gokarna",
      });
    });

    test("a fun note at a moment keeps what it opens", () {
      final payload = NotificationRouter.payloadFor({
        "id": "nudge-231",
        "kind": "nudge",
        "title": "Salary credited. Trip pending?",
        "opens": "planner",
      });
      expect(NotificationRouter.parse(payload), {
        "kind": "nudge",
        "opens": "planner",
      });
    });

    test("anything else isn't ours", () {
      expect(NotificationRouter.parse(null), isNull);
      expect(NotificationRouter.parse(""), isNull);
      expect(NotificationRouter.parse("not json"), isNull);
      expect(NotificationRouter.parse('{"no":"kind"}'), isNull);
    });
  });

  group("a tapped request notification", () {
    setUp(() {
      SharedPreferences.setMockInitialValues({
        // Both were put off with Later earlier.
        "request_popup_later_me": ["connect:c1", "trip:r1"],
      });
      RequestInbox.debugUserId = () => "me";
      RequestInbox.debugRpc = (fn, params) async => fn == "my_incoming_requests"
          ? [
              {
                "kind": "connect",
                "request_id": "c1",
                "user_id": "u-meera",
                "name": "Meera",
              },
              {
                "kind": "trip",
                "request_id": "r1",
                "user_id": "u-ravi",
                "name": "Ravi",
                "trip": "Araku Valley",
              },
            ]
          : null;
      RequestPopup.showing = false;
    });

    tearDown(() {
      RequestInbox.debugRpc = null;
      RequestInbox.debugUserId = null;
    });

    testWidgets("shows its request first, even one put off", (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => RequestPopup.openFor(context, key: "trip:r1"),
              child: const Text("tap"),
            ),
          ),
        ),
      );
      await t.tap(find.text("tap"));
      await t.pumpAndSettle();

      expect(find.text("Wants to join your trip"), findsOneWidget);
      expect(find.text("Ravi"), findsOneWidget);
      expect(find.text("1 of 2 · See all"), findsOneWidget);
    });
  });
}
