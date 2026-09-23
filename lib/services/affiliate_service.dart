import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'api_config.dart';

/// Outbound booking links, for what Batasari does not sell itself.
///
/// The app never knows a partner's URL, and never builds one. It asks
/// the backend for a slug - "hotel" - and opens
/// `<backend>/go/<slug>?to=...&date=...`, which fills in the
/// destination, appends the affiliate tag if the programme has
/// approved us, records the click, and redirects.
///
/// WHY THE APP IS KEPT THIS IGNORANT
/// ---------------------------------
/// Because the answers change and releases are slow. Awin approves the
/// network, then Booking.com approves separately, and either may say
/// no to links opened from inside an app - at which point the partner
/// is swapped for another. Every one of those is a row in
/// affiliate_partners. None of them is a new APK.
///
/// It also keeps the tag out of the app bundle, where anyone who
/// unzips an APK could read it and earn on our account.
class AffiliateService {
  const AffiliateService._();

  /// Live partners, as the backend last reported them. Null until
  /// asked; a failed call leaves it null so the next screen retries
  /// rather than caching "there are none" for the session.
  static List<AffiliatePartner>? _live;

  /// True when a partner of this kind is live and a button is worth
  /// showing.
  ///
  /// Fails closed: if the backend cannot be reached, no button appears.
  /// A booking button that does nothing is worse than no button, and
  /// this is never the only way to reach the screen's own content.
  static Future<bool> hasPartner(String kind) async {
    final found = await partners(kind);

    return found.isNotEmpty;
  }

  /// Every live partner of a kind - "bus", "hotel", "train".
  ///
  /// Fails closed: if the backend cannot be reached, the list is empty
  /// and no buttons are drawn. A booking button that does nothing is
  /// worse than no button.
  static Future<List<AffiliatePartner>> partners(String kind) async {
    final known = _live;

    if (known != null) {
      return known.where((p) => p.kind == kind).toList();
    }

    try {
      final response = await http
          .get(Uri.parse("${ApiConfig.baseUrl}/api/affiliate/partners"))
          .timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        return const [];
      }

      final data = jsonDecode(response.body);

      if (data is! Map || data["success"] != true) {
        return const [];
      }

      final found = <AffiliatePartner>[];

      for (final entry in (data["partners"] as List? ?? const [])) {
        if (entry is Map &&
            entry["slug"] is String &&
            entry["name"] is String &&
            entry["kind"] is String) {
          found.add(
            AffiliatePartner(
              slug: entry["slug"] as String,
              name: entry["name"] as String,
              kind: entry["kind"] as String,
            ),
          );
        }
      }

      _live = found;

      return found.where((p) => p.kind == kind).toList();
    } catch (e) {
      debugPrint("AffiliateService: could not load partners - $e");

      return const [];
    }
  }

  /// Opens the partner in the browser, outside the app.
  ///
  /// Externally, not in a WebView, for two reasons. The traveller is
  /// about to enter card details on a site that is not ours, and they
  /// should be able to see whose address bar they are typing into.
  /// And some affiliate programmes do not credit conversions from an
  /// embedded browser at all, which would mean doing the work and
  /// earning nothing.
  static Future<bool> open({
    required String slug,
    String? fromCity,
    String? destination,
    DateTime? date,
    DateTime? dateEnd,
    int? travellers,
    String? tripId,
  }) async {
    String day(DateTime value) =>
        value.toIso8601String().substring(0, 10);

    final query = <String, String>{
      if (fromCity != null && fromCity.isNotEmpty) "from": fromCity,
      if (destination != null && destination.isNotEmpty) "to": destination,
      if (date != null) "date": day(date),
      if (dateEnd != null) "date_end": day(dateEnd),
      if (travellers != null) "travellers": "$travellers",
      if (tripId != null && tripId.isNotEmpty) "trip": tripId,
    };

    final uri = Uri.parse("${ApiConfig.baseUrl}/go/$slug")
        .replace(queryParameters: query);

    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint("AffiliateService: could not open $slug - $e");

      return false;
    }
  }
}

/// A booking partner as the backend describes it: enough to draw a
/// button, and nothing more. No URL and no affiliate tag - both stay
/// server-side, where they can change without an app release and where
/// nobody can read the tag out of an APK.
class AffiliatePartner {
  final String slug;
  final String name;
  final String kind;

  const AffiliatePartner({
    required this.slug,
    required this.name,
    required this.kind,
  });
}
