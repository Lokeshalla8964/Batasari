import 'package:url_launcher/url_launcher.dart';

/// Every outbound link in the app goes through here.
class LaunchService {
  const LaunchService._();

  /// Opens Google Maps at [placeName] in [destination].
  ///
  /// Uses the Maps URL API, which needs no API key and no latitude or
  /// longitude - it searches by text. That is why none of our models
  /// carry coordinates.
  ///
  /// https://developers.google.com/maps/documentation/urls/get-started
  static Future<bool> openMap({
    required String placeName,
    String? destination,
  }) {
    final query = [
      placeName,
      if (destination != null && destination.trim().isNotEmpty) destination,
    ].join(", ");

    final url =
        "https://www.google.com/maps/search/?api=1"
        "&query=${Uri.encodeComponent(query)}";

    return _open(url);
  }

  /// Turn-by-turn directions to an exact point.
  ///
  /// For live places, which carry real coordinates from OpenStreetMap.
  /// A text search for "Hospital, Medak" can land on the wrong one of
  /// twenty; a coordinate cannot.
  static Future<bool> directionsTo({required double lat, required double lng}) {
    return _open(
      "https://www.google.com/maps/dir/?api=1&destination=$lat,$lng",
    );
  }

  /// Google Maps' search for [what] - "hospitals", "temples" - around a
  /// point, for when our own list of them couldn't load.
  static Future<bool> searchNear(
    String what, {
    required double lat,
    required double lng,
  }) {
    final near = "${lat.toStringAsFixed(4)},${lng.toStringAsFixed(4)}";

    return _open(
      "https://www.google.com/maps/search/?api=1"
      "&query=${Uri.encodeComponent("$what near $near")}",
    );
  }

  /// The place on Google Maps - its phone, timings, reviews and, for many,
  /// booking - found by its name with the map on its spot. Most names
  /// open the place itself (Lumbini Park, Nehru Zoological Park); a name
  /// Google knows differently opens the matches right there.
  static Future<bool> placeOnMaps(
    String name, {
    required double lat,
    required double lng,
  }) {
    final at = "${lat.toStringAsFixed(5)},${lng.toStringAsFixed(5)}";

    return _open(
      "https://www.google.com/maps/search/${Uri.encodeComponent(name)}/@$at,16z",
    );
  }

  /// Whether [url] is a web page: http or https, with a host. The only
  /// kind of link openLink and openBooking open - a link that comes from
  /// a map, Wikidata or a server can't reach javascript:, file:, intent:
  /// or another app (security review, 24 Oct 2026).
  static bool isWebLink(String? url) {
    final uri = Uri.tryParse(url?.trim() ?? "");

    return uri != null &&
        (uri.scheme == "http" || uri.scheme == "https") &&
        uri.host.isNotEmpty;
  }

  /// Opens a web page - a Wikipedia article, a photo's licence page.
  static Future<bool> openLink(String? url) {
    if (!isWebLink(url)) return Future.value(false);

    return _open(url!.trim());
  }

  /// Opens a provider's booking page.
  ///
  /// Deep-link only. Booking inside the app would need a partner API
  /// account, which is a separate piece of work - keeping it behind
  /// this method means the UI does not change when that lands.
  static Future<bool> openBooking(String? url) {
    if (!isWebLink(url)) return Future.value(false);

    return _open(url!.trim());
  }

  /// Starts a phone call to [phone].
  ///
  /// Used by the emergency contacts screen, where the buttons used to
  /// only show a "Calling..." snackbar and never dial anything.
  static Future<bool> call(String? phone) {
    final number = _cleanNumber(phone);

    if (number == null) return Future.value(false);

    return _open("tel:$number");
  }

  /// Opens the SMS composer for [phone], optionally prefilled.
  static Future<bool> sms(String? phone, {String? message}) {
    final number = _cleanNumber(phone);

    if (number == null) return Future.value(false);

    final body = message == null || message.isEmpty
        ? ""
        : "?body=${Uri.encodeComponent(message)}";

    return _open("sms:$number$body");
  }

  /// The SMS composer for several people at once, prefilled - SOS and
  /// the family link to every emergency contact.
  static Future<bool> smsMany(Iterable<String> phones, {String? message}) {
    final numbers = phones.map(_cleanNumber).whereType<String>().toList();

    if (numbers.isEmpty) return Future.value(false);

    final body = message == null || message.isEmpty
        ? ""
        : "?body=${Uri.encodeComponent(message)}";

    return _open("sms:${numbers.join(",")}$body");
  }

  /// Opens the mail app to write to [address].
  static Future<bool> email(String? address, {String? subject}) {
    final to = address?.trim() ?? "";

    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(to)) {
      return Future.value(false);
    }

    final query = subject == null || subject.isEmpty
        ? ""
        : "?subject=${Uri.encodeComponent(subject)}";

    return _open("mailto:$to$query");
  }

  /// Strips spaces, dashes and brackets, which tel: and sms: URIs do
  /// not accept. Keeps a leading +.
  static String? _cleanNumber(String? phone) {
    if (phone == null) return null;

    final cleaned = phone.replaceAll(RegExp(r'[^\d+]'), '');

    return cleaned.isEmpty ? null : cleaned;
  }

  /// One of the policy pages served next to the web app - "terms",
  /// "privacy", "refund" or "contact".
  static Future<bool> policy(String page) =>
      _open("https://batasariapp.com/$page.html");

  /// Returns false instead of throwing so callers can show a message
  /// rather than failing silently. On web this opens a new tab, which
  /// a popup blocker may stop unless it came from a direct tap.
  static Future<bool> _open(String url) async {
    final uri = Uri.tryParse(url);

    if (uri == null) return false;

    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
