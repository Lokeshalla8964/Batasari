import 'package:batasari/screens/chat/connect_screen.dart';
import 'package:batasari/services/connect_service.dart';
import 'package:batasari/services/verified_gate.dart';
import 'package:batasari/widgets/connect_person_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const woman = VerifiedStatus(VerifiedStep.verified, gender: "woman");
const man = VerifiedStatus(VerifiedStep.verified, gender: "man");

String day(int fromToday) => DateTime.now()
    .add(Duration(days: fromToday))
    .toIso8601String()
    .substring(0, 10);

/// A pretend database for Connect: two travellers, one connection, one
/// request waiting for you. Records every call.
class FakeConnect {
  final calls = <String>[];
  final people = <Map<String, dynamic>>[
    {
      "id": "11111111-aaaa-4aaa-8aaa-111111111111",
      "full_name": "Meera Rao",
      "home_city": "Hyderabad",
      "age": 27,
      "heading_to": "Goa",
      "heading_from": day(5),
      "heading_until": day(8),
      "online": true,
      "connection": "none",
    },
    {
      "id": "22222222-bbbb-4bbb-8bbb-222222222222",
      "full_name": "Kavya S",
      "home_city": "Bengaluru",
      "age": 24,
      "heading_to": "Hampi",
      "online": false,
      "connection": "connected",
    },
  ];
  final mine = <Map<String, dynamic>>[
    {
      "id": "22222222-bbbb-4bbb-8bbb-222222222222",
      "full_name": "Kavya S",
      "connection": "connected",
    },
    {
      "id": "33333333-cccc-4ccc-8ccc-333333333333",
      "full_name": "Asha K",
      "connection": "received",
    },
  ];

  Future<dynamic> call(String fn, Map<String, dynamic> params) async {
    calls.add(
      "$fn ${params.entries.map((e) => "${e.key}=${e.value}").join(" ")}"
          .trim(),
    );

    switch (fn) {
      case "connect_people":
        final place = params["p_place"] as String?;
        return [
          for (final p in people)
            if (place == null ||
                (p["heading_to"] as String?)?.toLowerCase().contains(
                      place.toLowerCase(),
                    ) ==
                    true)
              p,
        ];
      case "my_connections":
        return mine;
      case "my_heading":
        return null;
      case "connect_request":
        return "sent";
      default:
        return null;
    }
  }
}

void main() {
  late FakeConnect fake;

  setUp(() {
    // The scam warning has been seen already.
    SharedPreferences.setMockInitialValues({"scam_alert_connect": true});
    VerifiedGate.debugUserId = () => "me";
    VerifiedGate.debugSet(woman);
    fake = FakeConnect();
    ConnectService.debugRpc = fake.call;
  });

  tearDown(() {
    ConnectService.debugRpc = null;
    VerifiedGate.debugSet(null);
    VerifiedGate.debugUserId = null;
  });

  Future<void> open(WidgetTester t) async {
    await t.pumpWidget(const MaterialApp(home: ConnectScreen()));
    await t.pumpAndSettle();
  }

  group("Connect", () {
    testWidgets("shows people going places, not trips", (t) async {
      await open(t);

      expect(find.text("2 travellers on the move"), findsOneWidget);
      expect(find.text("Meera Rao, 27"), findsOneWidget);
      expect(find.text("Hyderabad · Online now"), findsOneWidget);
      expect(find.textContaining("Going to Goa"), findsOneWidget);

      // The trips board and its strip are gone from Connect.
      expect(find.text("This weekend"), findsNothing);
      expect(find.text("Day plans"), findsNothing);
      expect(find.textContaining("open trip"), findsNothing);
    });

    testWidgets("says how many connections and requests", (t) async {
      await open(t);

      final connections = find.ancestor(
        of: find.text("My connections"),
        matching: find.byType(InkWell),
      );
      final requests = find.ancestor(
        of: find.text("Requests"),
        matching: find.byType(InkWell),
      );

      expect(
        find.descendant(of: connections, matching: find.text("1")),
        findsOneWidget,
      );
      expect(
        find.descendant(of: requests, matching: find.text("1")),
        findsOneWidget,
      );
    });

    testWidgets("Connect sends a request and the button says so", (t) async {
      await open(t);

      final meera = find.ancestor(
        of: find.text("Meera Rao, 27"),
        matching: find.byType(ConnectPersonTile),
      );

      await t.tap(find.descendant(of: meera, matching: find.text("Connect")));
      await t.pumpAndSettle();

      expect(
        fake.calls,
        contains(
          "connect_request p_other=11111111-aaaa-4aaa-8aaa-111111111111",
        ),
      );
      expect(
        find.descendant(of: meera, matching: find.text("Requested")),
        findsOneWidget,
      );
      expect(find.textContaining("Request sent."), findsOneWidget);

      // Kavya is already a connection.
      final kavya = find.ancestor(
        of: find.text("Kavya S, 24"),
        matching: find.byType(ConnectPersonTile),
      );
      expect(
        find.descendant(of: kavya, matching: find.text("Connected")),
        findsOneWidget,
      );
    });

    testWidgets("women can filter for women; there's no Men chip for them", (
      t,
    ) async {
      await open(t);

      expect(find.text("Women"), findsOneWidget);
      expect(find.text("Men"), findsNothing);

      await t.tap(find.text("Women"));
      await t.pumpAndSettle();

      expect(fake.calls.last, contains("p_gender=woman"));
    });

    testWidgets("men get Men, not Women", (t) async {
      VerifiedGate.debugSet(man);
      await open(t);

      expect(find.text("Men"), findsOneWidget);
      expect(find.text("Women"), findsNothing);
    });

    testWidgets("Online now asks only for people online", (t) async {
      await open(t);

      await t.tap(find.text("Online now"));
      await t.pumpAndSettle();

      expect(fake.calls.last, contains("p_online_only=true"));
    });

    testWidgets("asks where you're going next", (t) async {
      await open(t);

      expect(find.text("Where are you going next?"), findsOneWidget);
      expect(find.text("Add"), findsOneWidget);
    });
  });

  group("dates", () {
    test("read the way people say them", () {
      expect(
        headingDates(DateTime(2026, 11, 12), DateTime(2026, 11, 15)),
        "12–15 Nov",
      );
      expect(
        headingDates(DateTime(2026, 11, 30), DateTime(2026, 12, 2)),
        "30 Nov – 2 Dec",
      );
      expect(headingDates(DateTime(2026, 11, 12), null), "from 12 Nov");
      expect(headingDates(null, null), "");
      expect(
        headingLine("Goa", DateTime(2026, 11, 12), DateTime(2026, 11, 12)),
        "Going to Goa · 12 Nov",
      );
      expect(headingLine(null, null, null), isNull);
    });
  });

  group("ConnectPerson", () {
    test("reads a row, with the Batasari ID people see", () {
      final p = ConnectPerson.fromRow({
        "id": "0b82b945-1234-4567-89ab-cdef01234567",
        "full_name": " Meera ",
        "age": 27,
        "online": true,
        "connection": "received",
      });

      expect(p.name, "Meera");
      expect(p.age, 27);
      expect(p.online, isTrue);
      expect(p.link, ConnectState.received);
      expect(p.batasariId, "0B82B945");
      expect(p.card.verified, isTrue);
    });
  });
}
