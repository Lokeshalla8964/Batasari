import 'dart:math' as math;

import 'india_places.dart';

/// Rough positions of places people plan trips between, so Plan a trip
/// can estimate a road distance for routes the guides don't record.
///
/// Before this, bus and car estimates existed only from Hyderabad to the
/// twelve guide destinations; a trip from Vijayawada, or to Goa, showed
/// "No estimate" for both. Two decimal places (about a kilometre) is
/// plenty: the straight line is multiplied by [roadFactor] and the
/// result is always labelled an estimate. Keys are lower case and match
/// the names in india_places.dart; [placeAliases] maps other spellings.
const Map<String, (double, double)> placeCoordinates = {
  // Telangana
  "hyderabad": (17.39, 78.49),
  "secunderabad": (17.44, 78.50),
  "hyderabad old city": (17.36, 78.47),
  "warangal": (17.97, 79.59),
  "karimnagar": (18.44, 79.13),
  "nizamabad": (18.67, 78.09),
  "khammam": (17.25, 80.15),
  "nalgonda": (17.05, 79.27),
  "mahbubnagar": (16.74, 78.00),
  "adilabad": (19.67, 78.53),
  "siddipet": (18.10, 78.85),
  "vikarabad": (17.34, 77.90),
  "ananthagiri hills": (17.31, 77.86),
  "bhadrachalam": (17.67, 80.89),
  "yadagirigutta": (17.59, 78.95),
  "vemulawada": (18.47, 78.87),
  "basara": (18.88, 77.95),
  "bhongir": (17.51, 78.89),
  "ramappa temple": (18.26, 79.94),
  "nagarjuna sagar": (16.57, 79.31),
  "kuntala waterfall": (19.39, 78.47),
  "pakhal lake": (17.95, 80.00),
  "pochampally": (17.35, 78.82),

  // Andhra Pradesh
  "vijayawada": (16.51, 80.65),
  "visakhapatnam": (17.69, 83.22),
  "guntur": (16.31, 80.44),
  "nellore": (14.44, 79.99),
  "kurnool": (15.83, 78.04),
  "tirupati": (13.63, 79.42),
  "tirumala": (13.68, 79.35),
  "kakinada": (16.99, 82.25),
  "rajahmundry": (17.00, 81.80),
  "anantapur": (14.68, 77.60),
  "kadapa": (14.47, 78.82),
  "ongole": (15.51, 80.05),
  "srikakulam": (18.30, 83.90),
  "araku valley": (18.33, 82.87),
  "lambasingi": (17.81, 82.51),
  "horsley hills": (13.66, 78.40),
  "srisailam": (16.07, 78.87),
  "srikalahasti": (13.75, 79.70),
  "mantralayam": (15.94, 77.43),
  "ahobilam": (15.13, 78.73),
  "annavaram": (17.28, 82.40),
  "simhachalam": (17.77, 83.25),
  "puttaparthi": (14.17, 77.81),
  "gandikota": (14.81, 78.29),
  "lepakshi": (13.80, 77.61),
  "belum caves": (15.10, 78.11),
  "borra caves": (18.28, 83.04),
  "rushikonda beach": (17.78, 83.38),
  "yarada beach": (17.66, 83.27),
  "suryalanka beach": (15.85, 80.53),

  // Karnataka
  "bengaluru": (12.97, 77.59),
  "mysuru": (12.30, 76.64),
  "mangaluru": (12.91, 74.86),
  "hubballi": (15.36, 75.12),
  "belagavi": (15.85, 74.50),
  "kalaburagi": (17.33, 76.83),
  "bidar": (17.91, 77.52),
  "udupi": (13.34, 74.75),
  "coorg": (12.42, 75.74),
  "chikmagalur": (13.32, 75.77),
  "sakleshpur": (12.94, 75.78),
  "hampi": (15.34, 76.46),
  "badami": (15.92, 75.68),
  "gokarna": (14.55, 74.32),
  "murudeshwar": (14.09, 74.48),
  "dharmasthala": (12.95, 75.38),
  "nandi hills": (13.37, 77.68),
  "jog falls": (14.23, 74.81),
  "dandeli": (15.27, 74.62),

  // Tamil Nadu and Puducherry
  "chennai": (13.08, 80.27),
  "coimbatore": (11.02, 76.96),
  "madurai": (9.93, 78.12),
  "tiruchirappalli": (10.79, 78.70),
  "salem": (11.66, 78.15),
  "vellore": (12.92, 79.13),
  "thanjavur": (10.79, 79.14),
  "kanchipuram": (12.83, 79.70),
  "ooty": (11.41, 76.70),
  "kodaikanal": (10.24, 77.49),
  "coonoor": (11.35, 76.80),
  "yercaud": (11.78, 78.21),
  "yelagiri": (12.58, 78.64),
  "mahabalipuram": (12.62, 80.19),
  "rameswaram": (9.29, 79.31),
  "kanyakumari": (8.08, 77.54),
  "tiruvannamalai": (12.23, 79.07),
  "palani": (10.45, 77.52),
  "velankanni": (10.68, 79.85),
  "hogenakkal falls": (12.12, 77.78),
  "puducherry": (11.94, 79.81),

  // Kerala
  "kochi": (9.93, 76.27),
  "thiruvananthapuram": (8.52, 76.94),
  "kozhikode": (11.26, 75.78),
  "thrissur": (10.53, 76.21),
  "munnar": (10.09, 77.06),
  "wayanad": (11.61, 76.08),
  "thekkady": (9.60, 77.16),
  "alleppey": (9.50, 76.34),
  "varkala": (8.73, 76.72),
  "kovalam": (8.40, 76.98),
  "guruvayur": (10.59, 76.04),

  // Maharashtra and Goa
  "mumbai": (19.08, 72.88),
  "pune": (18.52, 73.86),
  "nagpur": (21.15, 79.09),
  "nashik": (20.00, 73.79),
  "aurangabad": (19.88, 75.34),
  "kolhapur": (16.70, 74.24),
  "lonavala": (18.75, 73.41),
  "mahabaleshwar": (17.92, 73.66),
  "shirdi": (19.77, 74.48),
  "ajanta caves": (20.55, 75.70),
  "ellora caves": (20.03, 75.18),
  "goa": (15.49, 73.83),
  "panaji": (15.49, 73.83),
  "calangute": (15.54, 73.76),
  "palolem": (15.01, 74.02),

  // Further away
  "delhi": (28.61, 77.21),
  "agra": (27.18, 78.01),
  "jaipur": (26.91, 75.79),
  "udaipur": (24.59, 73.71),
  "varanasi": (25.32, 82.97),
  "rishikesh": (30.09, 78.27),
  "haridwar": (29.95, 78.16),
  "manali": (32.24, 77.19),
  "shimla": (31.10, 77.17),
  "chandigarh": (30.73, 76.78),
  "amritsar": (31.63, 74.87),
  "lucknow": (26.85, 80.95),
  "kolkata": (22.57, 88.36),
  "darjeeling": (27.04, 88.26),
  "gangtok": (27.33, 88.61),
  "guwahati": (26.14, 91.74),
  "bhubaneswar": (20.30, 85.82),
  "puri": (19.81, 85.83),
  "raipur": (21.25, 81.63),
  "bhopal": (23.26, 77.41),
  "indore": (22.72, 75.86),
  "ahmedabad": (23.02, 72.57),
  "srinagar": (34.08, 74.80),
  "leh": (34.15, 77.58),
};

