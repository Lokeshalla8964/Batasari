import 'package:batasari/screens/create/create_hub_screen.dart';
import 'package:batasari/screens/planner/trip_compare_screen.dart';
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
    await _pumpOnPhone(
      tester,
      const TripCompareScreen(initialDestination: "Tirupati"),
    );

    expect(tester.takeException(), isNull);

    await tester.tap(find.text("Work out the cost"));
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 3)));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text("Getting there"), findsOneWidget);

    // The four-across stay and food choices, the tick rows, the
    // receipt and the total bar are the tight spots at 125% text.
    expect(find.text("No stay"), findsOneWidget);
    expect(find.text("Local travel"), findsWidgets);
    expect(find.text("Your trip budget"), findsOneWidget);
    expect(find.text("TOTAL COST"), findsOneWidget);

    // Leaving food out takes it off the receipt.
    await tester.tap(find.text("Skip"));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.textContaining("Food ·"), findsNothing);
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
