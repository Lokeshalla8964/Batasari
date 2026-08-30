import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/trip_plan_model.dart';

/// Where created trips actually live.
///
/// Before this existed, `createTrip()` built a TripPlan as a local
/// variable, pushed it to the results screen and dropped it - which is
/// why Home could only ever say "No trips planned yet", even right
/// after you made one.
///
/// Static, because the app uses no state management anywhere else and
/// a provider here would be the only one in the codebase.
///
/// This is device-local. Trips do not survive a reinstall and do not
/// follow the user to another phone. That needs Supabase, and the UI
/// should not imply sync until it lands.
class TripStore {
  TripStore._();

  static const String _key = "batasari.trips.v1";

  static final List<TripPlan> _trips = <TripPlan>[];

  static bool _loaded = false;

  // ============================================================
  // LOAD
  // ============================================================

  /// Safe to call on every screen build - it only touches disk once.
  static Future<void> load() async {
    if (_loaded) {
      return;
    }

    _loaded = true;

    try {
      final prefs = await SharedPreferences.getInstance();

      final raw = prefs.getString(_key);

      if (raw == null || raw.isEmpty) {
        return;
      }

      final decoded = jsonDecode(raw);

      if (decoded is! List) {
        return;
      }

      _trips
        ..clear()
        ..addAll(
          decoded
              .whereType<Map<String, dynamic>>()
              .map(TripPlan.fromJson),
        );
    } catch (_) {
      // A corrupt or half-written entry must not take the app down on
      // launch. An empty trip list is a recoverable state; a crash on
      // the Home screen is not.
      _trips.clear();
    }
  }

  // ============================================================
  // SAVE
  // ============================================================

  static Future<void> save(TripPlan trip) async {
    await load();

    _trips.add(trip);

    await _flush();
  }

  static Future<void> remove(TripPlan trip) async {
    await load();

    _trips.remove(trip);

    await _flush();
  }

  static Future<void> clear() async {
    _trips.clear();

    await _flush();
  }

  static Future<void> _flush() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      await prefs.setString(
        _key,
        jsonEncode(_trips.map((t) => t.toJson()).toList()),
      );
    } catch (_) {
      // Keep the in-memory list; it is still correct for this session.
    }
  }

  // ============================================================
  // READING
  // ============================================================

  static List<TripPlan> get all => List.unmodifiable(_trips);

  static bool get isEmpty => _trips.isEmpty;

  /// Trips that have not finished yet, soonest first.
  ///
  /// Compared against the start of today rather than `now`, so a trip
  /// that ends this afternoon still counts as current all day.
  static List<TripPlan> get upcoming {
    final now = DateTime.now();

    final today = DateTime(now.year, now.month, now.day);

    final list = _trips
        .where((t) => !t.returnDate.isBefore(today))
        .toList()
      ..sort((a, b) => a.departureDate.compareTo(b.departureDate));

    return list;
  }

  /// Finished trips, most recent first.
  static List<TripPlan> get past {
    final now = DateTime.now();

    final today = DateTime(now.year, now.month, now.day);

    final list = _trips
        .where((t) => t.returnDate.isBefore(today))
        .toList()
      ..sort((a, b) => b.returnDate.compareTo(a.returnDate));

    return list;
  }
}
