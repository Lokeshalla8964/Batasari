import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:batasari/theme/glass_theme.dart';
import 'package:batasari/theme/theme_choice.dart';
import 'package:batasari/widgets/appearance_choice.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ThemeChoice.mode.value = ThemeMode.system;
  });

  test("follows the phone until something is picked", () async {
    await ThemeChoice.load();
    expect(ThemeChoice.mode.value, ThemeMode.system);
  });

  test("a pick is kept and read back next time", () async {
    await ThemeChoice.set(ThemeMode.dark);
    expect(ThemeChoice.mode.value, ThemeMode.dark);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString("theme_mode"), "dark");

    ThemeChoice.mode.value = ThemeMode.system;
    await ThemeChoice.load();
    expect(ThemeChoice.mode.value, ThemeMode.dark);
  });

  testWidgets("Settings' Appearance switches light, dark and back", (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: GlassTheme.light,
        home: const Scaffold(
          body: Padding(padding: EdgeInsets.all(16), child: AppearanceChoice()),
        ),
      ),
    );

    expect(find.text("Same as phone"), findsOneWidget);
    expect(find.text("Light"), findsOneWidget);
    expect(find.text("Dark"), findsOneWidget);

    await tester.tap(find.text("Dark"));
    await tester.pump(const Duration(milliseconds: 400));
    expect(ThemeChoice.mode.value, ThemeMode.dark);

    await tester.tap(find.text("Light"));
    await tester.pump(const Duration(milliseconds: 400));
    expect(ThemeChoice.mode.value, ThemeMode.light);

    await tester.tap(find.text("Same as phone"));
    await tester.pump(const Duration(milliseconds: 400));
    expect(ThemeChoice.mode.value, ThemeMode.system);
  });
}
