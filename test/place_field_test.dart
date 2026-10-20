import 'package:batasari/widgets/place_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets("suggests places as you type, and a tap fills the box", (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: PlaceField(controller: controller, label: "Destination"),
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextFormField), "gokar");
    await tester.pumpAndSettle();

    expect(find.text("Gokarna"), findsOneWidget);

    await tester.tap(find.text("Gokarna"));
    await tester.pumpAndSettle();

    expect(controller.text, "Gokarna");
    // Picked: no more suggestions.
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets("one letter suggests nothing; own words still work", (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlaceField(controller: controller, label: "Destination"),
        ),
      ),
    );

    await tester.enterText(find.byType(TextFormField), "d");
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNothing);

    await tester.enterText(find.byType(TextFormField), "Our farmhouse");
    await tester.pumpAndSettle();
    expect(controller.text, "Our farmhouse");
  });
}
