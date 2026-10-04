import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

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

  /// For sights from Wikidata: what it is in a line, a photo and the
  /// photo's page (author and licence), and its Wikipedia article.
  final String? description;
  final String? image;
  final String? imagePage;
  final String? wikipedia;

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
    this.description,
    this.image,
    this.imagePage,
    this.wikipedia,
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

  /// The same place, measured from [lat], [lng].
  LivePlace measuredFrom(double lat, double lng) {
    return LivePlace(
      id: id,
      name: name,
      kind: kind,
      lat: this.lat,
      lng: this.lng,
      distanceM: metresBetween(lat, lng, this.lat, this.lng),
      notable: notable,
      openingHours: openingHours,
      phone: phone,
      website: website,
      description: description,
      image: image,
      imagePage: imagePage,
      wikipedia: wikipedia,
    );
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
      description: json["description"] as String?,
      image: json["image"] as String?,
      imagePage: json["imagePage"] as String?,
      wikipedia: json["wikipedia"] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    "id": id,
    "name": name,
    "kind": kind,
    "lat": lat,
    "lng": lng,
    "distanceM": distanceM,
    "notable": notable,
    if (openingHours != null) "openingHours": openingHours,
    if (phone != null) "phone": phone,
    if (website != null) "website": website,
    if (description != null) "description": description,
    if (image != null) "image": image,
    if (imagePage != null) "imagePage": imagePage,
    if (wikipedia != null) "wikipedia": wikipedia,
  };
}

class NearbyResult {
  final List<LivePlace> places;
  final String attribution;

  /// When the list was fetched - now, or earlier for one kept on the
  /// phone.
  final DateTime fetchedAt;

  const NearbyResult({
    required this.places,
    required this.attribution,
    required this.fetchedAt,
  });
}

/// Straight-line metres between two points.
int metresBetween(double lat1, double lng1, double lat2, double lng2) {
  double rad(double d) => d * math.pi / 180;

  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(dLng / 2), 2);

  return (2 * 6371000 * math.asin(math.sqrt(a))).round();
}

/// A list fetched around a point, kept for showing again at once.
class _Kept {
  _Kept({
    required this.category,
    required this.lat,
    required this.lng,
    required this.at,
    required this.attribution,
    required this.places,
  });

  final String category;
  final double lat;
  final double lng;
  final DateTime at;
  final String attribution;
  final List<LivePlace> places;

  factory _Kept.fromJson(Map<String, dynamic> json) {
    return _Kept(
      category: json["category"] as String,
      lat: (json["lat"] as num).toDouble(),
      lng: (json["lng"] as num).toDouble(),
      at: DateTime.fromMillisecondsSinceEpoch((json["at"] as num).toInt()),
      attribution: json["attribution"] as String,
      places: [
        for (final p in (json["places"] as List).whereType<Map>())
          LivePlace.fromJson(p.cast<String, dynamic>()),
      ],
    );
  }

  Map<String, dynamic> toJson() => {
    "category": category,
    "lat": lat,
    "lng": lng,
    "at": at.millisecondsSinceEpoch,
    "attribution": attribution,
    "places": [for (final p in places) p.toJson()],
  };
}

/// Live nearby places. See backend/nearby.js.
///
/// Every list is kept on the phone, so Near you opens on the last list
/// for where the traveller is - at once, with no spinner - while a
/// fresh one is fetched behind it. Home fetches Sights ahead of time
/// once it knows where they are, and opening Near you fetches the other
/// three tabs in the background, so switching tabs is instant too.
/// Before this, every open and every tab waited on the network: a
/// location fix (up to 20 seconds) and then a server in the US.
class NearbyService {
  const NearbyService._();

  /// A kept list answers for anywhere this close to where it was
  /// fetched. Every distance is measured again from where the traveller
  /// is, so only which places are listed is approximate.
  static const int _sameAreaM = 1500;

  /// Kept lists younger than this are not fetched again.
  static const Duration fresh = Duration(hours: 6);

  /// Older than this, a kept list is not shown at all.
  static const Duration _expires = Duration(days: 14);

  /// Sights with the small places locals know added - "See all places
  /// around here". Kept as a list of its own.
  static const String allSights = "sights+all";

  static const int _keepAtMost = 16;
  static const String _prefsKey = "nearby_lists_v1";

  /// Replaced in tests.
  @visibleForTesting
  static http.Client? client;

  static final List<_Kept> _kept = [];
  static final Map<String, Future<NearbyResult?>> _inFlight = {};
  static Future<void>? _restoring;

