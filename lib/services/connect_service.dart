import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'traveller_search_service.dart';

/// How you and someone are connected.
enum ConnectState {
  none,

  /// You asked; they haven't answered.
  sent,

  /// They asked you.
  received,
  connected,
}

ConnectState _state(Object? value) => switch (value?.toString()) {
  "sent" => ConnectState.sent,
  "received" => ConnectState.received,
  "connected" => ConnectState.connected,
  _ => ConnectState.none,
};

/// Someone in Connect: who they are, where they're heading, whether
/// they're online, and how they're connected to you.
class ConnectPerson {
  const ConnectPerson({
    required this.id,
    required this.name,
    this.photo,
    this.homeCity,
    this.age,
    this.gender,
    this.headingTo,
    this.headingFrom,
    this.headingUntil,
    this.online = false,
    this.link = ConnectState.none,
    this.since,
  });

  final String id;
  final String name;
  final String? photo;
  final String? homeCity;
  final int? age;

  /// "woman", "man" or "unspecified" - shown on the card as Female, Male
  /// or Prefer not to say. Null from an older server.
  final String? gender;
  final String? headingTo;
  final DateTime? headingFrom;
  final DateTime? headingUntil;
  final bool online;
  final ConnectState link;

  /// When the connection or request was made.
  final DateTime? since;

  factory ConnectPerson.fromRow(Map<String, dynamic> row) {
    String? text(String key) {
      final value = row[key]?.toString().trim();
      return value == null || value.isEmpty ? null : value;
    }

    DateTime? date(String key) => DateTime.tryParse(row[key]?.toString() ?? "");

    return ConnectPerson(
      id: row["id"].toString(),
      name: text("full_name") ?? "Traveller",
      photo: text("profile_image_url"),
      homeCity: text("home_city"),
      age: (row["age"] as num?)?.toInt(),
      // connect_people sends it in its verified_gender column.
      gender: text("gender") ?? text("verified_gender"),
      headingTo: text("heading_to"),
      headingFrom: date("heading_from"),
      headingUntil: date("heading_until"),
      online: row["online"] == true,
      link: _state(row["connection"]),
      since: date("since"),
    );
  }

  ConnectPerson withLink(ConnectState link) => ConnectPerson(
    id: id,
    name: name,
    photo: photo,
    homeCity: homeCity,
    age: age,
    gender: gender,
    headingTo: headingTo,
    headingFrom: headingFrom,
    headingUntil: headingUntil,
    online: online,
    link: link,
    since: since,
  );

  /// The 8-character Batasari ID, as on their profile.
  String get batasariId {
    final compact = id.replaceAll("-", "");
    return (compact.length <= 8 ? compact : compact.substring(0, 8))
        .toUpperCase();
  }

  /// For the traveller's profile screen. Everyone in Connect has the
  /// Verified tick.
  TravellerCard get card => TravellerCard(
    id: id,
    batasariId: batasariId,
    name: name,
    photo: photo,
    homeCity: homeCity,
    verified: true,
  );
}

/// Where you're heading next, as others see it in Connect.
class Heading {
  const Heading({required this.place, this.from, this.until});

  final String place;
  final DateTime? from;
  final DateTime? until;
}

/// Who sees you in Connect, and which group is yours.
class ConnectMode {
  const ConnectMode({required this.own, this.group});

  /// True: only your own group sees you, and you see only them.
  final bool own;

  /// "woman", "man" or "unspecified" (preferred not to say) - the group
  /// staff confirmed - or null without the Verified tick.
  final String? group;
}

/// Why a connect action didn't work, in words for the traveller - or
/// the database's own refusal (VerifiedGate turns its hints into the
/// right sheet).
class ConnectException implements Exception {
  const ConnectException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => message;
}

/// Connect: travellers going your way, and connections - a request one
/// person accepts or declines. See supabase/v8_connect.sql.
class ConnectService {
  ConnectService._();

