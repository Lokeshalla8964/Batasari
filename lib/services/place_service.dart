import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A trending place, and how many different travellers are going there
/// (3 or more).
class TrendingPlace {
  final String name;
  final int trips;

  const TrendingPlace(this.name, this.trips);
}

/// Trending places - where at least 3 different travellers have open,
/// upcoming trips (trending_places() in the database; one person's
/// copies count once). Shown as a "Trending" tag on a place's trips and
/// page (TrendingTag).
class PlaceService {
  const PlaceService._();

  static List<TrendingPlace>? _cache;
  static DateTime? _at;
  static Future<List<TrendingPlace>>? _loading;

  /// The trending places' names, as [key]s - the tags listen to it.
  static final ValueNotifier<Set<String>> trendingNames = ValueNotifier(
    const {},
  );

  /// "Araku Valley, Andhra Pradesh" and "araku valley " are one place.
  static String key(String place) =>
      place.split(",").first.trim().toLowerCase();

  static bool isTrending(String? place) =>
      place != null &&
      place.trim().isNotEmpty &&
      trendingNames.value.contains(key(place));

  /// Loads the trending places when they're older than 10 minutes - after
  /// the current frame, so a tag can ask while it is being built.
  static void warm() {
    final fresh = _at != null && DateTime.now().difference(_at!).inMinutes < 10;
    if (fresh || _loading != null) return;
    Future.microtask(trending);
  }

  @visibleForTesting
  static void debugSetTrending(List<String> places) {
    _cache = [for (final p in places) TrendingPlace(p, 3)];
    _at = DateTime.now();
    trendingNames.value = {for (final p in places) key(p)};
  }

  static Future<List<TrendingPlace>> trending() {
    final fresh = _at != null && DateTime.now().difference(_at!).inMinutes < 10;

    if (fresh && _cache != null) return Future.value(_cache!);

    return _loading ??= _load();
  }

  static Future<List<TrendingPlace>> _load() async {
    try {
      final rows = await Supabase.instance.client.rpc(
        "trending_places",
        params: {"p_limit": 8},
      );

      // 3 or more - what the database returns since supabase/v9; until
      // it's run, the older count of posts could tag almost any place.
      _cache = [
        for (final r in (rows as List).whereType<Map>())
          TrendingPlace(
            r["place"]?.toString() ?? "",
            (r["trips"] as num?)?.toInt() ?? 0,
          ),
      ].where((t) => t.name.isNotEmpty && t.trips >= 3).toList();
    } catch (e) {
      debugPrint("PlaceService.trending: $e");
      _cache ??= const [];
    }

    // After a failure too: asked again in 10 minutes, not on every tag.
    _at = DateTime.now();
    _loading = null;

    final names = {for (final t in _cache!) key(t.name)};
    if (!setEquals(names, trendingNames.value)) trendingNames.value = names;

    return _cache!;
  }
}
