import 'dart:convert';

import 'package:batasari/screens/chat/connect_screen.dart';
import 'package:batasari/services/connect_service.dart';
import 'package:batasari/services/traveller_search_service.dart';
import 'package:batasari/services/verified_gate.dart';
import 'package:batasari/widgets/connect_person_tile.dart';
import 'package:batasari/widgets/traveller_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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

  /// Your verified group, and whether you've chosen only your group.
  String group = "woman";
  bool own = false;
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
      "verified_gender": "woman",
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
      case "my_mode":
        return {
          "connect_mode": own ? "own" : "all",
          "verified_gender": group == "unspecified" ? null : group,
          "is_verified": true,
        };
      case "set_connect_mode":
        own = params["p_mode"] == "own";
        return params["p_mode"];
      case "connect_request":
        return "sent";
      default:
        return null;
    }
  }
}

void main() {
  late FakeConnect fake;

  late List<String> nameSearches;

  setUp(() {
    // The scam warning has been seen already.
    SharedPreferences.setMockInitialValues({
      "scam_alert_connect": true,
      "connect_women_start_test": true,
    });
    VerifiedGate.debugUserId = () => "me";
    VerifiedGate.debugSet(woman);
    fake = FakeConnect();
    ConnectService.debugRpc = fake.call;

    // Name and Batasari ID search: one Ravi, found by name or by ID.
    nameSearches = [];
    TravellerSearchService.accessToken = () => "test-token";
    TravellerSearchService.client = MockClient((request) async {
      final q = request.url.queryParameters["q"] ?? "";
      nameSearches.add(q);
      final ravi = q.toLowerCase().startsWith("rav") || q == "7009FEBD";
      return http.Response(
        jsonEncode({
          "success": true,
          "travellers": [
            if (ravi)
              {
                "id": "7009febd-0000-4000-8000-000000000000",
                "batasariId": "7009FEBD",
                "name": "Ravi Teja",
                "homeCity": "Vijayawada",
                "verified": true,
              },
          ],
        }),
        200,
      );
    });
  });

  tearDown(() {
    ConnectService.debugRpc = null;
    TravellerSearchService.client = null;
    VerifiedGate.debugSet(null);
    VerifiedGate.debugUserId = null;
  });

  Future<void> search(WidgetTester t, String text) async {
    await t.enterText(find.byType(TextField).first, text);
    await t.pump(const Duration(milliseconds: 500));
    await t.pumpAndSettle();
  }

  Future<void> open(WidgetTester t) async {
    // A tall phone, so every card in the list is built.
    t.view.physicalSize = const Size(1080, 4800);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);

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

    testWidgets("a woman's first visit starts on Women", (t) async {
      SharedPreferences.setMockInitialValues({"scam_alert_connect": true});
      await open(t);

      expect(fake.calls, contains("set_connect_mode p_mode=own"));
      expect(fake.own, isTrue);
      final women = t.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, "Women"),
      );
      expect(women.selected, isTrue);
      expect(
        find.text("Only women can see you. Tap All to be seen by everyone."),
        findsOneWidget,
      );

      // She can go to All, and it stays All next time.
      await t.tap(find.text("All"));
      await t.pumpAndSettle();
      expect(fake.own, isFalse);
      expect(
        find.text("Everyone can see you. Tap Women so only women can see you."),
        findsOneWidget,
      );

      fake.calls.clear();
      await t.pumpWidget(const SizedBox());
      await open(t);
      expect(fake.calls.contains("set_connect_mode p_mode=own"), isFalse);
      expect(fake.own, isFalse);
    });

    testWidgets("a woman can choose to be seen only by women", (t) async {
      await open(t);

      expect(find.text("All"), findsOneWidget);
      expect(find.text("Women"), findsOneWidget);
      expect(find.text("Men"), findsNothing);

      fake.calls.clear();
      await t.tap(find.text("Women"));
      await t.pumpAndSettle();

      expect(fake.calls.first, "set_connect_mode p_mode=own");
      expect(fake.calls.any((c) => c.startsWith("connect_people")), isTrue);
      expect(
        find.text("Only women can see you. Tap All to be seen by everyone."),
        findsOneWidget,
      );
    });

    testWidgets("a man has no own group: All and Online now", (t) async {
      VerifiedGate.debugSet(man);
      fake.group = "man";
      await open(t);

      expect(find.text("All"), findsOneWidget);
      expect(find.text("Online now"), findsOneWidget);
      expect(find.text("Men"), findsNothing);
      expect(find.text("Women"), findsNothing);
      expect(
        find.text(
          "Everyone can see you, except women who choose to see only women.",
        ),
        findsOneWidget,
      );
      expect(fake.calls.any((c) => c.startsWith("set_connect_mode")), isFalse);
    });

    testWidgets("the choice is remembered", (t) async {
      fake.own = true;
      await open(t);

      final women = t.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, "Women"),
      );
      expect(women.selected, isTrue);
      expect(find.textContaining("Only women can see you"), findsOneWidget);
    });

    testWidgets("every card shows the traveller's gender", (t) async {
      await open(t);

      expect(find.text("Female · Bengaluru"), findsOneWidget);
    });

    testWidgets("Prefer not to say has its own group too", (t) async {
      fake.group = "unspecified";
      await open(t);

      expect(find.text("Prefer not to say"), findsOneWidget);
      expect(find.text("Women"), findsNothing);
      expect(find.text("Men"), findsNothing);
    });

    testWidgets("Online now asks only for people online", (t) async {
      await open(t);

      expect(find.text("Hyderabad · Online now"), findsOneWidget);

      await t.ensureVisible(find.text("Online now"));
      await t.tap(find.text("Online now"));
      await t.pumpAndSettle();

      expect(fake.calls.last, contains("p_online_only=true"));
    });

    testWidgets("Language and Age are Premium filters, not sent until chosen", (t) async {
      await open(t);

      // The chips scroll sideways; the Premium ones come after Online now.
      await t.drag(find.text("Online now"), const Offset(-400, 0));
      await t.pumpAndSettle();

      expect(find.text("Language"), findsOneWidget);
      expect(find.text("Age"), findsOneWidget);
      expect(find.byIcon(Icons.workspace_premium), findsNWidgets(2));
      expect(fake.calls.where((c) => c.startsWith("connect_people")).last, isNot(contains("p_language")));
      expect(fake.calls.where((c) => c.startsWith("connect_people")).last, isNot(contains("p_min_age")));
    });

    test("a member's filters reach the database", () async {
      await ConnectService.people(language: "Telugu", minAge: 25, maxAge: 34);

      expect(fake.calls.last, contains("p_language=Telugu"));
      expect(fake.calls.last, contains("p_min_age=25"));
      expect(fake.calls.last, contains("p_max_age=34"));

      await ConnectService.people(minAge: 45);
      expect(fake.calls.last, contains("p_min_age=45"));
      expect(fake.calls.last, isNot(contains("p_max_age")));
    });

    testWidgets("one box finds a Batasari ID", (t) async {
      await open(t);
      await search(t, "7009FEBD");

      expect(nameSearches, contains("7009FEBD"));
      expect(find.text("Batasari ID 7009FEBD"), findsOneWidget);
      expect(find.byType(TravellerTile), findsOneWidget);
      expect(find.text("Ravi Teja"), findsOneWidget);
      // An ID is nobody's destination: no place search for it.
      expect(fake.calls.where((c) => c.contains("7009FEBD")), isEmpty);
    });

    testWidgets("one box finds people going to a place", (t) async {
      await open(t);
      await search(t, "Goa");

      expect(fake.calls.last, contains("p_place=Goa"));
      expect(find.text("1 going to Goa"), findsOneWidget);
      expect(find.text("Meera Rao, 27"), findsOneWidget);
      expect(find.text("Kavya S, 24"), findsNothing);
    });

    testWidgets("one box finds people by name", (t) async {
      await open(t);
      await search(t, "Ravi");

      expect(find.text('Named "Ravi"'), findsOneWidget);
      expect(find.text("Ravi Teja"), findsOneWidget);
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
