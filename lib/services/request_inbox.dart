import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'companion_trip_service.dart';
import 'connect_service.dart';

/// A request waiting for the signed-in traveller's answer: to connect,
/// or to join one of their trips. What the pop-up card shows.
class IncomingRequest {
  const IncomingRequest({
    required this.kind,
    required this.requestId,
    required this.userId,
    required this.name,
    this.at,
    this.tripId,
    this.trip,
    this.tripDate,
    this.isPlan = false,
    this.photo,
    this.verified = false,
    this.age,
    this.gender,
    this.homeCity,
    this.languages,
    this.about,
  });

  /// "connect" or "trip".
  final String kind;
  final String requestId;
  final String userId;
  final String name;
  final DateTime? at;

  /// For a trip request: which trip, as its card names it ("Araku
  /// Valley", "Movie at PVR"), and when it leaves.
  final String? tripId;
  final String? trip;
  final DateTime? tripDate;

  /// A day plan rather than a trip ("wants to join your plan").
  final bool isPlan;

  final String? photo;
  final bool verified;
  final int? age;

  /// "woman", "man" or "unspecified".
  final String? gender;
  final String? homeCity;
  final String? languages;
  final String? about;

  bool get isTrip => kind == "trip";

  /// Stays the same for the life of the request.
  String get key => "$kind:$requestId";

  factory IncomingRequest.fromJson(Map<String, dynamic> json) {
    String? text(String key) {
      final v = json[key]?.toString().trim();
      return v == null || v.isEmpty ? null : v;
    }

    return IncomingRequest(
      kind: text("kind") ?? "connect",
      requestId: text("request_id") ?? "",
      userId: text("user_id") ?? "",
      name: text("name") ?? "A traveller",
      at: DateTime.tryParse(text("at") ?? ""),
      tripId: text("trip_id"),
      trip: text("trip"),
      tripDate: DateTime.tryParse(text("trip_date") ?? ""),
      isPlan: text("trip_category") == "City Plans",
      photo: text("photo"),
      verified: json["verified"] == true,
      age: (json["age"] as num?)?.toInt(),
      gender: text("gender"),
      homeCity: text("home_city"),
      languages: text("languages"),
      about: text("about"),
    );
  }
}

/// Requests waiting for an answer, for the pop-up card (Lokesh's list,
/// item 2). One call gets connect and trip-join requests together,
/// newest first, with what the card shows about each person (see
/// my_incoming_requests() in supabase v11).
///
/// "Later" (or closing the card) means that request never floats up
/// again on this device: it waits in Connect > Requests, or on the
/// trip's page.
class RequestInbox {
  RequestInbox._();

  /// Tests answer the database's functions here instead.
  @visibleForTesting
  static Future<dynamic> Function(String fn, Map<String, dynamic> params)?
  debugRpc;

  @visibleForTesting
  static String? Function()? debugUserId;

  static Future<dynamic> _rpc(String fn, [Map<String, dynamic>? params]) {
    final fake = debugRpc;
    if (fake != null) return fake(fn, params ?? const {});
    return Supabase.instance.client.rpc(fn, params: params);
  }

  static String? get _me {
    final fake = debugUserId;
    if (fake != null) return fake();
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  static String? get _laterKey {
    final me = _me;
    return me == null ? null : "request_popup_later_$me";
  }

  /// Waiting requests that haven't been put off with Later - or all of
  /// them, with [includeLater] (a tapped notification shows its request
  /// whatever was chosen before). Empty when signed out, on an older
  /// server, or on failure.
  static Future<List<IncomingRequest>> waiting({
    bool includeLater = false,
  }) async {
    if (_me == null) return const [];

    try {
      final rows = await _rpc("my_incoming_requests");
      if (rows is! List) return const [];

      final later = includeLater ? const <String>{} : await _laterKeys();

      return [
        for (final row in rows)
          if (row is Map)
            IncomingRequest.fromJson(Map<String, dynamic>.from(row)),
      ].where((r) => r.requestId.isNotEmpty && !later.contains(r.key)).toList();
    } catch (e) {
      debugPrint("RequestInbox.waiting: $e");
      return const [];
    }
  }

  static Future<Set<String>> _laterKeys() async {
    final key = _laterKey;
    if (key == null) return const {};

    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(key) ?? const []).toSet();
    } catch (_) {
      return const {};
    }
  }

  /// [requests] never float up again; they wait in their lists.
  static Future<void> later(Iterable<IncomingRequest> requests) async {
    final key = _laterKey;
    if (key == null) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = (prefs.getStringList(key) ?? const []).toSet()
        ..addAll(requests.map((r) => r.key));

      // Old keys can go: a request answered long ago won't come back.
      final kept = keys.length > 300
          ? keys.toList().sublist(keys.length - 300)
          : keys.toList();

      await prefs.setStringList(key, kept);
    } catch (_) {}
  }

  /// Accepts or declines. Null when it worked, else a sentence to show.
  static Future<String?> answer(
    IncomingRequest request, {
    required bool accept,
  }) async {
    if (request.isTrip) {
      final ok = await CompanionTripService.respond(
        requestId: request.requestId,
        accept: accept,
      );
      if (ok) return null;

      final error = CompanionTripService.lastError;
      final message = error is PostgrestException ? error.message : "";
      if (message.contains("full")) return "This trip is already full.";
      if (message.contains("already responded")) {
        return "This request was already answered.";
      }
      return "Couldn't do that. Check your connection and try again.";
    }

    try {
      await ConnectService.respond(request.userId, accept: accept);
      return null;
    } on ConnectException catch (e) {
      return e.message;
    }
  }

  /// "Not interested": turned down quietly, and no requests of any kind
  /// from them for 30 days. Null when it worked, else a sentence.
  static Future<String?> notInterested(IncomingRequest request) async {
    try {
      await _rpc("not_interested", {
        "p_other": request.userId,
        "p_trip_request": request.isTrip ? request.requestId : null,
      });
      return null;
    } catch (e) {
      debugPrint("RequestInbox.notInterested: $e");
      return "Couldn't do that. Check your connection and try again.";
    }
  }
}