  /// Tests answer the database's functions here instead.
  @visibleForTesting
  static Future<dynamic> Function(String fn, Map<String, dynamic> params)?
  debugRpc;

  static Future<dynamic> _rpc(String fn, [Map<String, dynamic>? params]) {
    final fake = debugRpc;
    if (fake != null) return fake(fn, params ?? const {});
    return Supabase.instance.client.rpc(fn, params: params);
  }

  static List<ConnectPerson> _people(dynamic rows) => [
    for (final row in (rows as List? ?? const []))
      ConnectPerson.fromRow(Map<String, dynamic>.from(row as Map)),
  ];

  static String? _day(DateTime? d) => d?.toIso8601String().substring(0, 10);

  /// Travellers going somewhere - to [place], when given - online first.
  /// [gender] is "woman" or "man" (verified gender), "unspecified" (they
  /// preferred not to say), or null for all.
  ///
  /// Premium (v19): [language] they speak, and an age range. The
  /// database ignores them for anyone else; they are only sent when
  /// set.
  static Future<List<ConnectPerson>> people({
    String? place,
    String? gender,
    bool onlineOnly = false,
    String? language,
    int? minAge,
    int? maxAge,
  }) async {
    return _people(
      await _rpc("connect_people", {
        "p_place": (place?.trim().isEmpty ?? true) ? null : place!.trim(),
        "p_gender": gender,
        "p_online_only": onlineOnly,
        if (language != null && language.trim().isNotEmpty) "p_language": language.trim(),
        "p_min_age": ?minAge,
        "p_max_age": ?maxAge,
      }),
    );
  }

  /// Your connections and requests, newest first.
  static Future<List<ConnectPerson>> mine() async =>
      _people(await _rpc("my_connections"));

  /// People whose home city is [city], or who said they're in it now -
  /// what they chose to share, never a live location. Same rules as the
  /// rest of Connect (see connect_locals(), supabase v11).
  static Future<List<ConnectPerson>> locals(String city) async =>
      _people(await _rpc("connect_locals", {"p_city": city.trim()}));

  /// Asks [id] to connect. Connected straight away when they had asked you.
  static Future<ConnectState> request(String id) =>
      _act("connect_request", {"p_other": id});

  static Future<ConnectState> respond(String id, {required bool accept}) =>
      _act("connect_respond", {"p_other": id, "p_accept": accept});

  /// Cancels your request, or removes a connection.
  static Future<ConnectState> remove(String id) =>
      _act("connect_remove", {"p_other": id});

  static Future<ConnectState> _act(
    String fn,
    Map<String, dynamic> params,
  ) async {
    try {
      return _state(await _rpc(fn, params));
    } on PostgrestException catch (e) {
      throw ConnectException(e.message, cause: e);
    } catch (e) {
      throw ConnectException(
        "Couldn't do that. Check your connection and try again.",
        cause: e,
      );
    }
  }

  /// Whether you're in All or your own group, and which group that is.
  static Future<ConnectMode> myMode() async {
    try {
      final Map<String, dynamic>? row;

      if (debugRpc != null) {
        final fake = await debugRpc!("my_mode", const {});
        row = fake == null ? null : Map<String, dynamic>.from(fake as Map);
      } else {
        final me = Supabase.instance.client.auth.currentUser?.id;
        if (me == null) return const ConnectMode(own: false);

        row = await Supabase.instance.client
            .from("profiles")
            .select("connect_mode, verified_gender, is_verified")
            .eq("id", me)
            .maybeSingle();
      }

      final verified = row?["is_verified"] == true;
      final gender = row?["verified_gender"]?.toString();

      return ConnectMode(
        own: row?["connect_mode"] == "own",
        group: !verified
            ? null
            : (gender == "woman" || gender == "man")
            ? gender
            : "unspecified",
      );
    } catch (e) {
      debugPrint("ConnectService.myMode: $e");
      return const ConnectMode(own: false);
    }
  }

