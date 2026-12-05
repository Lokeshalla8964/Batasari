import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the buddy remembers on this phone: whether it shows on Home,
/// whether it has met this person, and how often it spoke up today.
///
/// It may speak up by itself (a greeting, "Plan a trip with me?") at
/// most [maxOwnWordsPerDay] times a day. What it says because someone
/// poked or picked it up doesn't count - that was asked for.
abstract final class BuddyPrefs {
  static const onHomeKey = "buddy_on_home";
  static const metKey = "buddy_met";
  static const greetedKey = "buddy_greeted_day";
  static const spokeDayKey = "buddy_spoke_day";
  static const spokeCountKey = "buddy_spoke_count";

  static const int maxOwnWordsPerDay = 3;

  /// Off when someone hid it from its menu or from Settings.
  static final ValueNotifier<bool> onHome = ValueNotifier<bool>(true);

  static bool _met = false;
  static String _greeted = "";
  static String _spokeDay = "";
  static int _spoke = 0;
  static Future<void>? _loading;

  /// "2026-12-05": one key per day, in the phone's own time.
  static String dayOf(DateTime t) =>
      "${t.year}-${t.month.toString().padLeft(2, "0")}-"
      "${t.day.toString().padLeft(2, "0")}";

  /// Reads what was saved - once; later calls wait for the same read.
  static Future<void> load() => _loading ??= _read();

  static Future<void> _read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      onHome.value = prefs.getBool(onHomeKey) ?? true;
      _met = prefs.getBool(metKey) ?? false;
      _greeted = prefs.getString(greetedKey) ?? "";
      _spokeDay = prefs.getString(spokeDayKey) ?? "";
      _spoke = prefs.getInt(spokeCountKey) ?? 0;
    } catch (_) {
      // No storage (a test, a locked-down browser): it behaves as on a
      // first day, and forgets again next time.
    }
  }

  static Future<void> setOnHome(bool on) async {
    onHome.value = on;
    await _save((p) => p.setBool(onHomeKey, on));
  }

  /// False until it has said hello the very first time.
  static bool get met => _met;

  static void markMet() {
    if (_met) return;
    _met = true;
    _save((p) => p.setBool(metKey, true));
  }

  static bool greetedOn(DateTime now) => _greeted == dayOf(now);

  static void markGreeted(DateTime now) {
    _greeted = dayOf(now);
    _save((p) => p.setString(greetedKey, _greeted));
  }

  /// Whether it may still speak up by itself today.
  static bool canSpeak(DateTime now) =>
      _spokeDay != dayOf(now) || _spoke < maxOwnWordsPerDay;

  /// Counts one time it spoke up by itself.
  static void spoke(DateTime now) {
    final day = dayOf(now);
    if (_spokeDay != day) {
      _spokeDay = day;
      _spoke = 0;
    }
    _spoke++;
    final count = _spoke;
    _save((p) async {
      await p.setString(spokeDayKey, day);
      await p.setInt(spokeCountKey, count);
    });
  }

  static Future<void> _save(
    Future<void> Function(SharedPreferences prefs) write,
  ) async {
    try {
      await write(await SharedPreferences.getInstance());
    } catch (_) {}
  }

  @visibleForTesting
  static void debugReset() {
    onHome.value = true;
    _met = false;
    _greeted = "";
    _spokeDay = "";
    _spoke = 0;
    _loading = null;
  }
}