  /// Reads the lists kept from earlier sessions. Called at start-up;
  /// safe to call again.
  static Future<void> restore() {
    return _restoring ??= () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString(_prefsKey);

        if (raw == null) return;

        for (final e in (jsonDecode(raw) as List).whereType<Map>()) {
          try {
            final kept = _Kept.fromJson(e.cast<String, dynamic>());

            if (DateTime.now().difference(kept.at) < _expires) {
              _kept.add(kept);
            }
          } catch (_) {
            // One unreadable list must not cost the others.
          }
        }
      } catch (e) {
        debugPrint("NearbyService.restore: $e");
      }
    }();
  }

  static Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      await prefs.setString(
        _prefsKey,
        jsonEncode([
          for (final k in _kept)
            if (k.places.isNotEmpty) k.toJson(),
        ]),
      );
    } catch (e) {
      debugPrint("NearbyService._save: $e");
    }
  }

  /// The kept list of [category] for around [lat], [lng], measured
  /// from there - or null. Synchronous, so a screen can show it on its
  /// first frame.
  static NearbyResult? peek({
    required double lat,
    required double lng,
    required String category,
  }) {
    final kept = _closest(lat, lng, category);

    return kept == null ? null : _present(kept, lat, lng);
  }

  static _Kept? _closest(double lat, double lng, String category) {
    _Kept? best;
    var bestM = _sameAreaM + 1;

    for (final k in _kept) {
      if (k.category != category) continue;
      if (DateTime.now().difference(k.at) >= _expires) continue;

      final m = metresBetween(lat, lng, k.lat, k.lng);

      // The nearer list wins; a newer one breaks a tie.
      if (m < bestM || (m == bestM && best != null && k.at.isAfter(best.at))) {
        best = k;
        bestM = m;
      }
    }

    return best;
  }

  /// A kept list as the traveller at [lat], [lng] sees it: distances
  /// from them, and nearest first where nearness is the point.
  static NearbyResult _present(_Kept kept, double lat, double lng) {
    final places = [for (final p in kept.places) p.measuredFrom(lat, lng)];

    switch (kept.category) {
      // In an emergency the nearest help comes first, famous or not.
      case "emergency":
        places.sort((a, b) => a.distanceM.compareTo(b.distanceM));

      // Sights arrive ranked by the server - well known and close
      // first, the small places after - and keep that order.
      case "sights":
      case allSights:
        break;

      default:
        places.sort(
          (a, b) => a.notable != b.notable
              ? (a.notable ? -1 : 1)
              : a.distanceM.compareTo(b.distanceM),
        );
    }

    return NearbyResult(
      places: places,
      attribution: kept.attribution,
      fetchedAt: kept.at,
    );
  }

  /// Whether a kept list for here is recent enough not to fetch again.
  static bool isFresh({
    required double lat,
    required double lng,
    required String category,
  }) {
    final kept = _closest(lat, lng, category);

    return kept != null && DateTime.now().difference(kept.at) < fresh;
  }

  /// Fetches the list for [category] around [lat], [lng] and keeps it.
  ///
  /// Null when the lookup failed - distinct from an empty list, which
  /// is a real answer ("nothing mapped here"). Two calls for the same
  /// list at once share one request.
  static Future<NearbyResult?> fetch({
    required double lat,
    required double lng,
    required String category,
  }) {
    // About 100 m: as precise as a list of places a few kilometres
    // around needs, and the same spot asked twice is one request.
    final key = "$category:${lat.toStringAsFixed(3)}:${lng.toStringAsFixed(3)}";

    // A block, not "=> _inFlight.remove(key)": that returns this very
    // future, and whenComplete would wait on it - forever.
    return _inFlight[key] ??= _fetch(lat, lng, category).whenComplete(() {
      _inFlight.remove(key);
    });
  }

  static Future<NearbyResult?> _fetch(
    double lat,
    double lng,
    String category,
  ) async {
    final uri = Uri.parse("${ApiConfig.baseUrl}/api/nearby").replace(
      queryParameters: {
        "lat": lat.toStringAsFixed(3),
        "lng": lng.toStringAsFixed(3),
        "category": category == allSights ? "sights" : category,
        if (category == allSights) "more": "1",
      },
    );

    try {
      final response = await (client?.get(uri) ?? http.get(uri)).timeout(
        const Duration(seconds: 35),
      );

      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body);

      if (data is! Map || data["success"] != true) return null;

      final places = <LivePlace>[];

      for (final p in (data["places"] as List? ?? const []).whereType<Map>()) {
        try {
          places.add(LivePlace.fromJson(p.cast<String, dynamic>()));
        } catch (_) {
          // One malformed entry must not cost the whole list.
        }
      }

      final kept = _Kept(
        category: category,
        lat: lat,
        lng: lng,
        at: DateTime.now(),
        attribution:
            (data["attribution"] as String?) ?? "© OpenStreetMap contributors",
        places: places,
      );

      // "See all" without the map's small places (the map server was too
      // busy): shown, but not kept, so the next look asks again.
      if (data["partial"] == true) return _present(kept, lat, lng);

      // An empty answer is kept for this session only: it may be a
      // hiccup on the server's side, and the next session should ask
      // again rather than show "nothing here" for two weeks.
      _kept.removeWhere(
        (k) =>
            k.category == category &&
            metresBetween(lat, lng, k.lat, k.lng) < _sameAreaM,
      );
      _kept.add(kept);

      while (_kept.length > _keepAtMost) {
        _kept.sort((a, b) => a.at.compareTo(b.at));
        _kept.removeAt(0);
      }

      if (places.isNotEmpty) unawaited(_save());

      return _present(kept, lat, lng);
    } catch (e) {
      debugPrint("NearbyService.fetch: $e");
      return null;
    }
  }

  /// Fetches [categories] around [lat], [lng] one after another, in the
  /// background, skipping any with a fresh kept list - so they are
  /// there the moment Near you or a tab is opened. One at a time, to go
  /// easy on the free map servers behind the backend.
  static Future<void> prefetch({
    required double lat,
    required double lng,
    List<String> categories = const ["sights", "food", "stays", "emergency"],
  }) async {
    await restore();

    for (final category in categories) {
      if (isFresh(lat: lat, lng: lng, category: category)) continue;

      await fetch(lat: lat, lng: lng, category: category);
    }
  }

  @visibleForTesting
  static void forget() {
    _kept.clear();
    _inFlight.clear();
    _restoring = null;
  }
}
