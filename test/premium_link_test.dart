import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:batasari/screens/premium/premium_checkout_screen.dart';
import 'package:batasari/screens/premium/premium_upsell_dialog.dart';
import 'package:batasari/services/premium_link.dart';

/// A screen with one button that runs [action] with a real context.
Widget harness(Future<void> Function(BuildContext) action) {
  return MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: ElevatedButton(
            onPressed: () => action(context),
            child: const Text("Act"),
          ),
        ),
      ),
    ),
  );
}

void main() {
  test("the app doesn't sell Premium - only the website does", () {
    // Tests run as the app, not the website.
    expect(PremiumLink.canBuyHere, isFalse);
    expect(PremiumLink.isPending, isFalse);
  });

  testWidgets("a Premium button in the app opens nothing to pay", (t) async {
    await t.pumpWidget(harness(PremiumLink.open));
    await t.tap(find.text("Act"));
    await t.pumpAndSettle();

    expect(find.byType(PremiumCheckoutScreen), findsNothing);
    expect(find.text("Act"), findsOneWidget);
  });

  testWidgets("Premium's benefits, with OK instead of a pay button", (t) async {
    await t.pumpWidget(harness(PremiumUpsellDialog.show));
    await t.tap(find.text("Act"));
    await t.pumpAndSettle();

    expect(find.text("Batasari Premium"), findsOneWidget);
    expect(find.text("Unlimited join requests (free: 5 at a time)"), findsOneWidget);
    // Private messages are free for everyone now, between connections.
    expect(find.text("Message any traveller one to one"), findsNothing);
    expect(find.text("See Premium"), findsNothing);
    expect(find.text("Maybe later"), findsNothing);

    await t.tap(find.text("OK"));
    await t.pumpAndSettle();
    expect(find.text("Batasari Premium"), findsNothing);
  });
}
