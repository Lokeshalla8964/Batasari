import 'package:batasari/services/appearance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ThemeMode> loadWith(Map<String, Object> saved) async {
    SharedPreferences.setMockInitialValues(saved);
    await Appearance.load();
    return Appearance.mode.value;
  }

  test("light until someone picks otherwise, even on a dark phone", () async {
    expect(await loadWith({}), ThemeMode.light);
  });

  test("a saved choice comes back on the next visit", () async {
    expect(await loadWith({"batasari.appearance": "dark"}), ThemeMode.dark);
    expect(await loadWith({"batasari.appearance": "system"}), ThemeMode.system);
    expect(await loadWith({"batasari.appearance": "light"}), ThemeMode.light);
  });

  test("choosing in Settings is remembered", () async {
    SharedPreferences.setMockInitialValues({});
    await Appearance.set(ThemeMode.dark);
    Appearance.mode.value = ThemeMode.light;
    await Appearance.load();
    expect(Appearance.mode.value, ThemeMode.dark);
  });
}
