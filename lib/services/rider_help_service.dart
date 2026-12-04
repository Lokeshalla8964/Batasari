import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'background_location.dart';
import 'nearby_service.dart' show metresBetween;
import 'push_service.dart';
import 'update_notifier.dart';

/// What's wrong, in the rider's words (Lokesh's notebook, 4 Dec 2026).
enum HelpProblem {
  petrol("petrol", "Petrol", "Out of petrol", "fuel"),
  repair("repair", "Repair", "Puncture or breakdown", "repair"),
  trouble("trouble", "Trouble", "Accident or unsafe", "emergency");

  const HelpProblem(this.key, this.label, this.what, this.nearby);

  final String key;
  final String label;
  final String what;

  /// The NearbyService list for it: petrol pumps, repair shops, or
  /// police and hospitals.
  final String nearby;

  static HelpProblem of(Object? key) =>
      values.where((p) => p.key == key).firstOrNull ?? HelpProblem.repair;
}

/// "800 m", "2.5 km", "12 km" - as the database says it.
String helpDistance(int metres) {
  if (metres < 950) {
    final hundreds = (metres / 100).round().clamp(1, 9);
    return "${hundreds * 100} m";
  }

  if (metres < 9750) {
    final halves = (metres / 500).round() / 2;
    final text = halves == halves.roundToDouble()
        ? halves.round().toString()
        : halves.toStringAsFixed(1);
    return "$text km";
  }

  return "${(metres / 1000).round()} km";
}

DateTime? _time(Object? value) =>
    value == null ? null : DateTime.tryParse(value.toString())?.toLocal();

int? _int(Object? value) => value is num ? value.toInt() : null;

double? _double(Object? value) => value is num ? value.toDouble() : null;

/// A request in a line: yours, or the one you're going to.
class HelpRef {
  const HelpRef({
    required this.id,
    required this.status,
    required this.problem,
  });

  final String id;
  final String status;
  final HelpProblem problem;

  static HelpRef? fromJson(Object? json) {
    if (json is! Map || json["id"] == null) return null;

    return HelpRef(
      id: json["id"].toString(),
      status: json["status"]?.toString() ?? "open",
      problem: HelpProblem.of(json["problem"]),
    );
  }
}

/// What the Bikers tab needs to know about you (rider_help_home()).
class RideHome {
  const RideHome({
    this.verified = false,
    this.helpOthers = false,
    this.riding = false,
    this.ridingUntil,
    this.onlyGroup,
    this.asking,
    this.going,
    this.canHelp = 0,
  });

  final bool verified;

  /// Chose Help other riders (once).
  final bool helpOthers;

  /// On a ride now: riders who get stuck near can ask them.
  final bool riding;
  final DateTime? ridingUntil;

  /// In Connect's "own": only this group asks and is asked - woman, man
  /// or unspecified.
  final String? onlyGroup;

  /// Your own request, while it's open or someone's coming.
  final HelpRef? asking;

  /// The request you're going to.
  final HelpRef? going;

  /// Riders near you asking, who you haven't answered.
  final int canHelp;

  factory RideHome.fromJson(Map<dynamic, dynamic> json) => RideHome(
    verified: json["verified"] == true,
    helpOthers: json["help_others"] == true,
    riding: json["riding"] == true,
    ridingUntil: _time(json["riding_until"]),
    onlyGroup: json["only_group"]?.toString(),
    asking: HelpRef.fromJson(json["asking"]),
    going: HelpRef.fromJson(json["going"]),
    canHelp: _int(json["can_help"]) ?? 0,
  );
}

/// The other rider: the one coming to you, or the one you're going to.
class HelpPerson {
  const HelpPerson({
    required this.id,
    required this.name,
    this.photo,
    this.verified = false,
    this.distanceM,
    this.seenAt,
    this.assignedAt,
    this.arrivedAt,
  });

  final String id;
  final String name;
  final String? photo;
  final bool verified;

  /// How far the one coming is, while their ride sends where they are.
  final int? distanceM;
  final DateTime? seenAt;
  final DateTime? assignedAt;
  final DateTime? arrivedAt;

  static HelpPerson? fromJson(Object? json) {
    if (json is! Map || json["id"] == null) return null;

    final photo = json["photo"]?.toString().trim();

    return HelpPerson(
      id: json["id"].toString(),
      name: json["name"]?.toString() ?? "A rider",
      photo: photo == null || photo.isEmpty ? null : photo,
      verified: json["verified"] == true,
      distanceM: _int(json["distance_m"]),
      seenAt: _time(json["seen_at"]),
      assignedAt: _time(json["assigned_at"]),
      arrivedAt: _time(json["arrived_at"]),
    );
  }
}

class HelpMessage {
  const HelpMessage({
    required this.id,
    required this.mine,
    required this.body,
    required this.at,
  });

