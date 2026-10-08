import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'api_config.dart';
import 'auth_service.dart';

/// A traveller found by name or Batasari ID - only what a trip card
/// already shows. See backend/travellers.js.
class TravellerCard {
  final String id;

  /// The 8-character Batasari ID, e.g. "0B82B945".
  final String batasariId;

  final String name;
  final String? photo;
  final String? homeCity;
  final bool verified;

  /// The signed-in traveller themselves, found by their own name or ID.
  final bool isYou;

  const TravellerCard({
    required this.id,
    required this.batasariId,
    required this.name,
    this.photo,
    this.homeCity,
    this.verified = false,
    this.isYou = false,
  });

  factory TravellerCard.fromJson(Map<String, dynamic> json) {
    String? text(String key) {
      final value = (json[key] as String?)?.trim();
      return value == null || value.isEmpty ? null : value;
    }

    return TravellerCard(
      id: json["id"] as String,
      batasariId: text("batasariId") ?? "",
      name: text("name") ?? "Traveller",
      photo: text("photo"),
      homeCity: text("homeCity"),
      verified: json["verified"] == true,
      isYou: json["isYou"] == true,
    );
  }

  String get initials {
    final parts = name.split(RegExp(r"\s+")).where((p) => p.isNotEmpty);
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }
}

/// A failed search, with the words to show for it - the server's own
/// where it sent some ("Too many searches. Try again in a minute.").
class TravellerSearchException implements Exception {
  const TravellerSearchException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Finding travellers by name or Batasari ID, and whether others may
/// find you by name.
class TravellerSearchService {
  TravellerSearchService._();

  /// Names need three letters; a Batasari ID is eight characters.
  static const int minLetters = 3;

  static const String failedMessage =
      "Couldn't search right now. Check your connection and try again.";

  @visibleForTesting
  static http.Client? client;

  @visibleForTesting
  static String? Function() accessToken = () =>
      Supabase.instance.client.auth.currentSession?.accessToken;

  /// Whether there is a sign-in to search with.
  static bool get signedIn {
    try {
      final token = accessToken();
      return token != null && token.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Whether [query] is long enough to look up.
  static bool canSearch(String query) =>
      query.trim().replaceAll(RegExp(r"[\s.'-]"), "").length >= minLetters;

  static Future<List<TravellerCard>> search(String query) async {
    final token = accessToken();

    if (token == null || token.isEmpty) {
      throw const TravellerSearchException("Sign in to find travellers.");
    }

    final uri = Uri.parse(
      "${ApiConfig.baseUrl}/api/travellers/search",
    ).replace(queryParameters: {"q": query.trim()});

    final http.Response response;

    try {
      final headers = {"Authorization": "Bearer $token"};
      response =
          await (client?.get(uri, headers: headers) ??
                  http.get(uri, headers: headers))
              .timeout(const Duration(seconds: 20));
    } catch (e) {
      debugPrint("TravellerSearchService: $e");
      throw const TravellerSearchException(failedMessage);
    }

    Map? data;

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map) data = decoded;
    } catch (_) {}

    if (response.statusCode != 200 || data?["success"] != true) {
      final message = data?["message"];

      // A server error's own words can be a database message - not
      // something to show a traveller.
      throw TravellerSearchException(
        message is String &&
                message.trim().isNotEmpty &&
                response.statusCode < 500
            ? message
            : failedMessage,
      );
    }

    final found = <TravellerCard>[];

    for (final t
        in (data!["travellers"] as List? ?? const []).whereType<Map>()) {
      try {
        found.add(TravellerCard.fromJson(t.cast<String, dynamic>()));
      } catch (_) {
        // One malformed entry must not cost the whole list.
      }
    }

    return found;
  }

  // ------------------------------------------------------------
  // "Let others find me" (by name, and in Connect)
  // ------------------------------------------------------------

  static SupabaseClient get _db => Supabase.instance.client;

  /// Whether others can find the signed-in traveller by name. True
  /// until they turn it off - and true while the setting doesn't exist
  /// yet in the database, because then everyone is findable.
  static Future<bool> findableByName() async {
    final uid = AuthService.user?.id;
    if (uid == null) return true;

    try {
      final row = await _db
          .from("profiles")
          .select("searchable")
          .eq("id", uid)
          .maybeSingle();

      return row?["searchable"] != false;
    } catch (e) {
      debugPrint("findableByName: $e");
      return true;
    }
  }

  /// Saves the switch. False when it couldn't be saved - the screen
  /// then puts the switch back, rather than showing a choice that
  /// isn't in force.
  static Future<bool> setFindableByName(bool on) async {
    final uid = AuthService.user?.id;
    if (uid == null) return false;

    try {
      final rows = await _db
          .from("profiles")
          .update({"searchable": on})
          .eq("id", uid)
          .select("searchable");

      return rows.isNotEmpty && rows.first["searchable"] == on;
    } catch (e) {
      debugPrint("setFindableByName: $e");
      return false;
    }
  }
}
