// flutter test test/rider_help_test.dart
//
// Rider help (Lokesh's notebook, 4 Dec 2026): Start ride, Find help -
// Petrol, Repair, Trouble - with what's near, asking Verified riders
// within 10 km, and the one who says yes first going. The database's
// side is tested on its own (supabase/rider_help.sql); here, the app's.

import 'dart:convert';

import 'package:batasari/screens/bikers/bikers_screen.dart';
import 'package:batasari/screens/bikers/find_help_screen.dart';
import 'package:batasari/screens/bikers/help_rider_screen.dart';
import 'package:batasari/screens/bikers/ride_card.dart';
import 'package:batasari/screens/bikers/rider_help_parts.dart';
import 'package:batasari/services/background_location.dart';
import 'package:batasari/services/live_location_service.dart';
import 'package:batasari/services/nearby_service.dart';
import 'package:batasari/services/push_service.dart';
import 'package:batasari/services/rider_help_service.dart';
import 'package:batasari/services/verified_gate.dart';
import 'package:batasari/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A session that is never sent anywhere: enough to be signed in.
String _session() {
  String part(Map<String, Object> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll("=", "");

  final exp = DateTime(2099).millisecondsSinceEpoch ~/ 1000;
  final token =
      "${part({"alg": "HS256", "typ": "JWT"})}."
      "${part({"sub": "user-1", "exp": exp, "role": "authenticated", "aud": "authenticated"})}."
      "x";

  return jsonEncode({
    "access_token": token,
    "token_type": "bearer",
    "expires_in": 3600,
    "expires_at": exp,
    "refresh_token": "r",
    "user": {
      "id": "user-1",
      "aud": "authenticated",
      "role": "authenticated",
      "email": "test@example.com",
      "app_metadata": <String, Object>{},
      "user_metadata": <String, Object>{},
      "created_at": "2026-01-01T00:00:00Z",
    },
  });
}

Position _at(double lat, double lng) => Position(
  latitude: lat,
  longitude: lng,
  timestamp: DateTime(2026, 12, 4),
  accuracy: 10,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

String _ago(Duration d) => DateTime.now().subtract(d).toUtc().toIso8601String();

/// The database, as far as the app sees it.
class FakeRiders {
  final calls = <String, Map<String, dynamic>>{};
  final order = <String>[];

  Map<String, dynamic> home = {
    "verified": true,
    "help_others": false,
    "riding": false,
    "can_help": 0,
  };
  Map<String, dynamic>? mine;
  List<Map<String, dynamic>> forMe = [];
  Map<String, dynamic> position = {"riding": true, "last": 10, "news": []};
  String offerState = "going";

  Future<dynamic> call(String fn, Map<String, dynamic> params) async {
    calls[fn] = params;
    order.add(fn);

    switch (fn) {
      case "rider_help_home":
        return home;
      case "set_help_others":
        home = {...home, "help_others": params["p_on"]};
        return home;
      case "start_ride":
        home = {
          ...home,
          "riding": true,
          "riding_until": _ago(const Duration(hours: -12)),
        };
        return home;
      case "stop_ride":
        home = {...home, "riding": false};
        return home;
      case "set_ride_position":
        return position;
      case "ask_riders_for_help":
        mine = {
          "id": "req-1",
          "problem": params["p_problem"],
          "note": params["p_note"],
          "status": "open",
          "created_at": _ago(Duration.zero),
          "opened_at": _ago(Duration.zero),
          "alerted": 2,
          "helper": null,
          "messages": [],
        };
        home = {
          ...home,
          "asking": {
            "id": "req-1",
            "status": "open",
            "problem": params["p_problem"],
          },
        };
        return {"id": "req-1", "alerted": 2, "existing": false};
      case "my_rider_help":
        return mine;
      case "rider_help_for_me":
        return forMe;
      case "offer_rider_help":
        if (offerState == "going") {
          forMe = [
            for (final a in forMe)
              a["id"] == params["p_request"] ? going(a) : a,
          ];
        }
        return {"ok": offerState == "going", "state": offerState};
      default:
        return null;
    }
  }

  static Map<String, dynamic> alert({String state = "ask"}) => {
    "id": "req-9",
    "problem": "petrol",
    "note": "Need 1 litre - Pulsar 150",
    "alerted_at": _ago(const Duration(minutes: 2)),
    "state": state,
    "why": null,
    "distance_m": 3000,
    "way": "south-west",
    "asker": null,
    "lat": null,
    "lng": null,
    "messages": null,
  };

  static Map<String, dynamic> going(Map<String, dynamic> a) => {
    ...a,
    "state": "going",
    "asker": {"id": "u-asha", "name": "Asha", "photo": null, "verified": true},
    "lat": 17.4,
    "lng": 78.5,
    "spot_at": _ago(const Duration(minutes: 1)),
    "assigned_at": _ago(Duration.zero),
    "messages": [],
  };

  static Map<String, dynamic> coming({String status = "coming"}) => {
    "id": "req-1",
    "problem": "petrol",
    "note": "Near the bus stop",
    "status": status,
    "created_at": _ago(const Duration(minutes: 6)),
    "opened_at": _ago(const Duration(minutes: 6)),
    "alerted": 3,
    "helper": {
      "id": "u-ravi",
      "name": "Ravi",
      "photo": null,
      "verified": true,
      "distance_m": 3000,
      "seen_at": _ago(Duration.zero),
      "assigned_at": _ago(const Duration(minutes: 4)),
      "arrived_at": status == "arrived" ? _ago(Duration.zero) : null,
    },
    "messages": [
      {
        "id": 1,
        "mine": true,
        "body": "I'm by the bus stop, red Pulsar",
        "at": _ago(const Duration(minutes: 3)),
      },
      {
        "id": 2,
        "mine": false,
        "body": "10 minutes away",
        "at": _ago(const Duration(minutes: 2)),
      },
    ],
  };
}

NearbyResult _places(String category) => NearbyResult(
  attribution: "© OpenStreetMap contributors",
  fetchedAt: DateTime(2026, 12, 4),
  places: [
    if (category == "fuel") ...[
      const LivePlace(
        id: "1",
        name: "Indian Oil",
        kind: "Petrol pump",
        lat: 17.41,
        lng: 78.5,
        distanceM: 1200,
        notable: false,
        openingHours: "24/7",
      ),
      const LivePlace(
        id: "2",
        name: "HP Petrol Pump",
        kind: "Petrol pump",
        lat: 17.42,
        lng: 78.5,
        distanceM: 2600,
        notable: false,
        phone: "+91 40 2345 6789",
      ),
      const LivePlace(
        id: "3",
        name: "Bharat Petroleum",
        kind: "Petrol pump",
        lat: 17.43,
        lng: 78.5,
        distanceM: 4100,
        notable: false,
      ),
      const LivePlace(
        id: "4",
        name: "Petrol pump",
        kind: "Petrol pump",
        lat: 17.44,
        lng: 78.5,
        distanceM: 6800,
        notable: false,
      ),
    ],
    if (category == "repair") ...[
      const LivePlace(
        id: "r1",
        name: "Sri Sai Puncture Shop",
        kind: "Tyres & puncture",
        lat: 17.401,
        lng: 78.5,
        distanceM: 700,
        notable: false,
        phone: "+91 98480 12345",
      ),
      const LivePlace(
        id: "r2",
        name: "Raju Motors",
        kind: "Mechanic",
        lat: 17.41,
        lng: 78.5,
        distanceM: 1900,
        notable: false,
      ),
    ],
    if (category == "emergency") ...[
      const LivePlace(
        id: "5",
        name: "Police Station",
        kind: "Police",
        lat: 17.41,
        lng: 78.5,
        distanceM: 900,
        notable: false,
      ),
    ],
  ],
);

void main() {
  late FakeRiders server;
  late List<Map<dynamic, dynamic>> shown;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: "https://test.invalid",
      publishableKey: "test-publishable-key",
    );
    await Supabase.instance.client.auth.setInitialSession(_session());
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = FakeRiders();
    shown = [];
    RiderHelpService.debugReset();
    RiderHelpService.debugRpc = server.call;
    RiderHelpService.debugShown = shown.add;
    PushService.active = false;
    LiveLocationService.debugHere = () async => _at(17.4, 78.5);
    BackgroundLocation.debugPositions = () => const Stream.empty();
    HelpPlaces.debugLoad = (category, lat, lng) async => _places(category);
    VerifiedGate.debugUserId = () => "user-1";
    VerifiedGate.debugSet(const VerifiedStatus(VerifiedStep.verified));
  });

  tearDown(() {
    BackgroundLocation.release(BackgroundLocation.ride);
    BackgroundLocation.release(BackgroundLocation.help);
    RiderHelpService.debugRpc = null;
    RiderHelpService.debugShown = null;
    LiveLocationService.debugHere = null;
    BackgroundLocation.debugPositions = null;
    HelpPlaces.debugLoad = null;
    VerifiedGate.debugUserId = null;
  });

  Future<void> show(
    WidgetTester tester,
    Widget screen, {
    double width = 393,
  }) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = Size(width * 3, 1800 * 3);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: screen),
      ),
    );
    await tester.pumpAndSettle();
  }

  group("words", () {
    test("distances read the same as the database says them", () {
      expect(helpDistance(80), "100 m");
      expect(helpDistance(940), "900 m");
      expect(helpDistance(950), "1 km");
      expect(helpDistance(2600), "2.5 km");
      expect(helpDistance(3000), "3 km");
      expect(helpDistance(12400), "12 km");
    });

    test("how long ago", () {
      final now = DateTime(2026, 12, 4, 10);
      expect(
        helpAgo(now.subtract(const Duration(seconds: 20)), now: now),
        "just now",
      );
      expect(
        helpAgo(now.subtract(const Duration(minutes: 4)), now: now),
        "4 min ago",
      );
      expect(
        helpAgo(now.subtract(const Duration(hours: 1)), now: now),
        "1 hour ago",
      );
    });
  });

  group("the service", () {
    test("a ride or a request keeps the GPS on; neither, off", () async {
      server.home = {...server.home, "riding": true};
      await RiderHelpService.refresh();
      expect(BackgroundLocation.isWanted(BackgroundLocation.ride), isTrue);
      expect(BackgroundLocation.isWanted(BackgroundLocation.help), isFalse);

      server.home = {
        ...server.home,
        "riding": false,
        "asking": {"id": "r", "status": "open", "problem": "petrol"},
      };
      await RiderHelpService.refresh();
      expect(BackgroundLocation.isWanted(BackgroundLocation.ride), isFalse);
      expect(BackgroundLocation.isWanted(BackgroundLocation.help), isTrue);

      server.home = {...server.home, "asking": null};
      await RiderHelpService.refresh();
      expect(BackgroundLocation.isWanted(BackgroundLocation.help), isFalse);
    });

    test(
      "on a ride, where you are goes every few minutes - or when you've moved",
      () async {
        server.home = {...server.home, "riding": true};
        await RiderHelpService.refresh();

        await RiderHelpService.sendPosition(17.4, 78.5);
        await RiderHelpService.sendPosition(17.4001, 78.5);
        expect(
          server.order.where((f) => f == "set_ride_position").length,
          1,
          reason: "a minute later, same place: not yet",
        );

        await RiderHelpService.sendPosition(17.42, 78.5);
        expect(
          server.order.where((f) => f == "set_ride_position").length,
          2,
          reason: "2 km on: at once",
        );
      },
    );

    test(
      "the first position only learns where news is up to; then what's new shows",
      () async {
        server.home = {...server.home, "riding": true};
        await RiderHelpService.refresh();

        server.position = {"riding": true, "last": 41, "news": []};
        await RiderHelpService.sendPosition(17.4, 78.5);
        expect(server.calls["set_ride_position"]!["p_after"], isNull);

        server.position = {
          "riding": true,
          "last": 42,
          "news": [
            {
              "id": 42,
              "request": "req-9",
              "role": "helper",
              "kind": "new",
              "title": "A rider near you needs petrol",
              "body":
                  "About 3 km south-west of you. The first rider to say yes goes.",
              "quiet": false,
            },
          ],
        };
        await RiderHelpService.sendPosition(17.45, 78.5);
        expect(server.calls["set_ride_position"]!["p_after"], 41);
        expect(shown.single["title"], "A rider near you needs petrol");
      },
    );

    test("with push on, Firebase shows them - not twice", () async {
      PushService.active = true;
      await RiderHelpService.showNews([
        {
          "request": "req-9",
          "role": "helper",
          "title": "A rider near you needs petrol",
        },
      ]);
      expect(shown, isEmpty);
      PushService.active = false;
    });

    test("a tap on one opens the right screen", () {
      final asker = jsonDecode(
        RiderHelpService.payloadFor(request: "r1", role: "asker"),
      );
      final helper = jsonDecode(
        RiderHelpService.payloadFor(request: "r1", role: "helper"),
      );
      expect(asker, {
        "kind": "rider_help",
        "request_id": "r1",
        "role": "asker",
      });
      expect(helper["role"], "helper");
    });
  });

  group("the ride card", () {
    testWidgets("not riding: Start ride and Find help", (tester) async {
      await show(tester, const RideCard());

      expect(find.text("Riding today?"), findsOneWidget);
      expect(find.text("Start ride"), findsOneWidget);
      expect(find.text("Find help"), findsOneWidget);
    });

    testWidgets("the first Start ride asks once what it means, then starts", (
      tester,
    ) async {
      await show(tester, const RideCard());

      await tester.tap(find.text("Start ride"));
      await tester.pumpAndSettle();
      expect(find.text("Help riders near you?"), findsOneWidget);
      expect(find.textContaining("Nobody sees where you are"), findsOneWidget);

      await tester.tap(find.text("Yes, start my ride"));
      await tester.pumpAndSettle();

      expect(server.calls["set_help_others"], {"p_on": true});
      expect(server.calls["start_ride"], {"p_lat": 17.4, "p_lng": 78.5});
      expect(find.text("On a ride"), findsOneWidget);
      expect(find.text("Stop ride"), findsOneWidget);
      expect(BackgroundLocation.isWanted(BackgroundLocation.ride), isTrue);
    });

    testWidgets("said no: nothing starts", (tester) async {
      await show(tester, const RideCard());

      await tester.tap(find.text("Start ride"));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Not now"));
      await tester.pumpAndSettle();

      expect(server.calls.containsKey("start_ride"), isFalse);
      expect(find.text("Start ride"), findsOneWidget);
    });

    testWidgets("a rider near you needs help: a line that opens them", (
      tester,
    ) async {
      server.home = {
        ...server.home,
        "help_others": true,
        "riding": true,
        "can_help": 1,
      };
      server.forMe = [FakeRiders.alert()];
      await show(tester, const RideCard());

      await tester.tap(find.text("A rider near you needs help"));
      await tester.pumpAndSettle();
      expect(find.text("A rider needs petrol"), findsOneWidget);
    });
  });

  group("Find help", () {
    testWidgets(
      "Petrol: the pumps near you, nearest first, and asking riders",
      (tester) async {
        await show(tester, const FindHelpScreen());

        expect(find.text("WHAT'S WRONG?"), findsOneWidget);
        await tester.tap(find.text("Petrol"));
        await tester.pumpAndSettle();

        expect(find.text("Petrol pumps near you"), findsOneWidget);
        expect(find.text("Indian Oil"), findsOneWidget);
        expect(find.text("Bharat Petroleum"), findsOneWidget);
        expect(
          find.text("Show all 4"),
          findsOneWidget,
          reason: "three shown, the rest a tap away",
        );
        expect(find.byTooltip("Directions"), findsNWidgets(3));
        expect(
          find.byTooltip("Call"),
          findsOneWidget,
          reason: "only the one with a number",
        );

        await tester.enterText(
          find.byType(TextField),
          "Need 1 litre - Pulsar 150",
        );
        await tester.ensureVisible(find.text("Ask riders near me"));
        await tester.tap(find.text("Ask riders near me"));
        await tester.pumpAndSettle();

        expect(server.calls["ask_riders_for_help"], {
          "p_problem": "petrol",
          "p_note": "Need 1 litre - Pulsar 150",
          "p_lat": 17.4,
          "p_lng": 78.5,
        });
        expect(find.text("Asking riders near you"), findsOneWidget);
        expect(
          find.textContaining("2 Verified riders within 10 km have your alert"),
          findsOneWidget,
        );
        expect(find.text("I don't need help now"), findsOneWidget);
      },
    );

    testWidgets("Trouble: Call 112 and your emergency contacts first", (
      tester,
    ) async {
      await show(tester, const FindHelpScreen());

      await tester.tap(find.text("Trouble"));
      await tester.pumpAndSettle();

      expect(find.text("Call 112"), findsOneWidget);
      expect(find.text("Message my emergency contacts"), findsOneWidget);
      expect(find.text("Police and hospitals near you"), findsOneWidget);
      final call = tester.getTopLeft(find.text("Call 112")).dy;
      final list = tester
          .getTopLeft(find.text("Police and hospitals near you"))
          .dy;
      expect(call, lessThan(list));
    });

    testWidgets("someone's coming: who, how far, the chat", (tester) async {
      server.mine = FakeRiders.coming();
      await show(tester, const FindHelpScreen());

      expect(find.text("Ravi is coming"), findsOneWidget);
      expect(find.text("About 3 km away\nUpdated just now"), findsOneWidget);
      expect(find.text("10 minutes away"), findsOneWidget);
      expect(
        find.text("WHAT'S WRONG?"),
        findsNothing,
        reason: "one request at a time",
      );

      await tester.enterText(find.byType(TextField), "Thanks!");
      await tester.tap(find.byTooltip("Send"));
      await tester.pumpAndSettle();
      expect(server.calls["send_rider_help_message"], {
        "p_request": "req-1",
        "p_body": "Thanks!",
      });

      await tester.tap(find.text("Ravi is here"));
      await tester.pumpAndSettle();
      expect(server.calls["rider_help_here"], {"p_request": "req-1"});
    });

    testWidgets("sending them back asks first", (tester) async {
      server.mine = FakeRiders.coming();
      await show(tester, const FindHelpScreen());

      await tester.tap(find.byTooltip("More"));
      await tester.pumpAndSettle();
      expect(find.text("Report Ravi"), findsOneWidget);
      expect(find.text("Block Ravi"), findsOneWidget);

      await tester.tap(find.text("Send Ravi back"));
      await tester.pumpAndSettle();
      expect(find.text("Send Ravi back?"), findsOneWidget);
      await tester.tap(find.text("Send back"));
      await tester.pumpAndSettle();
      expect(server.calls["send_back_rider_helper"], {"p_request": "req-1"});
    });

    testWidgets("they're here: I'm sorted closes it as done", (tester) async {
      server.mine = FakeRiders.coming(status: "arrived");
      await show(tester, const FindHelpScreen());

      expect(find.text("Ravi is here"), findsOneWidget);
      await tester.tap(find.text("I'm sorted - thanks, Ravi"));
      await tester.pumpAndSettle();
      expect(server.calls["finish_rider_help"], {
        "p_request": "req-1",
        "p_how": "done",
      });
    });
  });

  group("Help a rider", () {
    testWidgets(
      "before saying yes: what, how far, which way - not who or where",
      (tester) async {
        server.forMe = [FakeRiders.alert()];
        await show(tester, const HelpRiderScreen(requestId: "req-9"));

        expect(find.text("A rider needs petrol"), findsOneWidget);
        expect(
          find.text("About 3 km south-west of you · 2 min ago"),
          findsOneWidget,
        );
        expect(find.textContaining("Need 1 litre"), findsOneWidget);
        expect(find.text("Directions"), findsNothing);

        await tester.tap(find.text("I can help"));
        await tester.pumpAndSettle();

        expect(server.calls["offer_rider_help"], {"p_request": "req-9"});
        expect(find.text("Asha needs petrol"), findsOneWidget);
        expect(find.text("Directions"), findsOneWidget);
        expect(find.text("I'm here"), findsOneWidget);
        expect(find.text("Chat with Asha".toUpperCase()), findsOneWidget);
        expect(
          find.text("On my way"),
          findsOneWidget,
          reason: "a one-tap line",
        );
        expect(find.text("I can't come"), findsOneWidget);
      },
    );

    testWidgets("someone else said yes first: thanks, and nothing more", (
      tester,
    ) async {
      server.forMe = [FakeRiders.alert()];
      server.offerState = "taken";
      await show(tester, const HelpRiderScreen(requestId: "req-9"));

      await tester.tap(find.text("I can help"));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.text("Another rider said yes first - thanks for being there."),
        findsOneWidget,
      );
    });

    testWidgets("can't help now: a button beside I can help, said kindly", (
      tester,
    ) async {
      server.forMe = [FakeRiders.alert()];
      await show(tester, const HelpRiderScreen(requestId: "req-9"));

      expect(find.text("Not this time"), findsNothing);
      final yes = tester.getCenter(find.text("I can help"));
      final no = tester.getCenter(find.text("Can't help now"));
      expect((yes.dy - no.dy).abs(), lessThan(2), reason: "side by side");
      expect(no.dx, greaterThan(yes.dx));
      expect(
        find.ancestor(
          of: find.text("Can't help now"),
          matching: find.byType(OutlinedButton),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text("Can't help now"));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(server.calls["decline_rider_help"], {"p_request": "req-9"});
      expect(
        find.text("Okay. Other riders near them have the alert too."),
        findsOneWidget,
      );
    });

    testWidgets("nothing to help with: says so", (tester) async {
      await show(tester, const HelpRiderScreen());
      expect(find.text("No rider near you needs help now"), findsOneWidget);
    });
  });

  group("Bikers > Garages", () {
    testWidgets("Rentals is gone; Garages lists repair shops, then pumps", (
      tester,
    ) async {
      await show(tester, const BikersScreen());

      expect(find.text("Rentals"), findsNothing);
      await tester.tap(find.text("Garages"));
      await tester.pumpAndSettle();

      expect(find.text("Sri Sai Puncture Shop"), findsOneWidget);
      expect(find.text("Raju Motors"), findsOneWidget);
      expect(
        find.text("Map data © OpenStreetMap contributors"),
        findsOneWidget,
      );

      await tester.tap(find.text("Petrol pumps"));
      await tester.pumpAndSettle();

      expect(find.text("Indian Oil"), findsOneWidget);
      expect(
        find.text("Petrol pump"),
        findsOneWidget,
        reason: "all four, no Show all",
      );
      expect(find.textContaining("Show all"), findsNothing);
      expect(find.text("Sri Sai Puncture Shop"), findsNothing);
    });

    testWidgets("no location: says why, and can try again", (tester) async {
      LiveLocationService.debugHere = () async => throw Exception("off");
      await show(tester, const BikersScreen());

      await tester.tap(find.text("Garages"));
      await tester.pumpAndSettle();

      expect(
        find.textContaining("needed to show what's near you"),
        findsOneWidget,
      );
      expect(find.text("Try again"), findsOneWidget);
    });
  });

  group("narrow phones, big text", () {
    for (final scale in [1.3, 2.0]) {
      testWidgets("nothing overflows at 320 dp, ${scale}x text", (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        server.home = {
          ...server.home,
          "help_others": true,
          "riding": true,
          "can_help": 2,
        };
        await show(
          tester,
          const SingleChildScrollView(child: RideCard()),
          width: 320,
        );
        expect(tester.takeException(), isNull);

        server.mine = FakeRiders.coming();
        await show(tester, const FindHelpScreen(), width: 320);
        expect(tester.takeException(), isNull);

        server.mine = null;
        await show(
          tester,
          const FindHelpScreen(problem: HelpProblem.petrol),
          width: 320,
        );
        expect(tester.takeException(), isNull);

        server.forMe = [FakeRiders.alert()];
        await show(tester, const HelpRiderScreen(), width: 320);
        expect(tester.takeException(), isNull);

        server.forMe = [FakeRiders.going(FakeRiders.alert())];
        await show(tester, const HelpRiderScreen(), width: 320);
        expect(tester.takeException(), isNull);

        await show(tester, const BikersScreen(), width: 320);
        await tester.tap(find.text("Garages"));
        await tester.pumpAndSettle();
        await tester.tap(find.text("Petrol pumps"));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
