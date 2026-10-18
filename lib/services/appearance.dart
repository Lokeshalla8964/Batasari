import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light (the default), dark, or as the phone is set. Kept on the
/// device; Settings -> Appearance changes it.
///
/// Light until someone picks otherwise: following the phone by default
/// opened Batasari dark on every phone set to dark, which Lokesh didn't
/// want (19 Oct 2026). Dark and "as the phone" stay one tap away.
class Appearance {
  Appearance._();

  static const _key = "batasari.appearance";

  /// What the app shows now. MaterialApp listens to it.
  static final mode = ValueNotifier<ThemeMode>(ThemeMode.light);

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      mode.value = switch (prefs.getString(_key)) {
        "dark" => ThemeMode.dark,
        "system" => ThemeMode.system,
        _ => ThemeMode.light,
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
