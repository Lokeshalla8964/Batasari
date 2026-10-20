import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart' show Position;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/day_plan_model.dart';
import 'auth_service.dart';
import 'background_location.dart';
import 'companion_trip_service.dart';
import 'day_plan_service.dart';
import 'nearby_service.dart' show metresBetween;
import 'user_location.dart';

/// Ticks a day plan's stop by itself when the traveller gets there
/// (Lokesh, 19 Oct 2026: "auto means whenever they enter the place it
/// ticks automatically, and untick or tick can be done by the users - no
/// option"). Standing within about 200 m of a stop for three minutes
/// ticks it - so driving past doesn't.
///
/// On Android it carries on with the app closed and the phone in a
/// pocket (Lokesh, 20 Oct 2026: "I need background location"): from the
/// moment Batasari is opened on the day, with a "Following your day"
/// notification, until every stop with a place is ticked, the day's
/// last stop is three hours past, or the traveller taps Stop for today.
/// On the website, while the page is open.
///
/// A stop the traveller unticked by hand isn't ticked again that day.
/// Only "reached" goes to the server, never the position.
class DayPlanTicker with WidgetsBindingObserver {
  DayPlanTicker._();

  static final DayPlanTicker _instance = DayPlanTicker._();

  /// Bumps when a stop was ticked here, so the Today card reloads.
  static final ValueNotifier<int> ticked = ValueNotifier(0);

  /// Whether the day is being followed now, for the Today card.
  static final ValueNotifier<bool> following = ValueNotifier(false);

  /// Close enough to count as there, and how long to stay.
  static const int nearMetres = 200;
  static const Duration stay = Duration(minutes: 3);

  static List<MyDayPlan> _plans = const [];
  static final Map<String, DateTime> _insideSince = {};
  static final Set<String> _untickedToday = {};
  static Timer? _timer;
  static Timer? _ender;
  static bool _watching = false;
  static DateTime? _stoppedOn;

  /// "Stop for today" is kept on the phone, so reopening Batasari the
  /// same day doesn't start following again.
  static const String _stoppedKey = "day_plan_stopped_on";
  static bool _restored = false;

  static String _ymd(DateTime d) => "${d.year}-${d.month}-${d.day}";

  static bool get _inBackgroundToo =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static DateTime get _today => CompanionTripService.todayInIndia;

  static bool _isToday(DateTime d) =>
      d.year == _today.year && d.month == _today.month && d.day == _today.day;

  /// Today's plans, as the Today card loaded them: followed while one of
  /// them has a stop with a place still to reach.
  static void watch(List<MyDayPlan> plans) {
    if (!_restored) {
      _restored = true;
      SharedPreferences.getInstance()
          .then((prefs) {
            if (prefs.getString(_stoppedKey) == _ymd(_today)) {
              _stoppedOn = _today;
            }
          })
          .catchError((Object e) => debugPrint("DayPlanTicker: $e"))
          .whenComplete(() => watch(plans));
      return;
    }

    _plans = [
      for (final p in plans)
        if (_isToday(p.date)) p,
    ];

    final end = _endOfDay();
    final stoppedToday = _stoppedOn != null && _isToday(_stoppedOn!);

    final needed =
        !stoppedToday &&
        DateTime.now().isBefore(end) &&
        _plans.any((p) => p.stops.any((s) => s.hasPlace && !s.ticked));

    if (needed && !_watching) {
      _watching = true;
      following.value = true;
      WidgetsBinding.instance.addObserver(_instance);
      UserLocation.position.addListener(_check);
      if (_inBackgroundToo) {
        BackgroundLocation.want(BackgroundLocation.day, _fromGps);
      }
      _start();
    } else if (!needed && _watching) {
      stop();
    }

    if (_watching) {
      _ender?.cancel();
      _ender = Timer(end.difference(DateTime.now()), stop);
    }
  }

  /// Three hours after the day's last stop, or 10 pm when the stops
  /// have no times - and never past midnight.
  static DateTime _endOfDay() {
    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day, 23, 59);

    var last = -1;
    for (final p in _plans) {
      for (final s in p.stops) {
        final m = minutesOfDay(s.startTime);
        if (m != null && m > last) last = m;
      }
    }

    final minutes = last < 0 ? 22 * 60 : last + 180;
    final end = DateTime(
      now.year,
      now.month,
      now.day,
    ).add(Duration(minutes: minutes));
    return end.isAfter(midnight) ? midnight : end;
  }

  static void stop() {
    _watching = false;
    following.value = false;
    _timer?.cancel();
    _timer = null;
    _ender?.cancel();
    _ender = null;
    UserLocation.position.removeListener(_check);
    BackgroundLocation.release(BackgroundLocation.day);
    WidgetsBinding.instance.removeObserver(_instance);
  }

  /// The Today card's "Stop for today": no more following until tomorrow
  /// (ticking by hand still works).
  static void stopForToday() {
    _stoppedOn = _today;
    stop();
    SharedPreferences.getInstance()
        .then((prefs) => prefs.setString(_stoppedKey, _ymd(_today)))
        .catchError((Object e) {
          debugPrint("DayPlanTicker.stopForToday: $e");
          return false;
        });
  }

  /// Unticked by hand: leave it unticked for the rest of the day.
  static void untickedByHand(String stopId) {
    _untickedToday.add(stopId);
    _insideSince.remove(stopId);
  }

  static void _fromGps(Position at) =>
      UserLocation.publish(at.latitude, at.longitude);

  static void _start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (!_inBackgroundToo) {
        UserLocation.refreshIfOlderThan(const Duration(seconds: 50));
      }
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
      // Android starts the background service only with the app open.
      if (_inBackgroundToo) BackgroundLocation.resumed();
      _start();
    } else if (state == AppLifecycleState.paused && !_inBackgroundToo) {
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

          // Every stop with a place reached: nothing left to follow.
          watch(_plans);
        }
      }
    }
  }
}
