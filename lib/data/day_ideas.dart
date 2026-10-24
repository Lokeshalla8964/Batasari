import 'package:flutter/material.dart';

import '../services/nearby_service.dart';
import 'day_activities.dart';

/// A ready-made day out to start from (Lokesh, 24 Oct 2026: "Plan a day
/// for all those go-kartings, whatever in it, give them"): what to do and
/// when. Picked, each stop is filled with a real place near the city -
/// near the stop before it - from the same lists "Pick a place" offers,
/// each with its way to book; every stop can still be changed.
class DayIdea {
  const DayIdea(this.title, this.icon, this.stops);

  final String title;
  final IconData icon;

  /// Each stop's activity (DayActivities) and when it starts, in minutes
  /// after midnight.
  final List<(String, int)> stops;

  /// "Go-karting · Lunch · Bowling or gaming · Dinner".
  String get line => stops.map((s) => s.$1).join(" · ");
}

class DayIdeas {
  const DayIdeas._();

  static const List<DayIdea> all = [
    DayIdea("Fun and games", Icons.sports_motorsports_outlined, [
      ("Go-karting", 10 * 60 + 30),
      ("Lunch", 13 * 60),
      ("Bowling or gaming", 15 * 60),
      ("Dinner", 19 * 60 + 30),
    ]),
    DayIdea("Theme park day", Icons.attractions_outlined, [
      ("Breakfast", 8 * 60 + 30),
      ("Amusement or water park", 10 * 60),
      ("Dinner", 19 * 60 + 30),
    ]),
    DayIdea("Lakes and boating", Icons.rowing, [
      ("Park or lake", 9 * 60),
      ("Boating", 10 * 60 + 30),
      ("Lunch", 13 * 60),
      ("Cafe hopping", 16 * 60),
    ]),
    DayIdea("Temple day", Icons.temple_hindu_outlined, [
      ("Breakfast", 7 * 60 + 30),
      ("Temple visit", 9 * 60),
      ("Lunch", 13 * 60),
      ("Park or lake", 16 * 60 + 30),
    ]),
    DayIdea("Movie and shopping", Icons.local_movies_outlined, [
      ("Shopping", 11 * 60),
      ("Lunch", 13 * 60 + 30),
      ("Movie", 16 * 60),
      ("Dinner", 20 * 60),
    ]),
    DayIdea("Food trail", Icons.ramen_dining_outlined, [
      ("Breakfast", 8 * 60 + 30),
      ("Food walk", 11 * 60),
      ("Cafe hopping", 16 * 60),
      ("Dinner", 20 * 60),
    ]),
    DayIdea("Family day", Icons.family_restroom, [
      ("Zoo", 9 * 60 + 30),
      ("Lunch", 13 * 60),
      ("Museum", 15 * 60),
      ("Park or lake", 17 * 60),
    ]),
    DayIdea("Active day", Icons.directions_bike_outlined, [
      ("Morning ride or trek", 6 * 60),
      ("Breakfast", 8 * 60 + 30),
      ("Sports", 17 * 60),
    ]),
  ];

  /// Whether every stop of [idea] has its kind of place in the city, by
  /// Near you's [lists] there (null: not known yet).
  static bool fits(DayIdea idea, Map<String, List<LivePlace>?> lists) =>
      idea.stops.every((s) => DayActivities.isThere(s.$1, lists));

  /// How far a famous place may be and still be picked over the nearest:
  /// lunch is close by, a theme park is worth the drive.
  static const Map<String, int> _reachM = {
    "food": 3000,
    "town": 8000,
    "fun": 40000,
    "sights": 15000,
    "temples": 15000,
  };

  /// A real place for [activity] near [lat], [lng], or null: from the
  /// lists "Pick a place" offers, a famous one close enough, else the
  /// first - nearest, or famous first for sights and temples - leaving
  /// out any in [used].
  static Future<LivePlace?> placeFor(
    String activity, {
    required double lat,
    required double lng,
    Set<String> used = const {},
  }) async {
    final source = DayActivities.sources[activity];
    if (source == null) return null;

    Future<NearbyResult?> list(String category) async =>
        NearbyService.peek(lat: lat, lng: lng, category: category) ??
        await NearbyService.fetch(lat: lat, lng: lng, category: category);

    var found = await list(source.$1);

    // A server without the Temples list yet: Sights' temples.
    if (found == null && source.$1 == "temples") found = await list("sights");
    if (found == null) return null;

    final places = [
      for (final p in DayActivities.placesFor(activity, found.places))
        if (!used.contains(p.id)) p,
    ];
    final reach = _reachM[source.$1] ?? 8000;

    return places.where((p) => p.notable && p.distanceM <= reach).firstOrNull ??
        places.firstOrNull;
  }
}
