// flutter test test/post_trip_costs_test.dart
//
// Posting a plan as a trip: its costs arrive as what each person pays
// for themselves and what's shared, with what that comes to for the
// number going - not a train ticket times the group (3 Dec 2026).

import 'dart:convert';

import 'package:batasari/screens/explore/create_companion_trip_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A session that is never sent anywhere: enough for the form to open
/// signed in.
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

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: "https://test.invalid",
      publishableKey: "test-publishable-key",
    );
    await Supabase.instance.client.auth.setInitialSession(_session());
  });

  testWidgets("a plan's costs: each person's own, and the room shared", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400 * 3);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(
        home: CreateCompanionTripScreen(
          category: "Weekend Trips",
          initialDestination: "Goa",
          initialFromCity: "Hyderabad",
          initialCostEach: 3000,
          initialRoomCost: 6000,
          initialCarCost: 0,
          initialSpots: 2,
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text("Each person's own cost (₹)"), findsOneWidget);
    expect(find.text("Stay, per room (₹)"), findsOneWidget);
    // No car in the plan: no box for one, and not the two totals.
    expect(find.text("Car, fuel and tolls (₹)"), findsNothing);
    expect(find.text("Transport cost (₹)"), findsNothing);
    expect(find.text("Hotel cost (₹)"), findsNothing);

    // Two going share a room; three need two rooms between them.
    expect(
      find.textContaining(
        "about ₹6,000 each if 2 go, ₹7,000 each if all 3 go.",
      ),
      findsOneWidget,
    );

    // A dearer room moves the figure as it's typed.
    await tester.enterText(
      find.widgetWithText(TextFormField, "Stay, per room (₹)"),
      "8000",
    );
    await tester.pump();
    expect(
      find.textContaining(
        "about ₹7,000 each if 2 go, ₹8,333 each if all 3 go.",
      ),
      findsOneWidget,
    );
  });

  testWidgets("a plan's car shows its own box", (tester) async {
    tester.view.physicalSize = const Size(1080, 2400 * 3);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(
        home: CreateCompanionTripScreen(
          category: "Weekend Trips",
          initialDestination: "Tirupati",
          initialFromCity: "Hyderabad",
          initialCostEach: 100,
          initialRoomCost: 0,
          initialCarCost: 8960,
          initialSpots: 3,
        ),
      ),
    );
    await tester.pump();

    expect(find.text("Car, fuel and tolls (₹)"), findsOneWidget);
    // No stay in the plan: the note names only the car.
    expect(find.textContaining("The car four to a car"), findsOneWidget);
    expect(find.textContaining("stay"), findsNothing);
    // One car for up to four: 8,960 split two ways, then four.
    expect(
      find.textContaining(
        "about ₹4,580 each if 2 go, ₹2,340 each if all 4 go.",
      ),
      findsOneWidget,
    );
  });

  testWidgets("a trip posted without a plan keeps the two totals", (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: CreateCompanionTripScreen(category: "Weekend Trips"),
      ),
    );
    await tester.pump();

    expect(find.text("Transport cost (₹)"), findsOneWidget);
    expect(find.text("Hotel cost (₹)"), findsOneWidget);
    expect(find.text("Each person's own cost (₹)"), findsNothing);
  });
}
