import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light or dark: as the phone is set (the default), or always one.
/// Kept on the device; Settings -> Appearance changes it.
class Appearance {
  Appearance._();

  static const _key = "batasari.appearance";

  /// What the app shows now. MaterialApp listens to it.
  static final mode = ValueNotifier<ThemeMode>(ThemeMode.system);

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      mode.value = switch (prefs.getString(_key)) {
        "light" => ThemeMode.light,
        "dark" => ThemeMode.dark,
        _ => ThemeMode.system,
      };
    } catch (e) {
      debugPrint("Appearance.load: $e");
    }
  }

  static Future<void> set(ThemeMode value) async {
    mode.value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, switch (value) {
        ThemeMode.light => "light",
        ThemeMode.dark => "dark",
        ThemeMode.system => "system",
      });
    } catch (e) {
      debugPrint("Appearance.set: $e");
    }
  }
}
