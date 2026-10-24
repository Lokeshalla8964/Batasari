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

  /// The place's own website. On Fun places the server keeps it only if
  /// it opens (backend/nearby.js, keepWorkingLinks).
  final String? website;

  /// The place's own WhatsApp number, digits with the country code -
  /// only from a WhatsApp tag on the map, never guessed from a phone.
  final String? whatsapp;

  /// Its official booking page, and who runs it ("HMDA"), from the
  /// server's checked list (backend/official-booking.js) - never from the
  /// map.
  final String? booking;
  final String? bookingBy;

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
    this.whatsapp,
    this.booking,
    this.bookingBy,
    this.description,
    this.image,
    this.imagePage,
    this.wikipedia,
  });

  String get distanceLabel => distanceM < 1000
      ? "$distanceM m"
      : "${(distanceM / 1000).toStringAsFixed(distanceM < 10000 ? 1 : 0)} km";

  /// wa.me opens a chat with the place in WhatsApp, on a phone or the web.
  String? get whatsappLink =>
      whatsapp == null ? null : "https://wa.me/$whatsapp";

  /// What the website button says: many small places' "website" is their
  /// Instagram or Facebook page.
  String get websiteLabel {
    final host = Uri.tryParse(website ?? "")?.host.toLowerCase() ?? "";

    if (host.contains("instagram.com")) return "Instagram";
    if (host.contains("facebook.com")) return "Facebook";

    return "Website";
  }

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
      whatsapp: whatsapp,
      booking: booking,
      bookingBy: bookingBy,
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
      whatsapp: json["whatsapp"] as String?,
      booking: json["booking"] as String?,
      bookingBy: json["bookingBy"] as String?,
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
    if (whatsapp != null) "whatsapp": whatsapp,
    if (booking != null) "booking": booking,
    if (bookingBy != null) "bookingBy": bookingBy,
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

  /// "See all" without the small places: the map server was too busy.
  final bool partial;

  const NearbyResult({
    required this.places,
    required this.attribution,
    required this.fetchedAt,
    this.partial = false,
  });
}

