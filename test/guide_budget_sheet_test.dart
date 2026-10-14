import 'package:batasari/data/destination_data.dart';
import 'package:batasari/widgets/guide_budget_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets("the breakdown: lines, total and extras not added", (t) async {
    final bhongir = destinations.firstWhere((d) => d.name == "Bhongir");

    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showGuideBudget(context, bhongir),
            child: const Text("open"),
          ),
        ),
      ),
    );
    await t.tap(find.text("open"));
    await t.pumpAndSettle();

    // Tests have no location: the costs there, and how to add travel.
    expect(find.text("Budget for Bhongir"), findsOneWidget);
    expect(find.textContaining("Turn on your location"), findsOneWidget);
    expect(find.text("Food for the day"), findsOneWidget);
    expect(find.text("Bhongir Fort ticket"), findsOneWidget);
    expect(find.text("₹600 – 800 + travel"), findsOneWidget);
    expect(find.text("OPTIONAL - NOT ADDED"), findsOneWidget);
    expect(find.text("Rock Climbing Site ₹800"), findsOneWidget);
    expect(
      find.text("Plan a trip - live train and flight fares"),
      findsOneWidget,
    );
  });
}
