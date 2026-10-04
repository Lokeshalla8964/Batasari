import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';
import 'nearby_service.dart' show metresBetween;
import 'support_service.dart';

/// A risk the sharer marked on a place, so others are warned before
/// they go.
enum SecretRisk {
  deepWater("deep_water", "Deep water"),
  steep("steep", "Steep edges or a drop"),
  slippery("slippery", "Slippery rocks"),
  remote("remote", "Remote, little or no signal"),
  wildAnimals("wild_animals", "Wild animals around"),
  permission("permission", "Needs permission to enter");

  const SecretRisk(this.key, this.label);

  /// As stored in the database.
  final String key;
  final String label;

  static SecretRisk? fromKey(String key) {
    for (final r in values) {
      if (r.key == key) return r;
    }

    return null;
  }
}

/// A place a traveller shared - the kind locals know and no guide
/// lists. See supabase/v5_secret_places.sql.
class SecretPlace {
  final String id;
  final String name;
  final String about;
  final double lat;
  final double lng;
  final String photoUrl;
  final List<SecretRisk> risks;
  final String authorId;

  /// Their first name only.
  final String authorName;
  final DateTime createdAt;

  /// Hidden after three reports, until staff look. Only its sharer
  /// still sees it.
  final bool hidden;

  /// From whoever asked for the list; 0 when unknown.
  final int distanceM;

  const SecretPlace({
    required this.id,
    required this.name,
    required this.about,
    required this.lat,
    required this.lng,
    required this.photoUrl,
    required this.risks,
    required this.authorId,
    required this.authorName,
    required this.createdAt,
    this.hidden = false,
    this.distanceM = 0,
  });

  factory SecretPlace.fromJson(Map<String, dynamic> json, {int distanceM = 0}) {
    return SecretPlace(
      id: json["id"] as String,
      name: json["name"] as String,
      about: (json["about"] as String?) ?? "",
      lat: (json["lat"] as num).toDouble(),
      lng: (json["lng"] as num).toDouble(),
      photoUrl: json["photo_url"] as String,
      risks: [
        for (final r in (json["risks"] as List? ?? const []))
          ?SecretRisk.fromKey(r.toString()),
      ],
      authorId: json["author_id"] as String,
      authorName: (json["author_name"] as String?) ?? "Traveller",
      createdAt:
          DateTime.tryParse(json["created_at"] as String? ?? "") ??
          DateTime.now(),
      hidden: json["hidden"] == true,
      distanceM: distanceM,
    );
  }

  /// Shared by whoever is signed in. False with nobody signed in - or
  /// no sign-in service at all (offline at start-up, or in tests).
  bool get isMine {
    try {
      return AuthService.user?.id == authorId;
    } catch (_) {
      return false;
    }
  }

  String get distanceLabel => distanceM < 1000
      ? "$distanceM m"
      : "${(distanceM / 1000).toStringAsFixed(distanceM < 10000 ? 1 : 0)} km";

  static const _months = [
    "January",
    "February",
    "March",
    "April",
    "May",
    "June",
    "July",
    "August",
    "September",
    "October",
    "November",
    "December",
  ];

  /// "Shared by Ravi in October 2026" - the month, never the time: the
  /// place is where Ravi stood.
  String get sharedLabel =>
      "Shared by $authorName in ${_months[createdAt.month - 1]} ${createdAt.year}";
}

/// Why a share failed, in words to show.
class SecretPlaceException implements Exception {
  const SecretPlaceException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Secret places: sharing one, finding those nearby, reporting one.
class SecretPlaceService {
  SecretPlaceService._();

  static const String _table = "secret_places";
  static const String _bucket = "secret-places";

  static SupabaseClient get _client => Supabase.instance.client;

  static Future<bool>? _available;

  /// Whether the database has secret places yet - false until
  /// supabase/v5_secret_places.sql has been run, and then the tab stays
  /// out of sight rather than failing.
  static Future<bool> available() {
    return _available ??= () async {
      try {
        await _client.from(_table).select("id").limit(1);
        return true;
      } on PostgrestException catch (e) {
        final missing = e.code == "42P01" || e.code == "PGRST205";

        if (!missing) debugPrint("SecretPlaceService.available: ${e.message}");

        // Anything but "no such table" is a hiccup: show the tab, and
        // let its own load say what went wrong.
        return !missing;
      } catch (e) {
        debugPrint("SecretPlaceService.available: $e");
        _available = null;
        return true;
      }
    }();
  }

  @visibleForTesting
  static void forget() => _available = null;

  /// Places shared within [radiusKm] of [lat], [lng], nearest first.
  static Future<List<SecretPlace>> near({
    required double lat,
    required double lng,
    double radiusKm = 30,
  }) async {
    // A box first (the database can use its index), then the circle.
    final dLat = radiusKm / 111;
    final dLng = radiusKm / (111 * _cosDeg(lat));

    final rows = await _client
        .from(_table)
        .select()
        .gte("lat", lat - dLat)
        .lte("lat", lat + dLat)
        .gte("lng", lng - dLng)
        .lte("lng", lng + dLng)
        .order("created_at", ascending: false)
        .limit(200);

    final places = <SecretPlace>[];

    for (final row in rows) {
      try {
        final m = metresBetween(
          lat,
          lng,
          (row["lat"] as num).toDouble(),
          (row["lng"] as num).toDouble(),
        );

        if (m <= radiusKm * 1000) {
          places.add(SecretPlace.fromJson(row, distanceM: m));
        }
      } catch (_) {
        // One malformed row must not cost the list.
      }
    }

    places.sort((a, b) => a.distanceM.compareTo(b.distanceM));

    return places;
  }

