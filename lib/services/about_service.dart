import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// "About me" - what other travellers see about someone on a trip or a
/// join request, so they know who they would be travelling with.
///
/// Read through public_about(), which returns only these fields. Age is
/// worked out from the date of birth on the server; the date itself is
/// never sent to anyone else. Batasari never asks for income, religion
/// or caste.
class TravellerAbout {
  final String? bio;
  final String? occupation;
  final int? age;
  final String? homeCity;
  final String? languages;
  final String? travelInterests;

  /// "budget" or "comfort".
  final String? travelBudget;

  /// "planner" or "spontaneous".
  final String? travelPace;

  const TravellerAbout({
    this.bio,
    this.occupation,
    this.age,
    this.homeCity,
    this.languages,
    this.travelInterests,
    this.travelBudget,
    this.travelPace,
  });

  bool get isEmpty =>
      bio == null &&
      occupation == null &&
      age == null &&
      homeCity == null &&
      languages == null &&
      travelInterests == null &&
      travelBudget == null &&
      travelPace == null;

  factory TravellerAbout.fromJson(Map<String, dynamic> json) {
    String? text(String key) {
      final v = json[key];
      return (v is String && v.trim().isNotEmpty) ? v.trim() : null;
    }

    return TravellerAbout(
      bio: text("bio"),
      occupation: text("occupation"),
      age: (json["age"] as num?)?.toInt(),
      homeCity: text("home_city"),
      languages: text("languages"),
      travelInterests: text("travel_interests"),
      travelBudget: text("travel_budget"),
      travelPace: text("travel_pace"),
    );
  }
}

class AboutService {
  const AboutService._();

  static final Map<String, TravellerAbout> _cache = {};

  /// Null when signed out or on failure. Cached for the session, since
  /// the same organiser shows on several screens.
  static Future<TravellerAbout?> fetch(String userId) async {
    final cached = _cache[userId];
    if (cached != null) return cached;

    try {
      final data = await Supabase.instance.client.rpc(
        "public_about",
        params: {"p_user": userId},
      );

      if (data is! Map) return null;

      final about = TravellerAbout.fromJson(Map<String, dynamic>.from(data));
      _cache[userId] = about;

      return about;
    } catch (e) {
      debugPrint("AboutService.fetch: $e");
      return null;
    }
  }

  /// Forget a cached profile - after the signed-in user edits their own.
  static void forget(String userId) => _cache.remove(userId);
}
