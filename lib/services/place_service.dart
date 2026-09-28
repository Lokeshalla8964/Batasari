import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A place people are posting trips to, and how many.
class TrendingPlace {
  final String name;
  final int trips;

  const TrendingPlace(this.name, this.trips);
}

/// "Trending now" - places with the most open, upcoming trips and day
/// plans on Batasari (trending_places() in the database). Empty when
/// nothing is posted; callers then show the labelled popular picks.
class PlaceService {
  const PlaceService._();

  static List<TrendingPlace>? _cache;
  static DateTime? _at;

  static Future<List<TrendingPlace>> trending() async {
    final fresh = _at != null && DateTime.now().difference(_at!).inMinutes < 10;

    if (fresh && _cache != null) return _cache!;

    try {
      final rows = await Supabase.instance.client.rpc(
        "trending_places",
        params: {"p_limit": 8},
      );

      _cache = [
        for (final r in (rows as List).whereType<Map>())
          TrendingPlace(
            r["place"]?.toString() ?? "",
            (r["trips"] as num?)?.toInt() ?? 0,
          ),
      ].where((t) => t.name.isNotEmpty).toList();
      _at = DateTime.now();
    } catch (e) {
      debugPrint("PlaceService.trending: $e");
      _cache ??= const [];
    }

    return _cache!;
  }
}
