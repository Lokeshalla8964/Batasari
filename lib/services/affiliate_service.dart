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

  /// Which kinds have a live partner right now. Null until asked.
  static Set<String>? _liveKinds;

  /// True when a partner of this kind is live and a button is worth
  /// showing.
  ///
  /// Fails closed: if the backend cannot be reached, no button appears.
  /// A booking button that does nothing is worse than no button, and
  /// this is never the only way to reach the screen's own content.
  static Future<bool> hasPartner(String kind) async {
    final known = _liveKinds;

    if (known != null) {
      return known.contains(kind);
    }

    try {
      final response = await http
          .get(Uri.parse("${ApiConfig.baseUrl}/api/affiliate/partners"))
          .timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        return false;
      }

      final data = jsonDecode(response.body);

      if (data is! Map || data["success"] != true) {
        return false;
      }

      final kinds = <String>{};

      for (final entry in (data["partners"] as List? ?? const [])) {
        if (entry is Map && entry["kind"] is String) {
          kinds.add(entry["kind"] as String);
        }
      }

      _liveKinds = kinds;

      return kinds.contains(kind);
    } catch (e) {
      debugPrint("AffiliateService: could not load partners - $e");

      return false;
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