  final int id;
  final bool mine;
  final String body;
  final DateTime at;

  static List<HelpMessage> listFrom(Object? json) => [
    for (final m in (json is List ? json : const []).whereType<Map>())
      HelpMessage(
        id: _int(m["id"]) ?? 0,
        mine: m["mine"] == true,
        body: m["body"]?.toString() ?? "",
        at: _time(m["at"]) ?? DateTime.now(),
      ),
  ];
}

/// Your own request (my_rider_help()): open, someone coming, or ended
/// in the last 30 minutes.
class MyHelpRequest {
  const MyHelpRequest({
    required this.id,
    required this.problem,
    required this.status,
    required this.createdAt,
    required this.openedAt,
    this.note,
    this.closedAt,
    this.alerted = 0,
    this.helper,
    this.messages = const [],
  });

  final String id;
  final HelpProblem problem;
  final String? note;

  /// open, coming, arrived - or done, cancelled, expired.
  final String status;
  final DateTime createdAt;

  /// When it was last opened to riders: asked, or asked again.
  final DateTime openedAt;
  final DateTime? closedAt;

  /// Riders alerted so far.
  final int alerted;
  final HelpPerson? helper;
  final List<HelpMessage> messages;

  bool get isActive =>
      status == "open" || status == "coming" || status == "arrived";

  factory MyHelpRequest.fromJson(Map<dynamic, dynamic> json) {
    final created = _time(json["created_at"]) ?? DateTime.now();
    final note = json["note"]?.toString().trim();

    return MyHelpRequest(
      id: json["id"].toString(),
      problem: HelpProblem.of(json["problem"]),
      note: note == null || note.isEmpty ? null : note,
      status: json["status"]?.toString() ?? "open",
      createdAt: created,
      openedAt: _time(json["opened_at"]) ?? created,
      closedAt: _time(json["closed_at"]),
      alerted: _int(json["alerted"]) ?? 0,
      helper: HelpPerson.fromJson(json["helper"]),
      messages: HelpMessage.listFrom(json["messages"]),
    );
  }
}

/// A rider near you who asked (rider_help_for_me()), and what it means
/// for you now.
class HelpAlert {
  const HelpAlert({
    required this.id,
    required this.problem,
    required this.state,
    required this.alertedAt,
    this.note,
    this.why,
    this.distanceM,
    this.way,
    this.asker,
    this.lat,
    this.lng,
    this.spotAt,
    this.assignedAt,
    this.messages = const [],
  });

  final String id;
  final HelpProblem problem;

  /// ask (you can go), going, there, taken (someone else went), done
  /// (sorted, after you helped), closed.
  final String state;
  final DateTime alertedAt;
  final String? note;

  /// Why it's closed for you: released, sent_back, late, done,
  /// cancelled or expired.
  final String? why;
  final int? distanceM;

  /// Which way from you: "north-east".
  final String? way;

  /// Only once you're going: who they are, and the spot.
  final HelpPerson? asker;
  final double? lat;
  final double? lng;
  final DateTime? spotAt;
  final DateTime? assignedAt;
  final List<HelpMessage> messages;

  bool get mine => state == "going" || state == "there";

  factory HelpAlert.fromJson(Map<dynamic, dynamic> json) {
    final note = json["note"]?.toString().trim();

    return HelpAlert(
      id: json["id"].toString(),
      problem: HelpProblem.of(json["problem"]),
      state: json["state"]?.toString() ?? "closed",
      alertedAt: _time(json["alerted_at"]) ?? DateTime.now(),
      note: note == null || note.isEmpty ? null : note,
      why: json["why"]?.toString(),
      distanceM: _int(json["distance_m"]),
      way: json["way"]?.toString(),
      asker: HelpPerson.fromJson(json["asker"]),
      lat: _double(json["lat"]),
      lng: _double(json["lng"]),
      spotAt: _time(json["spot_at"]),
      assignedAt: _time(json["assigned_at"]),
      messages: HelpMessage.listFrom(json["messages"]),
    );
  }
}

/// What asking did: riders alerted now, or the request already open.
class AskResult {
  const AskResult({
    required this.id,
    required this.alerted,
    this.existing = false,
  });

  final String id;
  final int alerted;
  final bool existing;
}

/// Rider help (Lokesh's notebook, 4 Dec 2026; supabase/rider_help.sql).
///
/// A rider stuck on a ride asks Verified riders within 10 km who help
/// others; the first to say yes goes. A rider who chose Help other riders
/// starts a ride, and while it's on, the phone sends where they are every
/// few minutes (BackgroundLocation, with an "On a ride" notification) so
/// the database can work out who is near - nobody sees it. While you're
/// asking, your spot is kept right for the rider coming the same way.
///
/// Each position also brings back anything you've been told since; on a
/// phone without push (PushService) it's shown as a notification, so
/// alerts arrive within about a minute while riding even before Firebase
/// is set up.
class RiderHelpService {
  RiderHelpService._();

