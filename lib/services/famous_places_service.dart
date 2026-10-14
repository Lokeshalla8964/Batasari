import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/india_places.dart';
import 'api_config.dart';

/// A well-known sight from Wikidata, via the backend. See
/// backend/famous-places.js.
class FamousPlace {
  final String id;
  final String name;

  /// Wikidata's one-line description, e.g. "Shiva cave temples and
  /// UNESCO world heritage site on a Mumbai harbor island".
  final String? description;

  final double lat;
  final double lng;

  /// "Fort", "Temple", "Beach", "World Heritage Site"...
  final String kind;
  final bool worldHeritage;

  /// A 640-wide photo, and the Commons page naming its author and
  /// licence.
  final String? image;
  final String? imagePage;

  final String? wikipedia;

  /// Straight-line km from where the list was centred: the traveller
  /// for places near them, the searched place for a search.
  final double distanceKm;

  /// Straight-line km from the traveller, on a search made with their
  /// position.
  final double? fromYouKm;

  const FamousPlace({
    required this.id,
    required this.name,
    required this.lat,
    required this.lng,
    required this.kind,
    required this.distanceKm,
    this.description,
    this.worldHeritage = false,
    this.image,
    this.imagePage,
    this.wikipedia,
    this.fromYouKm,
  });

  factory FamousPlace.fromJson(Map<String, dynamic> json) {
    String? text(String key) {
      final value = (json[key] as String?)?.trim();
      return value == null || value.isEmpty ? null : value;
    }

    return FamousPlace(
      id: json["id"] as String,
      name: json["name"] as String,
      description: text("description"),
      lat: (json["lat"] as num).toDouble(),
      lng: (json["lng"] as num).toDouble(),
      kind: text("kind") ?? "Attraction",
      worldHeritage: json["worldHeritage"] == true,
      image: text("image"),
      imagePage: text("imagePage"),
      wikipedia: text("wikipedia"),
      distanceKm: (json["distanceKm"] as num?)?.toDouble() ?? 0,
      fromYouKm: (json["fromYouKm"] as num?)?.toDouble(),
    );
  }

  /// "Shiva cave temples..." with a capital letter, or null.
  String? get summary {
    final d = description;
    if (d == null) return null;

    return d[0].toUpperCase() + d.substring(1);
  }

  /// "800 m", "6.5 km", "4 km", "42 km".
  static String kmLabel(double km) {
    if (km < 1) return "${(km * 1000).round()} m";

    if (km < 10) {
      final tenths = km.toStringAsFixed(1);
      return "${tenths.endsWith(".0") ? tenths.substring(0, tenths.length - 2) : tenths} km";
    }

    return "${km.round()} km";
  }
}

/// The searched place a list of sights belongs to.
class FamousCentre {
  final String name;
  final double lat;
  final double lng;

  const FamousCentre({
    required this.name,
    required this.lat,
    required this.lng,
  });
}

class FamousResult {
  final List<FamousPlace> places;

  /// The place that was searched for; null for places near you.
  final FamousCentre? place;

  const FamousResult({required this.places, this.place});
}

/// A failed lookup, with the words to show for it.
class FamousPlacesException implements Exception {
  const FamousPlacesException(this.message, {this.notFound = false});

  final String message;

  /// The search found no such place - the message says what to try.
  final bool notFound;

  @override
  String toString() => message;
}

/// Famous places near a position, or around any place in India.
class FamousPlacesService {
  FamousPlacesService._();

  static const String failedMessage = "Couldn't load famous places. Try again";

  /// Replaced in tests.
  @visibleForTesting
  static http.Client? client;

  // Answers for this session. The backend keeps them for weeks; this
  // only saves the round trip when Home is rebuilt or a search is
  // typed again.
  static final Map<String, FamousResult> _kept = {};

  /// Famous places around [lat], [lng], best first.
  static Future<FamousResult> near({required double lat, required double lng}) {
    return _get({"lat": _coord(lat), "lng": _coord(lng)});
  }

  /// The place called [query] and its famous sights. With the
  /// traveller's position, each sight also says how far it is from
  /// them.
  static Future<FamousResult> search(String query, {double? lat, double? lng}) {
    return _get({
      "q": query.trim(),
      if (lat != null && lng != null) ...{
        "lat": _coord(lat),
        "lng": _coord(lng),
      },
    });
  }

