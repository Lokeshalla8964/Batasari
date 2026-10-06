import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light, dark, or the same as the phone - picked in Settings and kept on
/// this device. The app follows the phone until someone picks otherwise.
abstract final class ThemeChoice {
  static const String _key = "theme_mode";

  /// What the app shows now. MaterialApp listens to this.
  static final ValueNotifier<ThemeMode> mode = ValueNotifier(ThemeMode.system);

  /// Reads the saved choice. Called once before the first frame, so the
  /// app opens in the right colours.
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      mode.value = _parse(prefs.getString(_key));
    } catch (_) {
      // Storage unavailable (a private browser window): follow the phone.
    }
  }

  static Future<void> set(ThemeMode value) async {
    mode.value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, value.name);
    } catch (_) {
      // Kept for this session only.
    }
  }

  static ThemeMode _parse(String? saved) => switch (saved) {
    "light" => ThemeMode.light,
    "dark" => ThemeMode.dark,
    _ => ThemeMode.system,
  };
}