/// Other names people type for the same place.
const Map<String, String> placeAliases = {
  "bangalore": "bengaluru",
  "mysore": "mysuru",
  "mangalore": "mangaluru",
  "hubli": "hubballi",
  "belgaum": "belagavi",
  "gulbarga": "kalaburagi",
  "vizag": "visakhapatnam",
  "vishakapatnam": "visakhapatnam",
  "vishakhapatnam": "visakhapatnam",
  "rajamahendravaram": "rajahmundry",
  "cuddapah": "kadapa",
  "madras": "chennai",
  "trichy": "tiruchirappalli",
  "pondicherry": "puducherry",
  "pondy": "puducherry",
  "ootacamund": "ooty",
  "udhagamandalam": "ooty",
  "cochin": "kochi",
  "trivandrum": "thiruvananthapuram",
  "calicut": "kozhikode",
  "alappuzha": "alleppey",
  "madikeri": "coorg",
  "kodagu": "coorg",
  "bombay": "mumbai",
  "new delhi": "delhi",
  "calcutta": "kolkata",
  "kuntala": "kuntala waterfall",
  "araku": "araku valley",
  "mahabubnagar": "mahbubnagar",
  "charminar": "hyderabad old city",
  "old city": "hyderabad old city",
};

/// Roads wind: across South India they run about a quarter longer than
/// the straight line (Hyderabad-Chennai 516 km straight, ~630 by road).
const double roadFactor = 1.25;