  /// A woman's first Connect starts on "Women" (Lokesh, 2026-10-14):
  /// only women see her until she taps All. True until that has been
  /// done once for this account on this device.
  static Future<bool> womenStartPending() async {
    final key = _womenStartKey();
    if (key == null) return false;

    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(key) != true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> markWomenStartDone() async {
    final key = _womenStartKey();
    if (key == null) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, true);
    } catch (_) {}
  }

  static String? _womenStartKey() {
    final me = debugRpc != null
        ? "test"
        : Supabase.instance.client.auth.currentUser?.id;
    return me == null ? null : "connect_women_start_$me";
  }

  /// All (false) or only your own group (true). Throws [ConnectException].
  static Future<void> setOwnOnly(bool own) async {
    try {
      await _rpc("set_connect_mode", {"p_mode": own ? "own" : "all"});
    } on PostgrestException catch (e) {
      throw ConnectException(e.message, cause: e);
    } catch (e) {
      throw ConnectException(
        "Couldn't change that. Check your connection and try again.",
        cause: e,
      );
    }
  }

  /// Your own "heading to", or null when you haven't said (or it has
  /// passed).
  static Future<Heading?> myHeading() async {
    try {
      final Map<String, dynamic>? row;

      if (debugRpc != null) {
        final fake = await debugRpc!("my_heading", const {});
        row = fake == null ? null : Map<String, dynamic>.from(fake as Map);
      } else {
        final me = Supabase.instance.client.auth.currentUser?.id;
        if (me == null) return null;

        row = await Supabase.instance.client
            .from("profiles")
            .select("heading_to, heading_from, heading_until")
            .eq("id", me)
            .maybeSingle();
      }

      final place = row?["heading_to"]?.toString().trim() ?? "";
      if (place.isEmpty) return null;

      final until = DateTime.tryParse(row?["heading_until"]?.toString() ?? "");
      final from = DateTime.tryParse(row?["heading_from"]?.toString() ?? "");
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final last = until ?? from;
      if (last != null && last.isBefore(today)) return null;

      return Heading(place: place, from: from, until: until);
    } catch (e) {
      debugPrint("ConnectService.myHeading: $e");
      return null;
    }
  }

  /// Sets where you're heading (null clears it). Throws [ConnectException].
  static Future<void> setHeading(
    String? place, {
    DateTime? from,
    DateTime? until,
  }) async {
    try {
      await _rpc("set_heading", {
        "p_place": place,
        "p_from": _day(from),
        "p_until": _day(until),
      });
    } on PostgrestException catch (e) {
      throw ConnectException(e.message, cause: e);
    } catch (e) {
      throw ConnectException(
        "Couldn't save that. Check your connection and try again.",
        cause: e,
      );
    }
  }
}

/// "Online now" in Connect: while the app is open it tells the server,
/// every two minutes, that you're here. Nothing else is recorded.
class OnlineNow with WidgetsBindingObserver {
  OnlineNow._();

  static final OnlineNow _instance = OnlineNow._();
  static Timer? _timer;
  static bool _started = false;

  static void start() {
    if (_started) return;
    _started = true;

    WidgetsBinding.instance.addObserver(_instance);
    _beat();
    _timer = Timer.periodic(const Duration(minutes: 2), (_) => _beat());
  }

  static Future<void> _beat() async {
    if (Supabase.instance.client.auth.currentUser == null) return;

    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return;

    try {
      await Supabase.instance.client.rpc("touch_presence");
    } catch (_) {
      // Before v8_connect.sql has run, or offline: nobody is shown
      // online, which is the safe way round.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _beat();
  }

  @visibleForTesting
  static void stop() {
    _timer?.cancel();
    _timer = null;
    if (_started) WidgetsBinding.instance.removeObserver(_instance);
    _started = false;
  }
}
