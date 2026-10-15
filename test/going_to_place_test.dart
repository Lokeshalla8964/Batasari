import 'package:batasari/screens/explore/going_to_place_screen.dart';
import 'package:batasari/services/connect_service.dart';
import 'package:batasari/services/verified_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "Find people going" on Charminar (Lokesh's list, item 17): trips
/// there, travellers heading there or to Hyderabad, and locals.
void main() {
  final asked = <String>[];

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    VerifiedGate.debugUserId = () => "me";
    VerifiedGate.debugSet(
      const VerifiedStatus(VerifiedStep.verified, gender: "woman"),
    );
    asked.clear();
    ConnectService.debugRpc = (fn, params) async {
      asked.add("$fn ${params["p_place"] ?? params["p_city"]}");
      switch (fn) {
        case "connect_people":
          return params["p_place"] == "Hyderabad"
              ? [
                  {
                    "id": "p1",
                    "full_name": "Keerthana",
                    "age": 27,
                    "verified_gender": "woman",
                    "home_city": "Warangal",
                    "heading_to": "Hyderabad",
                    "connection": "none",
                  },
                ]
              : [];
        case "connect_locals":
          return [
            {
              "id": "p2",
              "full_name": "Ravi",
              "age": 29,
              "verified_gender": "man",
              "home_city": "Hyderabad",
              "connection": "none",
            },
          ];
        default:
          return null;
      }
    };
  });

  tearDown(() => ConnectService.debugRpc = null);

  testWidgets("a sight counts its city; locals; never live location", (
    t,
  ) async {
    // A tall phone, so every card in the list is built.
    t.view.physicalSize = const Size(1080, 4800);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);

    await t.pumpWidget(
      const MaterialApp(
        home: GoingToPlaceScreen(
          place: "Charminar",
          lat: 17.3616,
          lng: 78.4747,
        ),
      ),
    );
    await t.pumpAndSettle();

    expect(find.text("Going to Charminar"), findsOneWidget);
    expect(
      find.text("Trips and travellers heading to Charminar or Hyderabad."),
      findsOneWidget,
    );
    expect(asked, contains("connect_people Charminar"));
    expect(asked, contains("connect_people Hyderabad"));
    expect(asked, contains("connect_locals Hyderabad"));

    expect(find.text("Keerthana, 27"), findsOneWidget);
    expect(find.text("Locals in Hyderabad"), findsOneWidget);
    expect(find.text("Ravi, 29"), findsOneWidget);
    expect(find.textContaining("Male"), findsOneWidget);

    await t.scrollUntilVisible(find.textContaining("Never anyone's live"), 200);
    expect(find.textContaining("Never anyone's live location"), findsOneWidget);
  });
}
