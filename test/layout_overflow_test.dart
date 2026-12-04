import 'package:batasari/models/trip_estimate.dart';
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

    // Opened from a destination: From starts empty (his notes, 3 Dec
    // 2026: "keep nothing on it"), so nothing is worked out until it's
    // filled in.
    await _pumpOnPhone(
      tester,
      const PlanTripScreen(initialDestination: "Tirupati"),
    );

    expect(tester.takeException(), isNull);
    expect(find.text("Tirupati"), findsWidgets);
    expect(find.text("YOUR TRIP BUDGET"), findsNothing);

    await tester.enterText(find.byType(TextFormField).first, "Hyderabad");
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.ensureVisible(find.text("See my trip cost"));
    await tester.tap(find.text("See my trip cost"));
    await tester.pump();

    await tester.runAsync(() => Future.delayed(const Duration(seconds: 3)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(tester.takeException(), isNull);
    expect(find.text("YOUR TRIP BUDGET"), findsOneWidget);
    expect(find.text("Trip style"), findsOneWidget);
    expect(find.text("Getting there"), findsOneWidget);
    expect(find.text("Things to do in Tirupati"), findsOneWidget);
    expect(find.text("TOTAL COST"), findsOneWidget);

    // The tight spots at 125% text: three style tiles, the stay and food
    // choices, tick rows with prices, the total bar.
    expect(find.text("No stay"), findsOneWidget);
    expect(find.text("Skip food"), findsOneWidget);
    expect(find.text("Enter your budget"), findsNWidgets(2));
    expect(find.text("Tirumala Temple"), findsOneWidget);
    expect(find.text("Extra spending"), findsNothing);

    // The money bar on the summary card, scrolled back into view.
    Future<void> summary() async {
      await tester.scrollUntilVisible(
        find.text("YOUR TRIP BUDGET"),
        -400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump(const Duration(milliseconds: 600));
    }

    // Stay and food count only once the traveller sets a budget.
    expect(find.textContaining("Stay ₹"), findsNothing);
    expect(find.textContaining("Food ₹"), findsNothing);

    final foodBudget = find.descendant(
      of: find.byType(BudgetChoice).last,
      matching: find.text("Enter your budget"),
    );
    await tester.ensureVisible(foodBudget);
    await tester.tap(foodBudget);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key("budget-amount")), "600");
    await tester.tap(find.text("Save"));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text("₹600 a day, per person"), findsOneWidget);
    // Two days at Rs 600.
    await summary();
    expect(find.textContaining("Food ₹1,200"), findsOneWidget);

    // Skip food takes it out of the money bar again.
    await tester.ensureVisible(find.text("Skip food"));
    await tester.tap(find.text("Skip food"));
    await summary();
    expect(find.textContaining("Food ₹"), findsNothing);

    // No fares here, so Premium picks the car - and leaves stay alone.
    final premium = find.descendant(
      of: find.byType(StyleSelector),
      matching: find.text("Premium"),
    );
    await tester.ensureVisible(premium);
    await tester.tap(premium);
    await summary();
    expect(tester.takeException(), isNull);
    expect(find.textContaining("Travel ₹4,480"), findsOneWidget);
    expect(find.textContaining("Stay ₹"), findsNothing);

    // Then the bus: it stays the bus, with nobody touching anything.
    final bus = find.descendant(
      of: find.byType(WayOptionCard),
      matching: find.text("Bus"),
    );
    await tester.ensureVisible(bus);
    await tester.tap(bus);
    await summary();
    expect(find.textContaining("Travel ₹1,736"), findsOneWidget);

    await tester.runAsync(() => Future.delayed(const Duration(seconds: 2)));
    await summary();
    expect(find.textContaining("Travel ₹1,736"), findsOneWidget);
    expect(find.textContaining("Travel ₹4,480"), findsNothing);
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
    expect(find.text("See my trip cost"), findsOneWidget);

    // From starts empty, and nobody's location is known here: the guide
    // places, without a "nearest first" there's nothing to measure from.
    final from = tester.widget<TextFormField>(
      find.byType(TextFormField).first,
    );
    expect(from.controller?.text, isEmpty);
    expect(find.text("POPULAR TRIPS"), findsOneWidget);
    expect(find.text("Tirupati"), findsOneWidget);

    // Who's going: Solo, Couple, Friends - or Anyone, open to all.
    await tester.tap(find.text("Friends"));
    await tester.pump();
    expect(find.text("4"), findsOneWidget);
    expect(find.text("4 of you - shared costs split equally."), findsOneWidget);

    await tester.tap(find.text("Anyone"));
    await tester.pump();
    expect(find.textContaining("Open to all: up to 4 people"), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    expect(find.text("5"), findsOneWidget);
    expect(find.textContaining("Open to all: up to 5 people"), findsOneWidget);

    // Open to all goes down to two at most - you and one more.
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.byIcon(Icons.remove));
      await tester.pump();
    }
    expect(find.text("2"), findsOneWidget);
    expect(find.textContaining("Open to all"), findsOneWidget);

    await tester.tap(find.text("Solo"));
    await tester.pump();
    expect(find.text("1"), findsOneWidget);
    expect(find.text("Just you."), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("Plan a trip shows how the cost splits", (tester) async {
    SharedPreferences.setMockInitialValues({});

    await _pumpOnPhone(
      tester,
      const PlanTripScreen(initialDestination: "Tirupati"),
    );

    await tester.enterText(find.byType(TextFormField).first, "Hyderabad");
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();

    // Open to all, up to four going.
    await tester.tap(find.text("Anyone"));
    await tester.pump();
    await tester.ensureVisible(find.text("See my trip cost"));
    await tester.tap(find.text("See my trip cost"));
    await tester.pump();
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 3)));
    await tester.pump(const Duration(milliseconds: 600));

    // No live fares here: the car, four to a car - each pays less as
    // people join. 560 km there and back at Rs 8 a km is Rs 8,960 a car.
    final premium = find.descendant(
      of: find.byType(StyleSelector),
      matching: find.text("Premium"),
    );
    await tester.ensureVisible(premium);
    await tester.tap(premium);
    // The totals count to their new value over about half a second.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(tester.takeException(), isNull);
    expect(find.text("How it splits"), findsOneWidget);
    expect(find.text("Open to all · for 4 people"), findsOneWidget);
    expect(find.text("Local travel"), findsNothing);

    // Each pays their own entry tickets - every guide place starts ticked.
    final tickets = guideFor("Tirupati")!.nearbyPlaces.fold<int>(
      0,
      (sum, p) => sum + p.costFor(1),
    );

    // For the 4 in Who's going - not a list of every number that might
    // go, which read as made-up figures (his message, 4 Dec 2026).
    await tester.ensureVisible(find.text("Each person"));
    expect(find.text("1 car, fuel and tolls · split 4 ways"), findsOneWidget);
    expect(find.text("₹8,960"), findsOneWidget);
    expect(find.text(formatRupees(tickets + 2240)), findsWidgets);
    expect(find.text("All 4 together"), findsOneWidget);
    // The same total as the bar at the bottom.
    expect(find.text(formatRupees((tickets + 2240) * 4)), findsNWidgets(2));
    expect(find.textContaining("Once it's posted"), findsOneWidget);
    expect(find.text("Just you"), findsNothing);
    expect(find.text("2 going"), findsNothing);
    expect(tester.takeException(), isNull);

    // A fixed group of four: each of you, and all of you together.
    await tester.scrollUntilVisible(
      find.text("Friends"),
      -400,
      scrollable: find.byType(Scrollable).first,
    );
    // Clear of the see-through bar at the top, which would take the tap.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 300));
    await tester.pump();
    await tester.tap(find.text("Friends"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.scrollUntilVisible(
      find.text("Between the 4 of you"),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text("Each of you"), findsOneWidget);
    expect(find.text("All 4 together"), findsOneWidget);
    // The same group total as the bar at the bottom.
    expect(find.text(formatRupees((tickets + 2240) * 4)), findsNWidgets(2));
    // One car for four: its fuel and tolls, split four ways.
    expect(find.text("₹8,960"), findsOneWidget);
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
