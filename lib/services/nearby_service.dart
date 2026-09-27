import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

/// A real place near a point, from OpenStreetMap via the backend.
class LivePlace {
  final String id;
  final String name;

  /// "Fort", "Temple", "Hospital", "Café"...
  final String kind;
  final double lat;
  final double lng;
  final int distanceM;

  /// Has a Wikipedia or Wikidata entry - the places people travel for.
  final bool notable;
  final String? openingHours;
  final String? phone;
  final String? website;

  const LivePlace({
    required this.id,
    required this.name,
    required this.kind,
    required this.lat,
    required this.lng,
    required this.distanceM,
    required this.notable,
    this.openingHours,
    this.phone,
    this.website,
  });

  String get distanceLabel => distanceM < 1000
      ? "$distanceM m"
      : "${(distanceM / 1000).toStringAsFixed(distanceM < 10000 ? 1 : 0)} km";

  /// The first number in OSM's phone field, which often holds several
  /// separated by ";" - dialling the whole string would fail.
  String? get dialable {
    final raw = phone;

    if (raw == null) return null;

    final first = raw.split(RegExp(r"[;,/]")).first.trim();
    final digits = first.replaceAll(RegExp(r"[^0-9+]"), "");

    return digits.length >= 6 ? digits : null;
  }

  factory LivePlace.fromJson(Map<String, dynamic> json) {
    return LivePlace(
      id: json["id"] as String,
      name: json["name"] as String,
      kind: (json["kind"] as String?) ?? "Place",
      lat: (json["lat"] as num).toDouble(),
      lng: (json["lng"] as num).toDouble(),
      distanceM: (json["distanceM"] as num?)?.toInt() ?? 0,
      notable: json["notable"] == true,
      openingHours: json["openingHours"] as String?,
      phone: json["phone"] as String?,
      website: json["website"] as String?,
    );
  }
}

class NearbyResult {
  final List<LivePlace> places;
  final String attribution;

  const NearbyResult({required this.places, required this.attribution});
}

/// Live nearby places. See backend/nearby.js.
class NearbyService {
  const NearbyService._();

  /// Null when the lookup failed - distinct from an empty list, which
  /// is a real answer ("nothing mapped here").
  static Future<NearbyResult?> fetch({
    required double lat,
    required double lng,
    required String category,
  }) async {
    final uri = Uri.parse("${ApiConfig.baseUrl}/api/nearby").replace(
      queryParameters: {
        "lat": lat.toStringAsFixed(4),
        "lng": lng.toStringAsFixed(4),
        "category": category,
      },
    );

    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body);

      if (data is! Map || data["success"] != true) return null;

      final places = (data["places"] as List? ?? const [])
          .whereType<Map>()
          .map((p) => LivePlace.fromJson(p.cast<String, dynamic>()))
          .toList();

      return NearbyResult(
        places: places,
        attribution:
            (data["attribution"] as String?) ?? "© OpenStreetMap contributors",
      );
    } catch (e) {
      debugPrint("NearbyService.fetch: $e");
      return null;
    }
  }
}
