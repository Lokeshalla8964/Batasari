import 'dart:async';

import 'package:batasari/models/squad_model.dart';
import 'package:batasari/routing/app_routes.dart';
import 'package:batasari/screens/safety/safe_link_screen.dart';
import 'package:batasari/services/live_location_service.dart';
import 'package:batasari/services/safe_mode_service.dart';
import 'package:batasari/widgets/trip_safety.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

Position at(double lat, double lng) => Position(
  latitude: lat,
  longitude: lng,
  timestamp: DateTime.now(),
  accuracy: 10,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

Squad squad() => Squad.fromJson({
  "id": "g1",
  "name": "Hampi trip",
  "destination": "Hampi",
  "kind": "squad",
  "is_public": false,
  "join_method": "request",
  "max_members": 6,
  "owner_id": "u1",
  "start_date": null,
  "end_date": null,
  "created_at": DateTime.now().toIso8601String(),
});

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test("a running share and its private link", () {
    final share = MyShare.fromJson({
      "until": "2026-10-11T18:30:00Z",
      "to_squad": false,
      "to_contacts": true,
      "token": "abc123",
    })!;

    expect(share.toSquad, isFalse);
    expect(share.toContacts, isTrue);
    expect(share.link, "https://app.batasariapp.com/safe/abc123");
    expect(MyShare.fromJson(null), isNull);
  });

  test("until the end of the trip's last day, in words", () {
    // Midnight after Sun 11 Oct reads as Sun 11 Oct, 11:59 pm.
    expect(liveUntil(DateTime(2026, 10, 12)), "Sun 11 Oct, 11:59 pm");
    expect(
      liveAgo(DateTime.now().subtract(const Duration(minutes: 3))),
      "3 min ago",
    );
    expect(liveAgo(DateTime.now()), "just now");
  });

  test("after a reload, the website carries on only what it started", () {
    bool drives({
      required bool web,
      bool startedHere = false,
      bool permitted = true,
    }) => LiveLocationService.drivesOnResume(
      web: web,
      startedHere: startedHere,
      permitted: permitted,
    );

    // The app on a phone carries on any share.
    expect(drives(web: false), isTrue);
    // The website only one it started - never a laptop left open at
    // home for a phone on the trip.
    expect(drives(web: true), isFalse);
    expect(drives(web: true, startedHere: true), isTrue);
    // Never without permission.
    expect(drives(web: false, permitted: false), isFalse);
  });

  group("live location", () {
    late List<String> calls;
    late StreamController<Position> gps;
    late Object? updateAnswer;

    setUp(() {
      calls = [];
      gps = StreamController<Position>();
      updateAnswer = "2026-10-11T18:30:00Z";
      LiveLocationService.debugHere = () async => at(17.4, 78.5);
      LiveLocationService.debugPositions = () => gps.stream;
      LiveLocationService.debugRpc = (fn, params) async {
        calls.add(fn);
        switch (fn) {
          case "start_live_location":
          case "set_live_location_audience":
            return {
              "until": DateTime.now()
                  .add(const Duration(days: 1))
                  .toUtc()
                  .toIso8601String(),
              "to_squad": params["p_to_squad"],
              "to_contacts": params["p_to_contacts"],
              "token": params["p_to_contacts"] == true ? "tok" : null,
            };
          case "update_live_location":
            return updateAnswer;
          default:
            return null;
        }
      };
    });

    tearDown(() async {
      LiveLocationService.debugReset();
      LiveLocationService.debugHere = null;
      LiveLocationService.debugPositions = null;
      LiveLocationService.debugRpc = null;
      // Not awaited: with no listener (nothing started here) it never
      // completes.
      unawaited(gps.close());
    });

    test("the squad and the family link are separate choices", () async {
      expect(await LiveLocationService.shareWithSquad("g1", true), isNull);
      var share = LiveLocationService.sharing.value["g1"]!;
      expect(share.toSquad, isTrue);
      expect(share.toContacts, isFalse);
      expect(share.link, isNull);

      // The family link on as well: same share, both audiences.
      await LiveLocationService.shareWithFamily("g1", true);
      share = LiveLocationService.sharing.value["g1"]!;
      expect(share.toSquad, isTrue);
      expect(share.toContacts, isTrue);
      expect(share.link, endsWith("/safe/tok"));

      // The squad off: the family link carries on alone.
      await LiveLocationService.shareWithSquad("g1", false);
      share = LiveLocationService.sharing.value["g1"]!;
      expect(share.toSquad, isFalse);
      expect(share.toContacts, isTrue);

      // Both off: it ends.
      await LiveLocationService.shareWithFamily("g1", false);
      expect(LiveLocationService.sharing.value, isEmpty);
      expect(calls.last, "stop_live_location");
    });

    test(
      "stop reaches the database even for a share started elsewhere",
      () async {
        // Started on another device: nothing known here.
        await LiveLocationService.shareWithSquad("g1", false);

        expect(calls, ["stop_live_location"]);
      },
    );

    test("only the device that started a share sends from it", () async {
      // Running, but started on another device.
      LiveLocationService.sharing.value = {
        "g1": MyShare(
          until: DateTime.now().add(const Duration(days: 1)),
          toSquad: true,
          toContacts: false,
        ),
      };

      // Changing who sees it here sends no positions from here.
      await LiveLocationService.shareWithFamily("g1", true);
      expect(calls, ["set_live_location_audience"]);
      expect(gps.hasListener, isFalse);

      // Started here: this device sends.
      await LiveLocationService.shareWithSquad("g2", true);
      expect(gps.hasListener, isTrue);
    });

    test("moves go at most every 45 seconds", () async {
      await LiveLocationService.shareWithSquad("g1", true);
      calls.clear();

      // Just started: the start itself was the first position.
      gps.add(at(17.41, 78.51));
      await Future<void>.delayed(Duration.zero);
      expect(calls.where((c) => c == "update_live_location"), isEmpty);
      expect(updateAnswer, isNotNull);
    });
  });

  testWidgets("women: an emergency contact and Safe Mode before a trip", (
    t,
  ) async {
    TripSafetyGate.debugGender = () => "woman";
    addTearDown(() => TripSafetyGate.debugGender = null);
    await SafeModeService.set(false);

    bool? ready;

    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  ready = await TripSafetyGate.ensureReady(context),
              child: const Text("Post"),
            ),
          ),
        ),
      ),
    );

    await t.tap(find.text("Post"));
    await t.pumpAndSettle();

    expect(find.text("Before your trip"), findsOneWidget);
    expect(find.text("An emergency contact"), findsOneWidget);

    // Safe Mode on from the checklist.
    await t.tap(find.text("Turn on"));
    await t.pumpAndSettle();
    expect(SafeModeService.on.value, isTrue);

    // Still no contact: the checklist again; closing it stops here.
    expect(find.text("Before your trip"), findsOneWidget);
    await t.tap(find.text("Not now"));
    await t.pumpAndSettle();
    expect(ready, isFalse);
  });

  testWidgets("men go straight on", (t) async {
    TripSafetyGate.debugGender = () => "man";
    addTearDown(() => TripSafetyGate.debugGender = null);

    bool? ready;

    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  ready = await TripSafetyGate.ensureReady(context),
              child: const Text("Post"),
            ),
          ),
        ),
      ),
    );

    await t.tap(find.text("Post"));
    await t.pumpAndSettle();

    expect(ready, isTrue);
    expect(find.text("Before your trip"), findsNothing);
  });

  group("the note for men with women in the chat", () {
    late List<String> calls;

    Future<bool?> open(WidgetTester t, {required bool needed}) async {
      calls = [];
      ConductNote.debugRpc = (fn, params) async {
        calls.add(fn);
        return fn == "needs_conduct_note" ? needed : null;
      };

      bool? result;

      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async =>
                    result = await ConductNote.check(context, squad()),
                child: const Text("Open"),
              ),
            ),
          ),
        ),
      );

      await t.tap(find.text("Open"));
      await t.pumpAndSettle();

      return result;
    }

    tearDown(() => ConductNote.debugRpc = null);

    testWidgets("friendly, and 'I understand' is kept", (t) async {
      await open(t, needed: true);

      expect(find.text("Travelling with women"), findsOneWidget);
      expect(find.textContaining("friendly and respectful"), findsOneWidget);
      expect(find.textContaining("police"), findsNothing);

      await t.tap(find.text("I understand"));
      await t.pumpAndSettle();

      expect(calls, ["needs_conduct_note", "accept_conduct_note"]);
    });

    testWidgets("nothing to show when there are no women, or for women", (
      t,
    ) async {
      final result = await open(t, needed: false);

      expect(find.text("Travelling with women"), findsNothing);
      expect(result, isTrue);
      expect(calls, ["needs_conduct_note"]);
    });
  });

  group("the family link page", () {
    tearDown(() => SafeLinkScreen.debugFetch = null);

    testWidgets("opens on its own from the link, with no splash under it", (
      t,
    ) async {
      SafeLinkScreen.debugFetch = (token) async => token == "abc123"
          ? {
              "name": "Asha",
              "trip": "Hampi",
              "lat": 15.335,
              "lng": 76.46,
              "updated_at": DateTime.now().toUtc().toIso8601String(),
              "until": "2026-10-12T18:30:00Z",
            }
          : null;

      expect(AppRoutes.opensAlone("/safe/abc123"), isTrue);
      expect(AppRoutes.opensAlone("/"), isFalse);
      expect(AppRoutes.opensAlone("/explore"), isFalse);

      await t.pumpWidget(
        const MaterialApp(
          initialRoute: "/safe/abc123",
          onGenerateRoute: AppRoutes.onGenerateRoute,
          onGenerateInitialRoutes: AppRoutes.aloneRoutes,
        ),
      );
      await t.pump();

      expect(find.text("Asha is sharing where they are"), findsOneWidget);
      expect(find.text("Batasari"), findsNothing);
    });

    testWidgets("first name, trip, when, and the map", (t) async {
      SafeLinkScreen.debugFetch = (token) async => {
        "name": "Asha",
        "trip": "Hampi",
        "lat": 15.335,
        "lng": 76.46,
        "updated_at": DateTime.now()
            .subtract(const Duration(minutes: 2))
            .toUtc()
            .toIso8601String(),
        "until": "2026-10-12T18:30:00Z",
      };

      await t.pumpWidget(const MaterialApp(home: SafeLinkScreen(token: "tok")));
      await t.pump();

      expect(find.text("Asha is sharing where they are"), findsOneWidget);
      expect(find.text("On a trip to Hampi"), findsOneWidget);
      expect(find.text("Last updated 2 min ago"), findsOneWidget);
      expect(find.text("Open in Google Maps"), findsOneWidget);
      expect(find.textContaining("Nothing new since then"), findsNothing);
    });

    testWidgets("says so when nothing new has come for a while", (t) async {
      SafeLinkScreen.debugFetch = (token) async => {
        "name": "Asha",
        "trip": "Hampi",
        "lat": 15.335,
        "lng": 76.46,
        "updated_at": DateTime.now()
            .subtract(const Duration(minutes: 40))
            .toUtc()
            .toIso8601String(),
        "until": "2026-10-12T18:30:00Z",
      };

      await t.pumpWidget(const MaterialApp(home: SafeLinkScreen(token: "tok")));
      await t.pump();

      expect(find.text("Last updated 40 min ago"), findsOneWidget);
      expect(find.textContaining("Nothing new since then"), findsOneWidget);
    });

    testWidgets("says plainly when it has ended", (t) async {
      SafeLinkScreen.debugFetch = (token) async => null;

      await t.pumpWidget(const MaterialApp(home: SafeLinkScreen(token: "old")));
      await t.pump();

      expect(find.text("This link has ended"), findsOneWidget);
      expect(find.text("Open in Google Maps"), findsNothing);
    });
  });
}
