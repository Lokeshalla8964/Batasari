import 'dart:convert';

import 'package:batasari/services/traveller_search_service.dart';
import 'package:batasari/widgets/batasari_id.dart';
import 'package:batasari/widgets/traveller_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {"content-type": "application/json; charset=utf-8"},
);

Map<String, dynamic> _person(
  String name, {
  String? city = "Hyderabad",
  bool verified = false,
  bool isYou = false,
}) => {
  "id": "0b82b945-1111-2222-3333-444455556666",
  "batasariId": "0B82B945",
  "name": name,
  "photo": null,
  "homeCity": city,
  "verified": verified,
  "isYou": isYou,
};

/// A 393-wide phone at 125% text.
Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(
        size: Size(1080 / 2.75, 2400 / 2.75),
        textScaler: TextScaler.linear(1.25),
      ),
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: child,
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    TravellerSearchService.accessToken = () => "token-123";
  });

  tearDown(() {
    TravellerSearchService.client = null;
  });

  group("TravellerSearchService", () {
    test("signs the request and reads travellers", () async {
      TravellerSearchService.client = MockClient((request) async {
        expect(request.url.path, "/api/travellers/search");
        expect(request.url.queryParameters["q"], "ravi");
        expect(request.headers["Authorization"], "Bearer token-123");

        return _json({
          "success": true,
          "matchedBy": "name",
          "travellers": [
            _person("Ravi Kumar", verified: true),
            {"broken": true},
            _person("Ravi Teja", city: null),
          ],
        });
      });

      final found = await TravellerSearchService.search(" ravi ");

      expect(found.map((t) => t.name), ["Ravi Kumar", "Ravi Teja"]);
      expect(found.first.verified, isTrue);
      expect(found.first.batasariId, "0B82B945");
      expect(found.last.homeCity, isNull);
      expect(found.first.initials, "RK");
    });

    test("the server's own words on a refusal", () async {
      TravellerSearchService.client = MockClient(
        (_) async => _json({
          "success": false,
          "message": "Too many searches. Try again in a minute.",
        }, 429),
      );

      expect(
        () => TravellerSearchService.search("ravi"),
        throwsA(
          isA<TravellerSearchException>().having(
            (e) => e.message,
            "message",
            "Too many searches. Try again in a minute.",
          ),
        ),
      );
    });

    test("a server fault's details are not shown", () async {
      TravellerSearchService.client = MockClient(
        (_) async => _json({
          "success": false,
          "message": 'column "x" does not exist',
        }, 500),
      );

      expect(
        () => TravellerSearchService.search("ravi"),
        throwsA(
          isA<TravellerSearchException>().having(
            (e) => e.message,
            "message",
            TravellerSearchService.failedMessage,
          ),
        ),
      );
    });

    test("signed out: asked to sign in, nothing sent", () async {
      TravellerSearchService.accessToken = () => null;
      expect(TravellerSearchService.signedIn, isFalse);
      TravellerSearchService.client = MockClient((_) async {
        fail("should not be called");
      });

      expect(
        () => TravellerSearchService.search("ravi"),
        throwsA(
          isA<TravellerSearchException>().having(
            (e) => e.message,
            "message",
            "Sign in to find travellers.",
          ),
        ),
      );
    });

    test("three letters, or an ID", () {
      expect(TravellerSearchService.canSearch("ra"), isFalse);
      expect(TravellerSearchService.canSearch(" r a "), isFalse);
      expect(TravellerSearchService.canSearch("rav"), isTrue);
      expect(TravellerSearchService.canSearch("0B82B945"), isTrue);
    });
  });

  group("Connect search", () {
    testWidgets("waits for the pause, then lists who it found", (
      tester,
    ) async {
      final asked = <String>[];

      TravellerSearchService.client = MockClient((request) async {
        asked.add(request.url.queryParameters["q"]!);

        return _json({
          "success": true,
          "travellers": [
            _person("Ravi Kumar Venkata Subrahmanyam", verified: true),
            _person("Ravi Teja", isYou: true),
          ],
        });
      });

      await _pump(tester, const TravellerSearchResults(query: "ra"));
      expect(find.textContaining("at least 3 letters"), findsOneWidget);

      await _pump(tester, const TravellerSearchResults(query: "rav"));
      await _pump(tester, const TravellerSearchResults(query: "ravi"));
      await tester.pump(const Duration(milliseconds: 200));
      expect(asked, isEmpty);

      await tester.pump(TravellerSearchResults.pause);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();

      expect(asked, ["ravi"]);
      expect(find.text("2 travellers"), findsOneWidget);
      expect(find.text("Ravi Kumar Venkata Subrahmanyam"), findsOneWidget);
      expect(find.byIcon(Icons.verified), findsOneWidget);
      expect(find.text("(you)"), findsOneWidget);
      expect(find.text("Hyderabad"), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets("nobody found, and an error, say so", (tester) async {
      var status = 200;

      TravellerSearchService.client = MockClient(
        (_) async => status == 200
            ? _json({"success": true, "travellers": []})
            : _json({
                "success": false,
                "message": "Too many searches. Try again in a minute.",
              }, status),
      );

      await _pump(tester, const TravellerSearchResults(query: "Zzyzx"));
      await tester.pump(TravellerSearchResults.pause);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();

      expect(find.text("No travellers found"), findsOneWidget);

      status = 429;
      await _pump(tester, const TravellerSearchResults(query: "Zzyzxa"));
      await tester.pump(TravellerSearchResults.pause);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();

      expect(
        find.text("Too many searches. Try again in a minute."),
        findsOneWidget,
      );
      expect(find.text("Try again"), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets("Batasari ID row: fits at large text, and copies", (
    tester,
  ) async {
    String? copied;

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == "Clipboard.setData") {
          copied = (call.arguments as Map)["text"] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await _pump(tester, const BatasariIdRow(id: "0B82B945"));

    expect(tester.takeException(), isNull);
    expect(find.textContaining("0B82B945"), findsOneWidget);

    await tester.tap(find.byTooltip("Copy"));
    await tester.pump();

    expect(copied, "0B82B945");
    expect(find.text("Batasari ID copied"), findsOneWidget);
    expect(batasariIdInvite("0B82B945"), contains("0B82B945"));
  });
}
