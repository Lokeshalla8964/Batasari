import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/india_places.dart' show IndiaPlaceIndex;
import '../data/place_coordinates.dart' show placeKey, positionOf;
import '../models/companion_trip_model.dart';
import 'auth_service.dart';
import 'companion_trip_service.dart';
import 'nearby_service.dart' show metresBetween;
import 'user_location.dart';

/// "Trips completed" counts a trip only when the traveller was really
/// there (Lokesh, 27 Oct 2026: "whenever someone travels to the place,
/// while checking their location we should count the trips complete
/// only"). It used to count every trip posted or asked to join once its
/// date had passed, so posting a trip every day raised it.
///
/// On a trip's days, whenever Batasari is open, the phone looks whether
/// it is at the destination and, if it is, tells the server "reached" -
/// never where it is (supabase/v15_trips_completed.sql). Location is read
/// only when it's already allowed: opening the app never asks.
///
/// Trips with or without companions count. Day outs and hangouts in the
/// city don't (Lokesh: "they are just hangouts in cities"): the
/// destination must be at least [awayKm] from where the trip starts.
class TripArrivals with WidgetsBindingObserver {
  TripArrivals._();

  static final TripArrivals _instance = TripArrivals._();

  /// Within this of the destination counts as there: the town and its
  /// sights around it.
  static const double reachKm = 25;

  /// At least this far from where it starts is a trip somewhere, not a
  /// day out at home.
  static const double awayKm = 40;

  static bool _started = false;
  static DateTime? _lastLook;

  /// The traveller's trips, looked up at most every half hour.
  static List<CompanionTrip>? _trips;
  static DateTime? _tripsAt;

  /// Trips the server said can't count (still waiting to be accepted,
  /// say): not asked again until the app is opened afresh.
  static final Set<String> _refused = {};

  static void start() {
    if (_started) return;
    _started = true;

    WidgetsBinding.instance.addObserver(_instance);
    unawaited(_look());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_look());
  }

  /// On opening, and on coming back to Batasari - at most every ten
  /// minutes.
  static Future<void> _look() async {
    if (!AuthService.isSignedIn) return;

    final now = DateTime.now();
    final last = _lastLook;
    if (last != null && now.difference(last) < const Duration(minutes: 10)) {
      return;
    }
    _lastLook = now;

    try {
      final today = CompanionTripService.todayInIndia;
      final reached = await _reachedHere();
      final trips = await _myTrips();
      await IndiaPlaceIndex.load();

      final due = [
        for (final t in trips)
          if (!reached.contains(t.id) &&
              !_refused.contains(t.id) &&
              countsAsTrip(t) &&
              onTripDay(t, today) &&
              isAway(t))
            t,
      ];
      if (due.isEmpty) return;

      final here = await UserLocation.locate();
      if (here == null) return;

      for (final t in due) {
        if (!isThere(t, here.lat, here.lng)) continue;

        switch (await _markReached(t.id)) {
          case true:
            reached.add(t.id);
            await _saveReached(reached);
          case false:
            _refused.add(t.id);
          case null:
            // Not answered: looked at again next time.
            _lastLook = null;
        }
      }
    } catch (e) {
      debugPrint("TripArrivals: $e");
    }
  }

  /// A trip somewhere: not a day out in the city, and with a destination.
  static bool countsAsTrip(CompanionTrip t) =>
      !t.isCityPlan &&
      !t.isHiddenGems &&
      (t.destination?.trim().isNotEmpty ?? false);

  /// [today] (in India) is one of the trip's days.
  static bool onTripDay(CompanionTrip t, DateTime today) {
    DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);

    final now = day(today);
    return !now.isBefore(day(t.tripDate)) &&
        !now.isAfter(day(t.returnDate ?? t.tripDate));
  }

  /// The destination is far enough from the start to be a trip. A start
  /// the map doesn't know: a different place's name will do.
  static bool isAway(CompanionTrip t) {
    final to = positionOf(t.destination!);
    if (to == null) return false;

    final from = positionOf(t.city);
    if (from == null) return placeKey(t.city) != placeKey(t.destination!);

    return metresBetween(from.$1, from.$2, to.$1, to.$2) / 1000 >= awayKm;
  }

  /// The phone at [lat], [lng] is at the trip's destination.
  static bool isThere(CompanionTrip t, double lat, double lng) {
    final to = positionOf(t.destination!);

    return to != null &&
        metresBetween(lat, lng, to.$1, to.$2) / 1000 <= reachKm;
  }

  /// The profile's "Trips completed": trips reached whose last day is
  /// over. 0 before v15_trips_completed.sql has run, or offline.
  static Future<int> completedCount() async {
    try {
      final n = await Supabase.instance.client.rpc("my_trips_completed");

      return n is num ? n.toInt() : int.tryParse("$n") ?? 0;
    } catch (e) {
      debugPrint("TripArrivals.completedCount: $e");
      return 0;
    }
  }

  /// True when it counts, false when the server says it can't, null when
  /// there was no answer (offline, or before the SQL has run).
  static Future<bool?> _markReached(String tripId) async {
    try {
      final ok = await Supabase.instance.client.rpc(
        "mark_trip_reached",
        params: {"p_trip": tripId},
      );

      return ok == true;
    } catch (e) {
      debugPrint("TripArrivals.markReached: $e");
      return null;
    }
  }

  static Future<List<CompanionTrip>> _myTrips() async {
    final at = _tripsAt;
    final kept = _trips;
    if (kept != null &&
        at != null &&
        DateTime.now().difference(at) < const Duration(minutes: 30)) {
      return kept;
    }

    final (mine, joined) = await (
      CompanionTripService.mine(),
      CompanionTripService.joined(),
    ).wait;

    _tripsAt = DateTime.now();
    return _trips = [...mine, ...joined];
  }

  /// Trips this phone has already told the server about, per account.
  static String get _reachedKey =>
      "trips_reached_${AuthService.user?.id ?? ""}";

  static Future<Set<String>> _reachedHere() async {
    final prefs = await SharedPreferences.getInstance();

    return {...?prefs.getStringList(_reachedKey)};
  }

  static Future<void> _saveReached(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_reachedKey, ids.toList());
  }
}
