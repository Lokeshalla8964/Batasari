import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

/// A place found by name in and around a city: a landmark, a mall, a
/// metro station, a temple, an area.
class FoundPlace {
  final String name;

  /// "Mall", "Metro station", "Temple", "Area"...
  final String kind;

  /// Where it is: "Madhapur, Hyderabad".
  final String? area;
  final double lat;
  final double lng;

  const FoundPlace({
    required this.name,
    required this.kind,
    this.area,
    required this.lat,
    required this.lng,
  });

  factory FoundPlace.fromJson(Map<String, dynamic> json) {
    return FoundPlace(
      name: json["name"] as String,
      kind: (json["kind"] as String?) ?? "Place",
      area: json["area"] as String?,
      lat: (json["lat"] as num).toDouble(),
      lng: (json["lng"] as num).toDouble(),
    );
  }
}

/// Places in and around a city by name, for "Where to meet" in Plan a
/// day out. See /api/places/search in backend/nearby.js.
class PlaceSearchService {
  const PlaceSearchService._();

  /// Replaced in tests.
  @visibleForTesting
  static http.Client? client;

  // Answers for this session; the server keeps them a day.
  static final Map<String, List<FoundPlace>> _kept = {};

  /// Places whose names match [text] near [lat], [lng], best match first.
  /// Empty on any failure: suggestions are a help, never an error.
  static Future<List<FoundPlace>> near(
    String text, {
    required double lat,
    required double lng,
  }) async {
    final q = text.trim();

    if (q.length < 2) return const [];

    // One decimal (about 10 km): everyone planning in the same city
    // shares the server's kept answers.
    final query = {
      "q": q,
      "lat": lat.toStringAsFixed(1),
      "lng": lng.toStringAsFixed(1),
    };
    final key = "${q.toLowerCase()}|${query["lat"]}|${query["lng"]}";

    final kept = _kept[key];
    if (kept != null) return kept;

    try {
      final uri = Uri.parse(
        "${ApiConfig.baseUrl}/api/places/search",
      ).replace(queryParameters: query);

      final response = await (client?.get(uri) ?? http.get(uri)).timeout(
        const Duration(seconds: 8),
      );

      if (response.statusCode != 200) return const [];

      final data = jsonDecode(response.body);

      if (data is! Map || data["success"] != true) return const [];

      final places = <FoundPlace>[];

      for (final p in (data["places"] as List? ?? const []).whereType<Map>()) {
        try {
          places.add(FoundPlace.fromJson(p.cast<String, dynamic>()));
        } catch (_) {
          // One malformed entry must not cost the rest.
        }
      }

      return _kept[key] = places;
    } catch (e) {
      debugPrint("PlaceSearchService.near: $e");
      return const [];
    }
  }

  @visibleForTesting
  static void forget() => _kept.clear();
}
