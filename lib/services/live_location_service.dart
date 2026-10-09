import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _months = [
  "Jan",
  "Feb",
  "Mar",
  "Apr",
  "May",
  "Jun",
  "Jul",
  "Aug",
  "Sep",
  "Oct",
  "Nov",
  "Dec",
];

const _weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];

/// "Sun 11 Oct, 11:59 pm" - a minute before [end], which is midnight
/// when sharing lasts the whole trip.
String liveUntil(DateTime end) {
  final d = end.subtract(const Duration(minutes: 1));
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, "0");

  return "${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}, "
      "$hour:$minute ${d.hour < 12 ? "am" : "pm"}";
}

/// "just now", "4 min ago", "2 hours ago".
String liveAgo(DateTime at) {
  final minutes = DateTime.now().difference(at).inMinutes;

  if (minutes < 1) return "just now";
  if (minutes < 60) return "$minutes min ago";

  final hours = minutes ~/ 60;
  return hours == 1 ? "1 hour ago" : "$hours hours ago";
}

/// Someone's live location in a squad, as the squad sees it.
class LivePosition {
  const LivePosition({
    required this.userId,
    required this.lat,
    required this.lng,
    required this.updatedAt,
    required this.until,
  });

  final String userId;
  final double lat;
  final double lng;
  final DateTime updatedAt;
  final DateTime until;

  bool get running => until.isAfter(DateTime.now());

  factory LivePosition.fromRow(Map<String, dynamic> row) => LivePosition(
    userId: row["user_id"].toString(),
    lat: (row["lat"] as num).toDouble(),
    lng: (row["lng"] as num).toDouble(),
    updatedAt: DateTime.parse(row["updated_at"].toString()).toLocal(),
    until: DateTime.parse(row["until"].toString()).toLocal(),
  );
}

/// Your live location in one squad: until when, and who sees it.
class MyShare {
  const MyShare({
    required this.until,
    required this.toSquad,
    required this.toContacts,
    this.token,
  });

  final DateTime until;
  final bool toSquad;
  final bool toContacts;

  /// The private link's secret, when emergency contacts see it.
  final String? token;

  /// What emergency contacts open: no sign-in, first name and where.
  String? get link =>
      token == null ? null : "https://app.batasariapp.com/safe/$token";

  static MyShare? fromJson(Object? json) {
    if (json is! Map) return null;

    final until = DateTime.tryParse(json["until"]?.toString() ?? "");
    if (until == null) return null;

    return MyShare(
      until: until.toLocal(),
      toSquad: json["to_squad"] == true,
      toContacts: json["to_contacts"] == true,
      token: json["token"]?.toString(),
    );
  }
}

/// Live location for the whole trip (Lokesh, 10 Oct 2026; supabase/v10).
///
/// Shared from a trip's chat with the squad, with emergency contacts
/// through a private link (with Safe Mode on), or both, until the end
/// of the trip's last day or until it's stopped. On Android it carries
/// on in the background and with the screen off, with a notification
/// saying so (swiped away, it pauses until the app opens again); on
/// the website, while the page is open. Only the latest position is
/// kept, and it is deleted when sharing stops. Sending a pin once is
/// still there too (SquadService.shareLocation).
///
/// Only the device that started a share sends positions: the phone on
/// the trip, not a laptop left open at home. The app on a phone picks
/// up any share still running when it opens; the website only the ones
/// it started itself.
class LiveLocationService {
  LiveLocationService._();

  /// What you're sharing now, by squad.
  static final ValueNotifier<Map<String, MyShare>> sharing = ValueNotifier(
    const {},
  );

  /// A new position goes at most this often.
  static const Duration every = Duration(seconds: 45);

  static StreamSubscription<Position>? _positions;
  static final Map<String, DateTime> _lastSent = {};

  /// The shares this device sends positions for.
  static final Set<String> _driving = {};

  /// Squads whose sharing started on this device (the website reads it
  /// to carry on after a reload).
  static const String _hereKey = "live_location_here_v1";
  static Timer? _ender;
  static StreamSubscription<AuthState>? _auth;

  /// Tests stand in for the database and the GPS here.
  @visibleForTesting
  static Future<dynamic> Function(String fn, Map<String, dynamic> params)?
  debugRpc;

  @visibleForTesting
  static Stream<Position> Function()? debugPositions;

  @visibleForTesting
  static Future<Position> Function()? debugHere;

  /// Tests set the platform here.
  @visibleForTesting
  static bool? debugIsWeb;

  static bool get _web => debugIsWeb ?? kIsWeb;

  /// Whether this device sends positions for a share still running
  /// when it opens: the app on a phone does, for any share; the website
  /// only for one it started - never a laptop at home for a phone on
  /// the trip. Either way only with location permission.
  @visibleForTesting
  static bool drivesOnResume({
    required bool web,
    required bool startedHere,
    required bool permitted,
  }) => permitted && (!web || startedHere);

