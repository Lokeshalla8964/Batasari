import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../data/destination_coordinates.dart';
import '../data/place_coordinates.dart';

/// Why there is no position, so a screen can say what would fix it.
enum LocationProblem {
  /// Location is switched off on the phone.
  serviceOff,

  /// Not allowed yet - asking would show the permission prompt.
  notAllowed,

  /// Refused for good; only the phone's settings can undo it.
  blocked,

  /// Allowed, but no fix came in time or the lookup failed.
  failed,
}

/// Where the traveller is, shared by every screen that measures from it:
/// famous places near you, guide distances, Nearby.
///
/// Distances used to be counted from Hyderabad for everyone, so a
/// traveller in Mumbai or Chennai was shown Hyderabad's day trips as
/// "nearest first". One position, found once and kept for the session,
/// means every screen measures from the same place.
class UserLocation {
  UserLocation._();

  /// The last position found this session; null until one is.
  static final ValueNotifier<({double lat, double lng})?> position =
      ValueNotifier(null);

  /// Why the last attempt found nothing; null after a success.
  static LocationProblem? problem;

  static Future<({double lat, double lng})?>? _inFlight;

  /// Finds the traveller's position.
  ///
  /// With [ask] false it never shows a permission prompt - a screen
  /// that opens should not interrupt with one - and only succeeds when
  /// location is already allowed. A button the traveller taps passes
  /// true.
  static Future<({double lat, double lng})?> locate({bool ask = false}) {
    return _inFlight ??= _locate(ask).whenComplete(() => _inFlight = null);
  }

  static Future<({double lat, double lng})?> _locate(bool ask) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        problem = LocationProblem.serviceOff;
        return null;
      }

      var permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied && ask) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.deniedForever) {
        problem = LocationProblem.blocked;
        return null;
      }

      if (permission == LocationPermission.denied) {
        problem = LocationProblem.notAllowed;
        return null;
      }

      // City-level accuracy is all "near you" needs, and it comes back
      // far faster than a GPS fix.
      final found = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 15),
        ),
      );

      publish(found.latitude, found.longitude);
      return position.value;
    } catch (e) {
      debugPrint("UserLocation.locate: $e");
      problem = LocationProblem.failed;
      return null;
    }
  }

  /// Records a position found elsewhere (Nearby asks for its own).
  static void publish(double lat, double lng) {
    problem = null;
    position.value = (lat: lat, lng: lng);
  }

  /// Estimated road km from the traveller to a guide destination, or
  /// null when either position is unknown. The same estimate Plan a
  /// trip uses, so the two never disagree.
  static int? roadKmToGuide(String destination) {
    final here = position.value;
    final there = coordinatesFor(destination);

    if (here == null || there == null) return null;

    return roadKmFromPoints((here.lat, here.lng), (there.lat, there.lng));
  }
}
