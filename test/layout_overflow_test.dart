import 'package:batasari/screens/create/create_hub_screen.dart';
import 'package:batasari/screens/planner/plan_trip_screen.dart';
import 'package:batasari/screens/planner/plan_widgets.dart';
import 'package:batasari/services/auth_service.dart';
import 'package:batasari/widgets/scam_alert.dart';
import 'package:batasari/widgets/upi_pay_warning.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A 393-wide phone, drawn tall so every list item builds, with text at
/// 125% - a common Android setting, and
/// the one that pushed text out of the Create tiles.
Future<void> _pumpOnPhone(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(1080, 2400 * 4);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(
        size: Size(1080 / 2.75, 2400 * 4 / 2.75),
        textScaler: TextScaler.linear(1.25),
      ),
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets("Create tiles fit at large text", (tester) async {
    AuthService.profileName.value = "Lokesh Kumar";

    await _pumpOnPhone(tester, const CreateHubScreen());

    expect(tester.takeException(), isNull);
    expect(find.text("Share a moment"), findsOneWidget);
  });

  testWidgets("Plan a trip fits at large text", (tester) async {
    SharedPreferences.setMockInitialValues({});

    // Opened from a destination, it works the cost out by itself.
    await _pumpOnPhone(
      tester,
      const PlanTripScreen(initialDestination: "Tirupati"),
    );

    expect(tester.takeException(), isNull);
    expect(find.text("Tirupati"), findsWidgets);

    await tester.runAsync(() => Future.delayed(const Duration(seconds: 3)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(tester.takeException(), isNull);
    expect(find.text("YOUR TRIP BUDGET"), findsOneWidget);
    expect(find.text("Trip style"), findsOneWidget);
    expect(find.text("Getting there"), findsOneWidget);
    expect(find.text("Things to do in Tirupati"), findsOneWidget);
    expect(find.text("TOTAL COST"), findsOneWidget);

    // The tight spots at 125% text: three style tiles, four stay and
    // food tiles, tick rows with prices, the stepper, the total bar.
    expect(find.text("No stay"), findsOneWidget);
    expect(find.text("Skip"), findsOneWidget);
    expect(find.text("Tirumala Temple"), findsOneWidget);
    expect(find.text("Extra spending"), findsOneWidget);

    // Leaving food out takes it out of the money bar.
    expect(find.textContaining("Food ₹"), findsOneWidget);
    await tester.tap(find.text("Skip"));
    await tester.pump(const Duration(milliseconds: 600));

    expect(tester.takeException(), isNull);
    expect(find.textContaining("Food ₹"), findsNothing);

    // Premium sets the best stay; the style tile shows it picked.
    await tester.tap(
      find.descendant(
        of: find.byType(StyleSelector),
        matching: find.text("Premium"),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    expect(find.textContaining("Stay ₹"), findsOneWidget);
  });

  testWidgets("Plan a trip opens on popular places and weekends", (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});

    await _pumpOnPhone(tester, const PlanTripScreen());

    expect(tester.takeException(), isNull);
    expect(find.text("Where to next?"), findsOneWidget);
    expect(find.text("This weekend"), findsOneWidget);
    expect(find.text("Couple"), findsOneWidget);
    expect(find.text("Dates"), findsOneWidget);
    expect(find.textContaining("Tirupati ·"), findsOneWidget);
    expect(find.text("See my trip cost"), findsOneWidget);

    await tester.tap(find.text("Group of 8"));
    await tester.pump();
    expect(find.text("8"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("Scam warning fits at large text, and shows once", (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});

    await _pumpOnPhone(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => ScamAlert.forConnect(context),
            child: const Text("open"),
          ),
        ),
      ),
    );

    await tester.tap(find.text("open"));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text("I understand"), findsOneWidget);

    await tester.tap(find.text("I understand"));
    await tester.pumpAndSettle();

    await tester.tap(find.text("open"));
    await tester.pumpAndSettle();

    expect(find.text("I understand"), findsNothing);
  });

  testWidgets("UPI warning fits at large text, and Cancel means no", (
    tester,
  ) async {
    bool? answer;

    await _pumpOnPhone(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              answer = await confirmUpiPayment(
                context,
                payeeName: "Teja",
                amount: 1750,
              );
            },
            child: const Text("pay"),
          ),
        ),
      ),
    );

    await tester.tap(find.text("pay"));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text("Before you pay"), findsOneWidget);
    expect(find.textContaining("Batasari can't get it back"), findsOneWidget);
    expect(find.text("I trust them, pay ₹1750"), findsOneWidget);

    await tester.tap(find.text("Cancel"));
    await tester.pumpAndSettle();
    expect(answer, isFalse);

    await tester.tap(find.text("pay"));
    await tester.pumpAndSettle();
    await tester.tap(find.text("I trust them, pay ₹1750"));
    await tester.pumpAndSettle();
    expect(answer, isTrue);
  });
}
