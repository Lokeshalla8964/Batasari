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

  /// Lists that reach across a city (Fun 40 km, Temples 15, Sights 10,
  /// Town 8): the planner fetched them for the city when it was chosen.
  static const Set<String> _cityWide = {"fun", "temples", "sights", "town"};

  /// How many places of each city-wide stop are weighed together.
  static const int _choices = 10;

  /// A famous place counts as this many metres nearer.
  static const int _fameM = 3000;

  /// Fills [activities]' places for a day in the city at [cityLat],
  /// [cityLng], telling [onPlace] each one found (null: none), in two
  /// rounds:
  ///
  /// 1. The stops whose places spread across the city - go-karting,
  ///    bowling, a temple, a park, a mall - are chosen together, so they
  ///    sit close to one another: the go-kart track and the bowling alley
  ///    in the same part of town, not the nearest of each to the middle
  ///    25 km apart. A famous place counts for more.
  /// 2. Each meal (and anything else near-only) next to the stop before
  ///    it, or - first thing in the day - the stop after: breakfast by
  ///    the temple.
  static Future<void> fill(
    List<String> activities, {
    required double cityLat,
    required double cityLng,
    required void Function(int index, LivePlace? place) onPlace,
  }) async {
    final placed = List<LivePlace?>.filled(activities.length, null);
    final used = <String>{};

    // Round 1: the city-wide stops, weighed together.
    final anchors = <int>[];
    final choices = <int, List<LivePlace>>{};

    for (var i = 0; i < activities.length; i++) {
      final source = DayActivities.sources[activities[i]];
      if (source == null || !_cityWide.contains(source.$1)) continue;

      var list = await _cityList(source.$1, cityLat, cityLng);

      // A server without the Temples list yet: Sights' temples.
      if (list == null && source.$1 == "temples") {
        list = await _cityList("sights", cityLat, cityLng);
      }

      final options = list == null
          ? const <LivePlace>[]
          : DayActivities.placesFor(
              activities[i],
              list.places,
            ).take(_choices).toList();

      if (options.isEmpty) continue;

      anchors.add(i);
      choices[i] = options;
    }

    for (final (i, place) in _together(anchors, choices)) {
      placed[i] = place;
      used.add(place.id);
    }

    for (final i in anchors) {
      onPlace(i, placed[i]);
    }

    // Round 2: the rest, each beside its neighbour.
    for (var i = 0; i < activities.length; i++) {
      if (anchors.contains(i)) continue;

      LivePlace? beside;
      for (var j = i - 1; j >= 0 && beside == null; j--) {
        beside = placed[j];
      }
      for (var j = i + 1; j < activities.length && beside == null; j++) {
        beside = placed[j];
      }

      final place = await placeFor(
        activities[i],
        lat: beside?.lat ?? cityLat,
        lng: beside?.lng ?? cityLng,
        used: used,
      );

      placed[i] = place;
      if (place != null) used.add(place.id);
      onPlace(i, place);
    }
  }

  /// The places for [anchors] (stop indexes, in order) from their
  /// [choices], as close together as they can be: the fewest metres
  /// between one and the next, a famous one counting [_fameM] nearer,
  /// and the first not far from the middle of the city.
  static List<(int, LivePlace)> _together(
    List<int> anchors,
    Map<int, List<LivePlace>> choices,
  ) {
    if (anchors.isEmpty) return const [];

    double worth(LivePlace p) => p.notable ? -_fameM.toDouble() : 0;

    // best[k][c]: the least cost of a route ending at choice c of anchor k.
    final best = <List<double>>[];
    final from = <List<int>>[];

    best.add([
      for (final c in choices[anchors.first]!) c.distanceM * 0.3 + worth(c),
    ]);
    from.add(List.filled(choices[anchors.first]!.length, -1));

    for (var k = 1; k < anchors.length; k++) {
      final here = choices[anchors[k]]!;
      final there = choices[anchors[k - 1]]!;
      final cost = <double>[];
      final back = <int>[];

      for (final c in here) {
        var least = double.infinity;
        var leastAt = -1;

        for (var p = 0; p < there.length; p++) {
          if (there[p].id == c.id) continue;

          final total =
              best[k - 1][p] +
              metresBetween(there[p].lat, there[p].lng, c.lat, c.lng);

          if (total < least) {
            least = total;
            leastAt = p;
          }
        }

        cost.add(least + worth(c));
        back.add(leastAt);
      }

      best.add(cost);
      from.add(back);
    }

    // The cheapest end, then back along the way.
    var at = 0;
    for (var c = 1; c < best.last.length; c++) {
      if (best.last[c] < best.last[at]) at = c;
    }

    final picked = <(int, LivePlace)>[];

    for (var k = anchors.length - 1; k >= 0 && at >= 0; k--) {
      picked.add((anchors[k], choices[anchors[k]]![at]));
      at = from[k][at];
    }

    // The same place chosen for two stops (one list): the later keeps it.
    final seen = <String>{};

    return [
      for (final (i, p) in picked.reversed)
        if (seen.add(p.id)) (i, p),
    ];
  }

  /// The city's list of [category], kept from when the city was chosen,
  /// or fetched now - measured from the middle of the city.
  static Future<NearbyResult?> _cityList(
    String category,
    double lat,
    double lng,
  ) async =>
      NearbyService.peek(lat: lat, lng: lng, category: category) ??
      await NearbyService.fetch(lat: lat, lng: lng, category: category);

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