  /// Kilometres per degree of longitude shrink away from the equator;
  /// never below a fifth, so the box stays sane anywhere in India.
  static double _cosDeg(double deg) =>
      math.max(0.2, math.cos(deg * math.pi / 180));

  static final RegExp _phone = RegExp(r"(\d[ -]?){10,}");
  static final RegExp _link = RegExp(
    r"(https?://|www\.|wa\.me|t\.me|\.(com|in|net|org|co|link|ly)\b)",
    caseSensitive: false,
  );

  /// What is wrong with a name and words before anything is uploaded -
  /// the database checks the same, this only says so sooner. Null when
  /// fine.
  static String? problemWith(String name, String about) {
    final n = name.trim();

    if (n.length < 3) return "Give the place a name of at least 3 letters.";
    if (n.length > 60) return "Keep the name under 60 letters.";
    if (about.trim().length > 400) {
      return "Keep the description under 400 letters.";
    }

    final text = "$n ${about.trim()}";

    if (_phone.hasMatch(text) || _link.hasMatch(text)) {
      return "Please leave out phone numbers and links.";
    }

    return null;
  }

  /// Shares a place: the photo first, then the place. Throws a
  /// [SecretPlaceException] saying what went wrong.
  static Future<SecretPlace> share({
    required String name,
    required String about,
    required List<SecretRisk> risks,
    required Uint8List photo,
    required String fileName,
    required double lat,
    required double lng,
  }) async {
    final uid = AuthService.user?.id;

    if (uid == null) {
      throw const SecretPlaceException("Sign in to share a place.");
    }

    final problem = problemWith(name, about);
    if (problem != null) throw SecretPlaceException(problem);

    final ext = fileName.contains(".")
        ? fileName.split(".").last.toLowerCase()
        : "jpg";
    final path = "$uid/${DateTime.now().millisecondsSinceEpoch}.$ext";

    try {
      await _client.storage
          .from(_bucket)
          .uploadBinary(
            path,
            photo,
            fileOptions: FileOptions(contentType: _contentTypeFor(ext)),
          );
    } catch (e) {
      debugPrint("SecretPlaceService.share upload: $e");
      throw const SecretPlaceException(
        "Couldn't upload the photo. Check your connection and try again.",
      );
    }

    try {
      final row = await _client
          .from(_table)
          .insert({
            "name": name.trim(),
            "about": about.trim(),
            "lat": lat,
            "lng": lng,
            "photo_url": _client.storage.from(_bucket).getPublicUrl(path),
            "risks": [for (final r in risks) r.key],
          })
          .select()
          .single();

      return SecretPlace.fromJson(row);
    } on PostgrestException catch (e) {
      await _removePhoto(path);

      // The database's own rules say plainly what's wrong ("You can
      // share up to 5 places a day").
      throw SecretPlaceException(
        e.code == "P0001" || e.code == "22023" || e.code == "42501"
            ? "${e.message}."
            : "Couldn't share the place. Try again.",
      );
    } catch (e) {
      await _removePhoto(path);
      debugPrint("SecretPlaceService.share: $e");
      throw const SecretPlaceException("Couldn't share the place. Try again.");
    }
  }

  static String _contentTypeFor(String ext) => switch (ext) {
    "png" => "image/png",
    "webp" => "image/webp",
    "heic" => "image/heic",
    _ => "image/jpeg",
  };

  static Future<void> _removePhoto(String path) async {
    try {
      await _client.storage.from(_bucket).remove([path]);
    } catch (_) {
      // A leftover file costs a little storage; nothing more.
    }
  }

  /// The reasons a place can be reported for, as the database knows
  /// them, with the words to show.
  static const Map<String, String> reportReasons = {
    "fake": "It isn't real",
    "unsafe": "It's dangerous",
    "private": "It's someone's home or private land",
    "offensive": "Offensive photo or words",
    "spam": "Advertising or a scam",
    "other": "Something else",
  };

  /// Reports a place: counted towards hiding it (three reports do), and
  /// sent to the Batasari team as a Safety ticket naming it. False if
  /// neither could be saved.
  static Future<bool> report(
    SecretPlace place,
    String reason,
    String note,
  ) async {
    var counted = false;

    try {
      await _client.from("secret_place_reports").insert({
        "place_id": place.id,
        "reason": reason,
      });
      counted = true;
    } on PostgrestException catch (e) {
      // Reported before by this person: still fine.
      counted = e.code == "23505";
    } catch (_) {}

    final ticket = await SupportService.raise(
      subject: "Secret place report",
      body:
          "${reportReasons[reason] ?? reason}"
          "${note.trim().isEmpty ? "" : "\n${note.trim()}"}\n\n"
          "Secret place id: ${place.id}\n"
          "Place: ${place.name}\n"
          "Shared by: ${place.authorName} (${place.authorId})\n"
          "Photo: ${place.photoUrl}\n"
          "Where: ${place.lat.toStringAsFixed(5)}, ${place.lng.toStringAsFixed(5)}",
      category: "Safety",
    );

    return counted || ticket != null;
  }

  /// Deletes one of your own places and its photo.
  static Future<bool> delete(SecretPlace place) async {
    if (!place.isMine) return false;

    try {
      await _client.from(_table).delete().eq("id", place.id);
    } catch (e) {
      debugPrint("SecretPlaceService.delete: $e");
      return false;
    }

    final marker = "/$_bucket/";
    final at = place.photoUrl.indexOf(marker);

    if (at != -1) {
      await _removePhoto(
        Uri.decodeComponent(place.photoUrl.substring(at + marker.length)),
      );
    }

    return true;
  }
}
