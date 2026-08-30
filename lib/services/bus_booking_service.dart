// Builds a real, working "book on AbhiBus" link for bus search results.
//
// Interim approach for the first release. Bus fares/schedules in this app
// are demo data (see backend server.js) - there is no booking-partner API
// to call for live inventory, because every Indian bus booking API
// (TripJack, TBO, eTravos) is gated behind travel-business registration.
// Real in-app bus booking is planned once that exists; until then this at
// least makes the "Book" action genuine rather than a dead end - it deep
// links into AbhiBus's own search results for the same route and date,
// wrapped in an INRDeals affiliate link so a completed booking still earns
// commission.
//
// City IDs below are AbhiBus-internal and undocumented - each was found by
// manually searching that city on abhibus.com and reading the ID out of the
// resulting URL. Only the 4 cities actually verified this way are listed;
// a route touching any other city returns null rather than guessing an ID,
// so the button simply does not appear for it.
//
// Aliases mirror backend/providers/locationCodes.js so the same city names
// this app already collects (including the ", Telangana"/", Andhra
// Pradesh" suffixed forms) resolve the same way on both sides.

class _AbhiBusCity {
  final List<String> aliases;
  final String displayName; // Exact spelling AbhiBus's own URL uses.
  final String id;

  const _AbhiBusCity({
    required this.aliases,
    required this.displayName,
    required this.id,
  });
}

const List<_AbhiBusCity> _cities = [
  _AbhiBusCity(
    aliases: [
      "hyderabad",
      "hyderabad, telangana",
      "hyd",
      "secunderabad",
      "hitech city",
      "gachibowli",
    ],
    displayName: "Hyderabad",
    id: "3",
  ),
  _AbhiBusCity(
    aliases: ["tirupati", "tirumala", "tirupati, andhra pradesh"],
    displayName: "Tirupati",
    id: "12",
  ),
  // Araku Valley has no bus station of its own - nearest AbhiBus hub is
  // Visakhapatnam, same "nearest city" fallback locationCodes.js uses for
  // train/flight codes.
  _AbhiBusCity(
    aliases: ["araku", "araku valley", "araku valley, andhra pradesh"],
    displayName: "Visakhapatnam",
    id: "58",
  ),
  // Same idea for Ananthagiri Hills - nearest hub is Vikarabad.
  _AbhiBusCity(
    aliases: [
      "ananthagiri hills",
      "ananthagiri",
      "ananthagiri hills, telangana",
    ],
    displayName: "Vikarabad",
    id: "8707",
  ),
];

class BusBookingService {
  // INRDeals affiliate id, confirmed working against a real AbhiBus
  // search-results redirect.
  static const String _affiliateId = "lok479068334";

  static String _normalize(String raw) {
    return raw.trim().toLowerCase().replaceAll(RegExp(r"\s+"), " ");
  }

  static _AbhiBusCity? _resolve(String cityName) {
    final normalized = _normalize(cityName);

    if (normalized.isEmpty) return null;

    for (final city in _cities) {
      final matches = city.aliases.any(
        (alias) => normalized == alias || normalized.startsWith(alias),
      );

      if (matches) return city;
    }

    return null;
  }

  static String _formatDate(DateTime date) {
    final month = date.month.toString().padLeft(2, "0");
    final day = date.day.toString().padLeft(2, "0");

    return "${date.year}-$month-$day";
  }

  /// Returns a real, working AbhiBus search-results link for [fromCity] ->
  /// [destination] on [departureDate], wrapped in an INRDeals affiliate
  /// tracking link. Returns null when either city isn't one of the 4 with
  /// a verified AbhiBus id - no guessing.
  static String? buildBookingUrl({
    required String fromCity,
    required String destination,
    required DateTime departureDate,
  }) {
    final from = _resolve(fromCity);
    final to = _resolve(destination);

    if (from == null || to == null) return null;

    final target =
        "https://www.abhibus.com/bus_search/"
        "${from.displayName}/${from.id}/"
        "${to.displayName}/${to.id}/"
        "${_formatDate(departureDate)}/O";

    final encodedTarget = Uri.encodeComponent(target);

    return "https://inr.deals/track?id=$_affiliateId&src=batasari_app&url=$encodedTarget";
  }
}
