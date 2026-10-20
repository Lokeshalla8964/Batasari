import 'dart:async';

import 'package:flutter/widgets.dart';

import '../models/day_plan_model.dart';
import 'auth_service.dart';
import 'companion_trip_service.dart';
import 'day_plan_service.dart';
import 'nearby_service.dart' show metresBetween;
import 'user_location.dart';

/// Ticks a day plan's stop by itself when the traveller gets there
/// (Lokesh, 19 Oct 2026: "auto means whenever they enter the place it
/// ticks automatically, and untick or tick can be done by the users - no
/// option"). While Batasari is open on a day with a plan, the phone's
/// position is checked about once a minute; standing within about 200 m
/// of a stop for three minutes ticks it - so driving past doesn't.
///
/// A stop the traveller unticked by hand isn't ticked again that day.
/// Only "reached" goes to the server, never the position. With the app
/// closed nothing is checked: that needs the location foreground service
/// and its Play video, postponed (branch later/live-location-video).
class DayPlanTicker with WidgetsBindingObserver {
  DayPlanTicker._();

  static final DayPlanTicker _instance = DayPlanTicker._();

  /// Bumps when a stop was ticked here, so the Today card reloads.
  static final ValueNotifier<int> ticked = ValueNotifier(0);

  /// Close enough to count as there, and how long to stay.
  static const int nearMetres = 200;
  static const Duration stay = Duration(minutes: 3);

  static List<MyDayPlan> _plans = const [];
  static final Map<String, DateTime> _insideSince = {};
  static final Set<String> _untickedToday = {};
  static Timer? _timer;
  static bool _watching = false;

  /// Today's plans, as the Today card loaded them: watched while the app
  /// is open, and only when one of them has a stop with a place.
  static void watch(List<MyDayPlan> plans) {
    final today = CompanionTripService.todayInIndia;
    _plans = [
      for (final p in plans)
        if (p.date.year == today.year &&
            p.date.month == today.month &&
            p.date.day == today.day)
          p,
    ];

    final needed = _plans.any(
      (p) => p.stops.any((s) => s.hasPlace && !s.ticked),
    );

    if (needed && !_watching) {
      _watching = true;
      WidgetsBinding.instance.addObserver(_instance);
      UserLocation.position.addListener(_check);
      _start();
    } else if (!needed && _watching) {
      stop();
    }
  }

  static void stop() {
    _watching = false;
    _timer?.cancel();
    _timer = null;
    UserLocation.position.removeListener(_check);
    WidgetsBinding.instance.removeObserver(_instance);
  }

  /// Unticked by hand: leave it unticked for the rest of the day.
  static void untickedByHand(String stopId) {
    _untickedToday.add(stopId);
    _insideSince.remove(stopId);
  }

  static void _start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) {
      UserLocation.refreshIfOlderThan(const Duration(seconds: 50));
      // Standing still sends no new position, so check on the clock too:
      // three minutes at a stop is three minutes whether or not it moved.
      _check();
    });
    UserLocation.refreshIfOlderThan(const Duration(seconds: 50));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_watching) return;

    if (state == AppLifecycleState.resumed) {
      _start();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
      _timer = null;
    }
  }

  static Future<void> _check() async {
    final here = UserLocation.position.value;
    if (here == null || !AuthService.isSignedIn) return;

    final now = DateTime.now();

    for (final plan in _plans) {
      for (final s in plan.stops) {
        final id = s.id;
        if (id == null ||
            !s.hasPlace ||
            s.ticked ||
            _untickedToday.contains(id)) {
          continue;
        }

        final near =
            metresBetween(here.lat, here.lng, s.placeLat!, s.placeLng!) <=
            nearMetres;

        if (!near) {
          _insideSince.remove(id);
          continue;
        }

        final since = _insideSince.putIfAbsent(id, () => now);
        if (now.difference(since) < stay) continue;

        _insideSince.remove(id);

        if (await DayPlanService.setTick(id, true)) {
          _plans = [
            for (final p in _plans)
              p.withStops([
                for (final x in p.stops)
                  x.id == id ? x.copyWith(reachedAt: now, byHand: false) : x,
              ]),
          ];
          ticked.value++;
        }
      }
    }
  }
}
