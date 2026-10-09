import 'package:batasari/screens/profile/community_guidelines_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets("the Community Guidelines are there to read", (t) async {
    await t.pumpWidget(const MaterialApp(home: CommunityGuidelinesScreen()));

    expect(find.text("Community Guidelines"), findsOneWidget);

    for (final section in [
      "Respect every traveller, and women most of all",
      "Be real",
      "No scams",
      "Stay safe",
      "Post what's yours, and what's okay",
      "Report and block",
    ]) {
      await t.scrollUntilVisible(find.text(section), 200);
      expect(find.text(section), findsOneWidget);
    }
  });
}