  /// The famous sights of a place picked from search: by its Wikidata
  /// [id] when known, which finds exactly that place ("Aurangabad" is
  /// in two states), else by [name].
  static Future<FamousResult> inPlace({
    String? id,
    required String name,
    double? lat,
    double? lng,
  }) {
    if (id == null) return search(name, lat: lat, lng: lng);

    return _get({
      "id": id,
      if (lat != null && lng != null) ...{
        "lat": _coord(lat),
        "lng": _coord(lng),
      },
    }, name: name);
  }

  static final Map<String, List<IndiaPlace>> _suggested = {};

  /// Places in India whose names start with [text], from the server -
  /// for the rare place the app's own list lacks. Empty on any failure:
  /// suggestions are a help, never an error.
  static Future<List<IndiaPlace>> suggest(String text) async {
    final q = text.trim().toLowerCase();

    if (q.length < 2) return const [];

    final kept = _suggested[q];
    if (kept != null) return kept;

    try {
      final uri = Uri.parse(
        "${ApiConfig.baseUrl}/api/places/suggest",
      ).replace(queryParameters: {"q": q});

      final response = await (client?.get(uri) ?? http.get(uri)).timeout(
        const Duration(seconds: 12),
      );

      if (response.statusCode != 200) return const [];

      final data = jsonDecode(response.body);

      if (data is! Map || data["success"] != true) return const [];

      final places = <IndiaPlace>[];

      for (final p in (data["places"] as List? ?? const []).whereType<Map>()) {
        final name = (p["name"] as String?)?.trim();

        if (name == null || name.isEmpty) continue;

        final description = (p["description"] as String?)?.trim();

        places.add(
          IndiaPlace(
            name,
            "",
            PlaceKind.city,
            label: description == null || description.isEmpty
                ? "Place in India"
                : description[0].toUpperCase() + description.substring(1),
            lat: (p["lat"] as num?)?.toDouble(),
            lng: (p["lng"] as num?)?.toDouble(),
            wikidata: p["id"] as String?,
          ),
        );
      }

      return _suggested[q] = places;
    } catch (e) {
      debugPrint("FamousPlacesService.suggest: $e");
      return const [];
    }
  }

  // Two decimals is about a kilometre: plenty for "near you", and the
  // same spot asked twice is one answer.
  static String _coord(double v) => v.toStringAsFixed(2);

  static Future<FamousResult> _get(
    Map<String, String> query, {
    String? name,
  }) async {
    final key = jsonEncode({
      for (final e in query.entries) e.key: e.value.toLowerCase(),
    });

    final kept = _kept[key];
    if (kept != null) return kept;

    final uri = Uri.parse(
      "${ApiConfig.baseUrl}/api/places/famous",
    ).replace(queryParameters: query);

    final http.Response response;

    try {
      response = await (client?.get(uri) ?? http.get(uri)).timeout(
        const Duration(seconds: 40),
      );
    } catch (e) {
      debugPrint("FamousPlacesService: $e");
      throw const FamousPlacesException(failedMessage);
    }

    Map? data;

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map) data = decoded;
    } catch (_) {}

    if (response.statusCode == 404) {
      throw FamousPlacesException(
        (data?["message"] as String?) ??
            "We couldn't find that place in India.",
        notFound: true,
      );
    }

    if (response.statusCode != 200 || data == null || data["success"] != true) {
      debugPrint(
        "FamousPlacesService: ${response.statusCode} ${data?["message"]}",
      );
      throw const FamousPlacesException(failedMessage);
    }

    final places = <FamousPlace>[];

    for (final p in (data["places"] as List? ?? const []).whereType<Map>()) {
      try {
        places.add(FamousPlace.fromJson(p.cast<String, dynamic>()));
      } catch (_) {
        // One malformed entry must not cost the whole list.
      }
    }

    // The backend sends no name when the place has no English label;
    // the words that were searched for stand in.
    final centre = data["place"];
    final result = FamousResult(
      places: places,
      place: centre is Map && centre["lat"] is num && centre["lng"] is num
          ? FamousCentre(
              name: (centre["name"] as String?) ?? name ?? query["q"] ?? "",
              lat: (centre["lat"] as num).toDouble(),
              lng: (centre["lng"] as num).toDouble(),
            )
          : null,
    );

    // An empty answer may be a hiccup on the server's side; asking again
    // later should really ask again.
    if (places.isNotEmpty) _kept[key] = result;

    return result;
  }

  @visibleForTesting
  static void forget() => _kept.clear();
}