  /// Tests answer the database's calls themselves.
  @visibleForTesting
  static Future<dynamic> Function(String fn, Map<String, dynamic> params)?
  debugRpc;

  static Future<dynamic> _rpc(
    String fn, [
    Map<String, dynamic> params = const {},
  ]) {
    final fake = debugRpc;
    if (fake != null) return fake(fn, params);
    return Supabase.instance.client.rpc(fn, params: params);
  }

  /// You, for the Bikers tab's card. Null until first read.
  static final ValueNotifier<RideHome?> home = ValueNotifier(null);

  /// Goes up when news comes in, so open screens look again.
  static final ValueNotifier<int> changed = ValueNotifier(0);

  static const String _afterKey = "batasari.rider_help.after";

  // ------------------------------------------------------------
  // YOU
  // ------------------------------------------------------------

  /// Reads where you are with rider help, and keeps the GPS going for a
  /// ride or a request that's on (after the app was closed, say).
  static Future<RideHome?> refresh() async {
    try {
      final data = await _rpc("rider_help_home");
      if (data is! Map) return home.value;

      return _use(RideHome.fromJson(data));
    } catch (e) {
      debugPrint("RiderHelpService.refresh: $e");
      return home.value;
    }
  }

  static RideHome _use(RideHome now) {
    home.value = now;
    _follow(now);
    return now;
  }

  /// Signed in: picks up a ride or a request that was on.
  static Future<void> start() async {
    await refresh();
  }

