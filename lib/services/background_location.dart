import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// The phone's position with Batasari in the background: one GPS stream,
/// shared by live location and a day plan's ticks (Lokesh, 20 Oct 2026:
/// "I need background location").
///
/// On Android the stream carries on with the app closed or the screen
/// off, with a notification saying why - Android allows that only as a
/// "location" foreground service, which Play asks a declaration and a
/// short video for (docs/play-store/listing.md). The notification names
/// the most important use running: asking riders for help, then live
/// location, then a ride, then the day plan. On the website, positions
/// come while the page is open.
///
/// Android starts the service only while Batasari is on screen, so a
/// change of words with the app in the background can fail; [resumed]
/// tries again when the app is opened.
class BackgroundLocation {
  BackgroundLocation._();

  /// Who wants positions, in the order their words win.
  static const String live = "live";
  static const String day = "day";

  /// Asking riders near you for help (RiderHelpService): your spot stays
  /// right for the rider coming.
  static const String help = "help";

  /// On a ride, helping riders near you who get stuck (RiderHelpService).
  static const String ride = "ride";

  static const List<String> _order = [help, live, ride, day];

  static final Map<String, ValueChanged<Position>> _wanting = {};
  static StreamSubscription<Position>? _positions;
  static String? _showing;

  /// For tests: positions without the GPS.
  static Stream<Position> Function()? debugPositions;

  static bool isWanted(String who) => _wanting.containsKey(who);

  /// [who] gets every position from now on, until [release].
  static void want(String who, ValueChanged<Position> onPosition) {
    _wanting[who] = onPosition;
    _follow();
  }

  static void release(String who) {
    if (_wanting.remove(who) != null) _follow();
  }

  /// The app is on screen again: start what couldn't start before.
  static void resumed() => _follow(retry: true);

  static void _follow({bool retry = false}) {
    String? lead;
    for (final who in _order) {
      if (_wanting.containsKey(who)) {
        lead = who;
        break;
      }
    }

    if (lead == null) {
      _positions?.cancel();
      _positions = null;
      _showing = null;
      return;
    }

    if (lead == _showing && _positions != null && !retry) return;

    _positions?.cancel();
    _showing = lead;

    try {
      _positions =
          (debugPositions?.call() ??
                  Geolocator.getPositionStream(
                    locationSettings: _settings(lead),
                  ))
              .listen(
                (at) {
                  for (final send in _wanting.values.toList()) {
                    send(at);
                  }
                },
                onError: (Object e) {
                  // Most often: Android wouldn't start the service with
                  // the app in the background. Opening the app retries.
                  debugPrint("BackgroundLocation: $e");
                  _positions = null;
                },
              );
    } catch (e) {
      debugPrint("BackgroundLocation.start: $e");
      _positions = null;
    }
  }

  static LocationSettings _settings(String lead) {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      // A fix every minute, moving or not: "updated 1 min ago" tells
      // family the phone is fine, and a stop ticks after three minutes
      // there. The wake lock keeps a sleeping phone going.
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
        intervalDuration: const Duration(minutes: 1),
        foregroundNotificationConfig: switch (lead) {
          help => const ForegroundNotificationConfig(
            notificationTitle: "Asking riders near you for help",
            notificationText:
                "Your spot stays right for the rider coming. Open Batasari "
                "when you're sorted.",
            notificationChannelName: "Rider help",
            setOngoing: true,
            enableWakeLock: true,
          ),
          live => const ForegroundNotificationConfig(
            notificationTitle: "Sharing your live location",
            notificationText:
                "Until your trip ends. Open Batasari to stop sharing.",
            notificationChannelName: "Live location",
            setOngoing: true,
            enableWakeLock: true,
          ),
          ride => const ForegroundNotificationConfig(
            notificationTitle: "On a ride",
            notificationText:
                "Riders near you who get stuck can ask you for help. Open "
                "Batasari to stop the ride.",
            notificationChannelName: "Ride mode",
            setOngoing: true,
            enableWakeLock: true,
          ),
          _ => const ForegroundNotificationConfig(
            notificationTitle: "Following your day",
            notificationText:
                "Stops tick when you reach them. Open Batasari to stop.",
            notificationChannelName: "Day plan",
            setOngoing: true,
            enableWakeLock: true,
          ),
        },
      );
    }

    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 0,
    );
  }
}