  static Future<dynamic> _rpc(String fn, Map<String, dynamic> params) {
    final fake = debugRpc;
    if (fake != null) return fake(fn, params);
    return Supabase.instance.client.rpc(fn, params: params);
  }

  /// Where you are now, or why that can't be had, in words.
  static Future<(Position?, String?)> here() async {
    final problem = await _allowed();
    if (problem != null) return (null, problem);

    try {
      return (
        await (debugHere?.call() ??
            Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high,
                timeLimit: Duration(seconds: 20),
              ),
            )),
        null,
      );
    } on TimeoutException {
      return (null, "Could not get a location fix. Try again in the open.");
    } catch (_) {
      return (null, "Could not get your location.");
    }
  }

  /// Starts sharing with [groupId] for the whole trip - with the squad,
  /// emergency contacts (the private link), or both. Null when it
  /// started; otherwise why not, in words. The database's own refusals
  /// (no Verified tick, say) are thrown for VerifiedGate to show.
  static Future<String?> start(
    String groupId, {
    bool toSquad = true,
    bool toContacts = false,
  }) async {
    final (at, problem) = await here();
    if (at == null) return problem;

    final share = MyShare.fromJson(
      await _rpc("start_live_location", {
        "p_group": groupId,
        "p_lat": at.latitude,
        "p_lng": at.longitude,
        "p_accuracy": at.accuracy,
        "p_to_squad": toSquad,
        "p_to_contacts": toContacts,
      }),
    );

    if (share == null) return "Could not start sharing your location.";

    _lastSent[groupId] = DateTime.now();
    _driving.add(groupId);
    sharing.value = {...sharing.value, groupId: share};
    _follow();
    await _rememberHere(groupId, true);

    return null;
  }

  /// Your live location for [groupId]'s squad, on or off - from the
  /// trip's chat. Null when done; otherwise why not, in words.
  static Future<String?> shareWithSquad(String groupId, bool on) =>
      _choose(groupId, squad: on);

  /// The private link for your family, on or off - from the trip's
  /// chat, with Safe Mode on. Separate from the squad: either can run
  /// alone.
  static Future<String?> shareWithFamily(String groupId, bool on) =>
      _choose(groupId, family: on);

  static Future<String?> _choose(
    String groupId, {
    bool? squad,
    bool? family,
  }) async {
    final now = sharing.value[groupId];
    final toSquad = squad ?? now?.toSquad ?? false;
    final toContacts = family ?? now?.toContacts ?? false;

    // Both off: stop - in the database too, even if this device never
    // knew it was running (started on another device).
    if (!toSquad && !toContacts) {
      await stop(groupId);
      return null;
    }

    if (now != null) {
      final share = await setAudience(
        groupId,
        toSquad: toSquad,
        toContacts: toContacts,
      );
      if (share != null) return null;
    }

    // Nothing running (or it ended): start it.
    return start(groupId, toSquad: toSquad, toContacts: toContacts);
  }

  /// Changes who sees a running share; both off ends it. Null when
  /// nothing is running any more.
  static Future<MyShare?> setAudience(
    String groupId, {
    required bool toSquad,
    required bool toContacts,
  }) async {
    final share = MyShare.fromJson(
      await _rpc("set_live_location_audience", {
        "p_group": groupId,
        "p_to_squad": toSquad,
        "p_to_contacts": toContacts,
      }),
    );

    final next = {...sharing.value};

    if (share == null) {
      next.remove(groupId);
      _lastSent.remove(groupId);
      _driving.remove(groupId);
      await _rememberHere(groupId, false);
    } else {
      next[groupId] = share;
    }

    sharing.value = next;
    _follow();

    return share;
  }

  /// Stops sharing with [groupId]: the squad and the link stop at once.
  static Future<void> stop(String groupId) async {
    sharing.value = {...sharing.value}..remove(groupId);
    _lastSent.remove(groupId);
    _driving.remove(groupId);
    _follow();
    await _rememberHere(groupId, false);

    try {
      await _rpc("stop_live_location", {"p_group": groupId});
    } catch (e) {
      debugPrint("LiveLocationService.stop: $e");
    }
  }

  /// At start-up and sign-in: shows what's still being shared (so it can
  /// be changed or stopped here) and carries on sending where this
  /// device should (drivesOnResume). Asks for nothing - without
  /// permission, the squad sees where you last were, and when.
  static Future<void> resume() async {
    final client = Supabase.instance.client;
    final me = client.auth.currentUser?.id;

    if (me == null) return;

    try {
      final rows = await client
          .from("live_locations")
          .select("group_id")
          .eq("user_id", me)
          .gt("until", DateTime.now().toUtc().toIso8601String());

      final running = <String, MyShare>{};

      for (final r in List<Map<String, dynamic>>.from(rows)) {
        final groupId = r["group_id"].toString();
        final share = MyShare.fromJson(
          await _rpc("my_live_location", {"p_group": groupId}),
        );
        if (share != null) running[groupId] = share;
      }

      final prefs = await SharedPreferences.getInstance();
      final here = (prefs.getStringList(_hereKey) ?? const <String>[])
          .where(running.containsKey)
          .toList();
      await prefs.setStringList(_hereKey, here);

      if (running.isEmpty) return;

      sharing.value = running;

      final permission = await Geolocator.checkPermission();
      final permitted =
          permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;

      for (final groupId in running.keys) {
        if (drivesOnResume(
          web: _web,
          startedHere: here.contains(groupId),
          permitted: permitted,
        )) {
          _driving.add(groupId);
        }
      }

      _follow();
    } catch (e) {
      debugPrint("LiveLocationService.resume: $e");
    }
  }

  /// Follows sign-in and sign-out: signing out stops sending (the
  /// notification goes too); signing in picks sharing up again.
  static void watchSignIn() {
    _auth ??= Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      switch (data.event) {
        case AuthChangeEvent.signedOut:
          _reset();
        case AuthChangeEvent.signedIn:
        case AuthChangeEvent.initialSession:
          resume();
        default:
          break;
      }
    });
  }

  static void _reset() {
    sharing.value = const {};
    _lastSent.clear();
    _driving.clear();
    _follow();
  }

  static Future<void> _rememberHere(String groupId, bool here) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ids = {...?prefs.getStringList(_hereKey)};
      if (here ? !ids.add(groupId) : !ids.remove(groupId)) return;
      await prefs.setStringList(_hereKey, ids.toList());
    } catch (e) {
      debugPrint("LiveLocationService.rememberHere: $e");
    }
  }

  @visibleForTesting
  static void debugReset() => _reset();

  static Future<String?> _allowed() async {
    if (debugHere != null) return null;

    if (!await Geolocator.isLocationServiceEnabled()) {
      return "Turn on location in your phone settings first.";
    }

    var permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return "Location permission is needed to share where you are.";
    }

    return null;
  }

  /// Listens to the GPS while this device sends for any share, and not
  /// otherwise; ends each squad's sharing when its time is up.
  static void _follow() {
    final now = DateTime.now();
    final running = Map.of(sharing.value)
      ..removeWhere((_, share) => !share.until.isAfter(now));

    if (running.length != sharing.value.length) sharing.value = running;

    _driving.removeWhere((groupId) => !running.containsKey(groupId));

    _ender?.cancel();
    _ender = null;

    if (running.isNotEmpty) {
      final soonest = running.values
          .map((s) => s.until)
          .reduce((a, b) => a.isBefore(b) ? a : b);
      _ender = Timer(soonest.difference(now), _follow);
    }

    if (_driving.isEmpty) {
      _positions?.cancel();
      _positions = null;
      return;
    }

    _positions ??=
        (debugPositions?.call() ??
                Geolocator.getPositionStream(locationSettings: _settings()))
            .listen(
              _moved,
              onError: (Object e) => debugPrint("LiveLocationService: $e"),
            );
  }

  static Future<void> _moved(Position at) async {
    final now = DateTime.now();

    for (final groupId in _driving.toList()) {
      final last = _lastSent[groupId];
      if (last != null && now.difference(last) < every) continue;

      _lastSent[groupId] = now;

      try {
        final until = await _rpc("update_live_location", {
          "p_group": groupId,
          "p_lat": at.latitude,
          "p_lng": at.longitude,
          "p_accuracy": at.accuracy,
        });

        // Stopped on another device, the trip ended, or you're no
        // longer in the squad.
        if (until == null) {
          sharing.value = {...sharing.value}..remove(groupId);
          _lastSent.remove(groupId);
          _driving.remove(groupId);
          _follow();
          await _rememberHere(groupId, false);
        }
      } catch (e) {
        debugPrint("LiveLocationService.update: $e");
      }
    }
  }

  static LocationSettings _settings() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      // A fix every minute, moving or not: "updated 1 min ago" tells
      // family the phone is fine; an old time tells them it isn't.
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
        intervalDuration: const Duration(minutes: 1),
        // Carries on in the background and says so; the wake lock keeps
        // a sleeping phone sending (WAKE_LOCK is in the merged manifest).
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: "Sharing your live location",
          notificationText:
              "Until your trip ends. Open Batasari to stop sharing.",
          notificationChannelName: "Live location",
          setOngoing: true,
          enableWakeLock: true,
        ),
      );
    }

    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 0,
    );
  }

  /// Everyone sharing with [groupId]'s squad right now, kept current as
  /// they move.
  static Stream<Map<String, LivePosition>> positionsIn(String groupId) {
    return Supabase.instance.client
        .from("live_locations")
        .stream(primaryKey: ["group_id", "user_id"])
        .eq("group_id", groupId)
        .map(
          (rows) => {
            for (final r in rows)
              if (r["to_squad"] == true)
                r["user_id"].toString(): LivePosition.fromRow(r),
          },
        );
  }
}