  /// Signing out: this phone stops sending, and forgets what it was told.
  static Future<void> stop() async {
    BackgroundLocation.release(BackgroundLocation.ride);
    BackgroundLocation.release(BackgroundLocation.help);
    home.value = null;
    _lastSent = null;
    _lastAt = null;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_afterKey);
    } catch (_) {
      // Nothing kept is fine.
    }
  }

  // ------------------------------------------------------------
  // RIDING
  // ------------------------------------------------------------

  /// Help other riders, on or off. Off stops a ride that's on.
  static Future<RideHome> setHelpOthers(bool on) async {
    final data = await _rpc("set_help_others", {"p_on": on});
    return _use(RideHome.fromJson(data as Map));
  }

  /// Start ride, from where you are: riders already asking near you are
  /// alerted to you at once.
  static Future<RideHome> startRide({
    required double lat,
    required double lng,
  }) async {
    final data = await _rpc("start_ride", {"p_lat": lat, "p_lng": lng});
    _lastSent = DateTime.now();
    _lastAt = (lat, lng);
    return _use(RideHome.fromJson(data as Map));
  }

  static Future<RideHome> stopRide() async {
    final data = await _rpc("stop_ride");
    return _use(RideHome.fromJson(data as Map));
  }

  /// The GPS runs for a ride, and for a request that's on - and not
  /// otherwise.
  static void _follow(RideHome now) {
    if (now.asking != null) {
      if (!BackgroundLocation.isWanted(BackgroundLocation.help)) {
        BackgroundLocation.want(BackgroundLocation.help, _moved);
      }
    } else {
      BackgroundLocation.release(BackgroundLocation.help);
    }

    if (now.riding) {
      if (!BackgroundLocation.isWanted(BackgroundLocation.ride)) {
        BackgroundLocation.want(BackgroundLocation.ride, _moved);
      }
    } else {
      BackgroundLocation.release(BackgroundLocation.ride);
    }
  }

  static DateTime? _lastSent;
  static (double, double)? _lastAt;
  static bool _sending = false;

  /// Every few minutes on a ride; about every minute while you're asking
  /// or going to someone, when where you are matters most.
  static Future<void> _moved(Position at) =>
      sendPosition(at.latitude, at.longitude);

  /// Sends where you are, if it's time to. Public for tests.
  @visibleForTesting
  static Future<void> sendPosition(double lat, double lng) async {
    if (_sending) return;

    final now = DateTime.now();
    final h = home.value;
    final urgent = h?.asking != null || h?.going != null;
    final last = _lastSent;
    final lastAt = _lastAt;
    final movedFar =
        lastAt == null || metresBetween(lat, lng, lastAt.$1, lastAt.$2) > 1000;

    if (last != null) {
      final since = now.difference(last);
      if (urgent && since < const Duration(seconds: 45)) return;
      if (!urgent && !movedFar && since < const Duration(minutes: 3)) return;
    }

    _sending = true;
    _lastSent = now;
    _lastAt = (lat, lng);

    try {
      final prefs = await SharedPreferences.getInstance();
      final after = prefs.getInt(_afterKey);

      final data = await _rpc("set_ride_position", {
        "p_lat": lat,
        "p_lng": lng,
        "p_after": after,
      });
      if (data is! Map) return;

      final lastNews = _int(data["last"]);
      if (lastNews != null) await prefs.setInt(_afterKey, lastNews);

      final news = (data["news"] as List? ?? const []).whereType<Map>();
      if (news.isNotEmpty) {
        await showNews(news);
        changed.value++;
        unawaited(refresh());
      } else if (data["riding"] != true && (h?.riding ?? false)) {
        // The ride ended: 12 hours, or stopped on another phone.
        unawaited(refresh());
      }
    } catch (e) {
      debugPrint("RiderHelpService.sendPosition: $e");
    } finally {
      _sending = false;
    }
  }

  /// News as phone notifications - unless push is on, when Firebase has
  /// shown them already. One request is one notification that changes.
  @visibleForTesting
  static Future<void> showNews(Iterable<Map<dynamic, dynamic>> news) async {
    if (PushService.active) return;

    for (final n in news) {
      final request = n["request"]?.toString() ?? "";
      final shown = debugShown;
      if (shown != null) {
        shown(n);
        continue;
      }
      await UpdateNotifier.showRiderHelp(
        id: request.hashCode & 0x7fffffff,
        title: n["title"]?.toString() ?? "Rider help",
        body: n["body"]?.toString(),
        quiet: n["quiet"] == true,
        payload: payloadFor(request: request, role: n["role"]?.toString()),
      );
    }
  }

  /// Tests see what would be shown, instead of the phone.
  @visibleForTesting
  static void Function(Map<dynamic, dynamic> news)? debugShown;

  /// Tests start each one fresh.
  @visibleForTesting
  static void debugReset() {
    home.value = null;
    _lastSent = null;
    _lastAt = null;
    _sending = false;
  }

  /// What a tap on a rider help notification opens (NotificationRouter).
  static String payloadFor({required String request, String? role}) =>
      jsonEncode({
        "kind": "rider_help",
        "request_id": request,
        "role": role == "asker" ? "asker" : "helper",
      });

  // ------------------------------------------------------------
  // ASKING
  // ------------------------------------------------------------

  /// Asks riders near you. The database's refusals (no Verified tick,
  /// five a day) are thrown for the screen to show.
  static Future<AskResult> ask(
    HelpProblem problem, {
    required double lat,
    required double lng,
    String note = "",
  }) async {
    final data = await _rpc("ask_riders_for_help", {
      "p_problem": problem.key,
      "p_note": note.trim(),
      "p_lat": lat,
      "p_lng": lng,
    });

    final map = data as Map;
    _lastSent = DateTime.now();
    _lastAt = (lat, lng);
    unawaited(refresh());

    return AskResult(
      id: map["id"].toString(),
      alerted: _int(map["alerted"]) ?? 0,
      existing: map["existing"] == true,
    );
  }

  /// Your request: open, someone coming, or ended in the last 30 minutes.
  static Future<MyHelpRequest?> mine() async {
    final data = await _rpc("my_rider_help");
    return data is Map ? MyHelpRequest.fromJson(data) : null;
  }

  /// I'm sorted (done), or I don't need help now (cancelled).
  static Future<void> finish(String id, {bool sorted = true}) async {
    await _rpc("finish_rider_help", {
      "p_request": id,
      "p_how": sorted ? "done" : "cancelled",
    });
    await refresh();
  }

  /// Sends back the one coming; riders near are asked again.
  static Future<void> sendBack(String id) async {
    await _rpc("send_back_rider_helper", {"p_request": id});
    await refresh();
  }

  /// "They're here" (the rider) or "I'm here" (the one who came).
  static Future<void> here(String id) async {
    await _rpc("rider_help_here", {"p_request": id});
  }

  static Future<void> send(String id, String body) async {
    await _rpc("send_rider_help_message", {"p_request": id, "p_body": body});
  }

  // ------------------------------------------------------------
  // HELPING
  // ------------------------------------------------------------

  /// Riders near you who asked in the last 3 hours, newest first.
  static Future<List<HelpAlert>> forMe() async {
    final data = await _rpc("rider_help_for_me");

    return [
      for (final item in (data is List ? data : const []).whereType<Map>())
        HelpAlert.fromJson(item),
    ];
  }

  /// "I can help": going, taken (someone else said yes first) or closed.
  static Future<String> offer(String id) async {
    final data = await _rpc("offer_rider_help", {"p_request": id});
    unawaited(refresh());
    return (data is Map ? data["state"]?.toString() : null) ?? "closed";
  }

  /// "Can't help now".
  static Future<void> decline(String id) async {
    await _rpc("decline_rider_help", {"p_request": id});
    unawaited(refresh());
  }

  /// "I can't come": riders near are asked again.
  static Future<void> release(String id) async {
    await _rpc("release_rider_help", {"p_request": id});
    await refresh();
  }
}