/// Straight-line metres between two points.
int metresBetween(double lat1, double lng1, double lat2, double lng2) {
  double rad(double d) => d * math.pi / 180;

  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.pow(math.sin(dLng / 2), 2);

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
  static NearbyResult _present(
    _Kept kept,
    double lat,
    double lng, {
    bool partial = false,
  }) {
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
      partial: partial,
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
    if (category == allSights) return _fetchAll(lat, lng);

    final uri = Uri.parse("${ApiConfig.baseUrl}/api/nearby").replace(
      queryParameters: {
        "lat": lat.toStringAsFixed(3),
        "lng": lng.toStringAsFixed(3),
        "category": category,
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
      if (data["partial"] == true) {
        return _present(kept, lat, lng, partial: true);
      }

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

  // ------------------------------------------------------------
  // SEE ALL PLACES AROUND HERE
  // ------------------------------------------------------------

  /// The public map servers, asked by this phone or browser itself.
  /// From the backend they answer "504, too busy" (its shared network
  /// address queues behind other apps' queries), while a traveller's own
  /// connection gets an answer in seconds. lz4 is one of the two
  /// machines behind overpass-api.de; the other is often the busy one.
  static const List<String> _mapServers = [
    "https://overpass-api.de/api/interpreter",
    "https://lz4.overpass-api.de/api/interpreter",
  ];

  /// The small places locals know - a viewpoint, a lake, a picnic spot,
  /// a garden, an old temple - within 5 km: points for most kinds,
  /// outlines only for parks, gardens and lakes, which keeps it quick.
  static String _smallPlacesQuery(double lat, double lng) {
    final around = "(around:5000,$lat,$lng)";

    return "[out:json][timeout:20];("
        'node["tourism"~"^(attraction|viewpoint|picnic_site|museum)\$"]$around;'
        'way["tourism"~"^(attraction|viewpoint)\$"]$around;'
        'node["natural"~"^(waterfall|peak|cave_entrance)\$"]["name"]$around;'
        'node["historic"]["name"]$around;'
        'way["leisure"~"^(park|garden|nature_reserve)\$"]["name"]$around;'
        'way["natural"="water"]["water"~"^(lake|reservoir)\$"]["name"]$around;'
        ");out center tags 150;";
  }

  /// Names that say what a place is, not which: a list of eight
  /// "Temple"s tells a traveller nothing.
  static const Set<String> _genericNames = {
    "masjid",
    "mandir",
    "temple",
    "church",
    "mosque",
    "dargah",
    "gurudwara",
    "park",
    "garden",
    "lake",
    "view point",
    "viewpoint",
    "picnic spot",
    "statue",
    "memorial",
    "pond",
    "tank",
  };

  static const Map<String, String> _kinds = {
    "viewpoint": "Viewpoint",
    "museum": "Museum",
    "attraction": "Attraction",
    "picnic_site": "Picnic spot",
    "waterfall": "Waterfall",
    "peak": "Hilltop",
    "cave_entrance": "Cave",
    "park": "Park",
    "garden": "Garden",
    "nature_reserve": "Nature reserve",
    "water": "Lake",
    "monument": "Monument",
    "fort": "Fort",
    "castle": "Fort",
    "memorial": "Memorial",
    "archaeological_site": "Heritage site",
    "ruins": "Ruins",
    "palace": "Palace",
    "temple": "Temple",
    "wayside_shrine": "Shrine",
    "tomb": "Tomb",
    "city_gate": "Old gate",
  };

  /// The map's answer as places, nearest first - the same rules the
  /// backend uses (backend/nearby.js shape()).
  @visibleForTesting
  static List<LivePlace> shapeMapPlaces(List elements, double lat, double lng) {
    final byName = <String, LivePlace>{};

    for (final el in elements.whereType<Map>()) {
      final tags = (el["tags"] as Map?)?.cast<String, dynamic>() ?? const {};
      final name = ((tags["name:en"] ?? tags["name"]) as String? ?? "").trim();

      if (name.length < 3 || _genericNames.contains(name.toLowerCase())) {
        continue;
      }

      final center = el["center"] as Map?;
      final pLat = (el["lat"] ?? center?["lat"]) as num?;
      final pLng = (el["lon"] ?? center?["lon"]) as num?;

      if (pLat == null || pLng == null) continue;

      final key =
          tags["tourism"] ??
          tags["historic"] ??
          tags["natural"] ??
          tags["leisure"];
      final kind =
          _kinds[key] ?? (tags["historic"] != null ? "Heritage site" : "Place");

      final place = LivePlace(
        id: "${el["type"]}/${el["id"]}",
        name: name,
        kind: kind,
        lat: pLat.toDouble(),
        lng: pLng.toDouble(),
        distanceM: metresBetween(lat, lng, pLat.toDouble(), pLng.toDouble()),
        notable: tags["wikidata"] != null || tags["wikipedia"] != null,
        openingHours: tags["opening_hours"] as String?,
        phone: (tags["phone"] ?? tags["contact:phone"]) as String?,
        website: (tags["website"] ?? tags["contact:website"]) as String?,
      );

      // The same place mapped twice - a point and its outline: the
      // nearer one stays.
      final old = byName[name.toLowerCase()];
      if (old == null || place.distanceM < old.distanceM) {
        byName[name.toLowerCase()] = place;
      }
    }

    return byName.values.toList()
      ..sort((a, b) => a.distanceM.compareTo(b.distanceM));
  }

  /// One map server's answer, or null.
  static Future<List<LivePlace>?> _askMap(
    String server,
    String query,
    double lat,
    double lng,
  ) async {
    try {
      final response = await (client ?? http.Client())
          .post(
            Uri.parse(server),
            headers: {
              "Content-Type": "application/x-www-form-urlencoded",
              // A browser sends its own; the map servers turn away
              // requests that don't say who is asking.
              if (!kIsWeb)
                "User-Agent": "Batasari/1.0 (support@batasariapp.com)",
            },
            body: "data=${Uri.encodeQueryComponent(query)}",
          )
          .timeout(const Duration(seconds: 25));

      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body);
      final elements = data is Map ? data["elements"] : null;

      // An overrun comes back as 200 with no places and a remark.
      if (elements is! List || (elements.isEmpty && data["remark"] != null)) {
        return null;
      }

      return shapeMapPlaces(elements, lat, lng);
    } catch (e) {
      debugPrint("NearbyService._askMap $server: $e");
      return null;
    }
  }

  /// Both map servers at once; the first real answer wins.
  static Future<List<LivePlace>?> _smallPlaces(double lat, double lng) {
    final query = _smallPlacesQuery(lat, lng);
    final done = Completer<List<LivePlace>?>();
    var waiting = _mapServers.length;

    for (final server in _mapServers) {
      _askMap(server, query, lat, lng).then((places) {
        waiting--;
        if (done.isCompleted) return;
        if (places != null) {
          done.complete(places);
        } else if (waiting == 0) {
          done.complete(null);
        }
      });
    }

    return done.future;
  }

  /// "See all places around here": the backend's Sights (the well
  /// known, with photos), then every smaller place the map knows within
  /// 5 km. When the map can't be reached the well known come back on
  /// their own, marked partial and not kept.
  static Future<NearbyResult?> _fetchAll(double lat, double lng) async {
    final famous =
        peek(lat: lat, lng: lng, category: "sights") ??
        await fetch(lat: lat, lng: lng, category: "sights");
    final small = await _smallPlaces(lat, lng);

    if (small == null) {
      if (famous == null) return null;

      return NearbyResult(
        places: famous.places,
        attribution: famous.attribution,
        fetchedAt: DateTime.now(),
        partial: true,
      );
    }

    final listed = {
      for (final p in famous?.places ?? const <LivePlace>[])
        p.name.toLowerCase(),
    };

    final kept = _Kept(
      category: allSights,
      lat: lat,
      lng: lng,
      at: DateTime.now(),
      attribution: "Places: Wikidata and © OpenStreetMap contributors",
      places: [
        ...?famous?.places,
        for (final p in small)
          if (!listed.contains(p.name.toLowerCase())) p,
      ].take(150).toList(),
    );

    _kept.removeWhere(
      (k) =>
          k.category == allSights &&
          metresBetween(lat, lng, k.lat, k.lng) < _sameAreaM,
    );
    _kept.add(kept);
    unawaited(_save());

    return _present(kept, lat, lng);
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
