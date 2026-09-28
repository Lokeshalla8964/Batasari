import 'package:batasari/widgets/count_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets("Count picker steps and takes any typed number", (tester) async {
    var value = 5;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => CountPicker(
              label: "How many can join?",
              value: value,
              min: 1,
              max: 99,
              onChanged: (n) => setState(() => value = n),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    expect(value, 6);

    await tester.tap(find.byIcon(Icons.remove));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.remove));
    await tester.pump();
    expect(value, 4);

    await tester.enterText(find.byType(TextField), "2");
    await tester.pump();
    expect(value, 2);

    await tester.enterText(find.byType(TextField), "37");
    await tester.pump();
    expect(value, 37);

    // Out of range is held to the limit.
    await tester.enterText(find.byType(TextField), "500");
    await tester.pump();
    expect(value, 99);
  });
}