/// "Tirupati, Andhra Pradesh" -> "tirupati"; aliases resolved.
String placeKey(String name) {
  final base = name
      .split(",")
      .first
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r"\s+"), " ");

  return placeAliases[base] ?? base;
}

/// Estimated road distance in km between two places with known
/// positions, rounded to 10 km - or null when either is unknown.
int? roadKmFromCoordinates(String from, String to) {
  final a = _positionOf(from);
  final b = _positionOf(to);

  if (a == null || b == null) return null;

  return roadKmFromPoints(a, b);
}

/// A place's position: from the list above, else from the search index
/// - so a trip to any of the 4,000 places search offers (Rajgir,
/// Ratnagiri) gets an estimate, not only the hand-picked ones.
(double, double)? _positionOf(String name) {
  final known = placeCoordinates[placeKey(name)];
  if (known != null) return known;

  final place = IndiaPlaceIndex.named(name.split(",").first);
  final lat = place?.lat;
  final lng = place?.lng;

  return lat == null || lng == null ? null : (lat, lng);
}

/// Estimated road distance in km between two positions, rounded to
/// 10 km.
int roadKmFromPoints((double, double) a, (double, double) b) {
  final km = _haversineKm(a, b) * roadFactor;

  return (km / 10).round() * 10;
}

/// Keys of the places that are cities - somewhere a trip can start
/// from, with a station or a bus stand.
final Set<String> _cityKeys = {
  for (final p in indiaPlaces)
    if (p.kind == PlaceKind.city) placeKey(p.name),
};

/// The known place nearest to a position, as a display name ("Mumbai"),
/// when one is within [maxKm] in a straight line - so a sight with no
/// station of its own can be planned as a trip to its town. With
/// [citiesOnly], sights and hill stations are passed over.
String? nearestKnownPlace(
  double lat,
  double lng, {
  double maxKm = 80,
  bool citiesOnly = false,
}) {
  String? best;
  var bestKm = maxKm;

  for (final entry in placeCoordinates.entries) {
    if (citiesOnly && !_cityKeys.contains(entry.key)) continue;

    final km = _haversineKm((lat, lng), entry.value);

    if (km <= bestKm) {
      best = entry.key;
      bestKm = km;
    }
  }

  return best == null ? null : _titleCase(best);
}

String _titleCase(String key) => key
    .split(" ")
    .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
    .join(" ");

double _haversineKm((double, double) a, (double, double) b) {
  const earthKm = 6371.0;
  double rad(double d) => d * math.pi / 180;

  final dLat = rad(b.$1 - a.$1);
  final dLng = rad(b.$2 - a.$2);

  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.$1)) *
          math.cos(rad(b.$1)) *
          math.pow(math.sin(dLng / 2), 2);

  return 2 * earthKm * math.asin(math.sqrt(h));
}
