import '../services/user_location.dart';
import 'nearby_place_model.dart';

class Destination {
  final String name;

  /// Every category this destination genuinely belongs to.
  ///
  /// This was a single String, which is why Ananthagiri Hills - a
  /// cheap two-day trip with a trekking trail - only ever showed up
  /// under "Weekend Trips" while Budget, Adventure and Hidden Gems
  /// sat empty.
  final List<String> categories;

  /// Bundled asset used as the fallback cover.
  final String image;

  /// Photos for the details gallery. May be empty.
  final List<String> images;

  final String description;
  final String duration;
  final String distance;
  final String budget;
  final double rating;

  final List<NearbyPlace> nearbyPlaces;

  const Destination({
    required this.name,
    required this.categories,
    required this.image,
    required this.description,
    required this.duration,
    required this.distance,
    required this.budget,
    required this.rating,
    required this.nearbyPlaces,
    this.images = const [],
  });

  /// The bundled asset, falling back to a remote photo.
  ///
  /// The asset is preferred because it is an actual picture of this
  /// place, while the entries in [images] are generic stock travel
  /// photos. It also loads offline and cannot 404, so a tile never
  /// falls through to a placeholder icon just because a remote host
  /// dropped the request.
  String? get coverImage {
    if (image.isNotEmpty) return image;

    return images.isEmpty ? null : images.first;
  }

  /// Photos for the gallery, always including the cover.
  List<String> get galleryImages {
    return [if (image.isNotEmpty) image, ...images];
  }

  /// Furthest a destination can be and still be a weekend trip.
  static const int weekendTripMaxKm = 200;

  /// The number out of [distance] ("215 km" -> 215), or null when it
  /// cannot be read. Always from Hyderabad - [distance] is written that
  /// way; see [tripKm] for how far it is from the traveller.
  int? get distanceKm {
    final digits = RegExp(r"\d+").firstMatch(distance)?.group(0);

    return digits == null ? null : int.tryParse(digits);
  }

  /// Estimated road km from the traveller, once their location is
  /// known.
  int? get kmFromYou => UserLocation.roadKmToGuide(name);

  /// How far for rules like "a weekend trip": from the traveller when
  /// their location is known, else from Hyderabad as the guides record.
  int? get tripKm => kmFromYou ?? distanceKm;

  /// "120 km from you", or null when the traveller's location is
  /// unknown - a distance from Hyderabad is no use to someone in Mumbai.
  String? get fromYouLabel {
    final km = kmFromYou;

    if (km == null) return null;

    return km < 10 ? "Under 10 km from you" : "$km km from you";
  }

  bool isInCategory(String category) {
    final target = category.trim().toLowerCase();

    if (!categories.any((c) => c.trim().toLowerCase() == target)) {
      return false;
    }

    // Weekend Trips carries a distance rule none of the other
    // categories do: past weekendTripMaxKm there is no getting there
    // and back over a weekend, so the tag alone is not enough. Araku
    // at 620 km was listed as one purely because the data said so.
    if (target == "weekend trips") {
      final km = tripKm;

      return km != null && km <= weekendTripMaxKm;
    }

    return true;
  }

  /// Whether this destination matches a free-text search.
  ///
  /// Also searches nearby place names, so "caves" finds Araku Valley
  /// through Borra Caves.
  bool matchesQuery(String query) {
    final q = query.trim().toLowerCase();

    if (q.isEmpty) return true;

    if (name.toLowerCase().contains(q)) return true;
    if (description.toLowerCase().contains(q)) return true;
    if (budget.toLowerCase().contains(q)) return true;

    if (categories.any((c) => c.toLowerCase().contains(q))) return true;

    return nearbyPlaces.any(
      (p) =>
          p.name.toLowerCase().contains(q) || p.type.toLowerCase().contains(q),
    );
  }
}
