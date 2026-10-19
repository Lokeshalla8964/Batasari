import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../data/temple_links.dart';
import '../services/api_config.dart';
import '../services/launch_service.dart';
import '../theme/look.dart';
import 'look_widgets.dart';

/// A place's own website, looked up when its page opens: Wikidata's
/// official website, only if it opens (backend /api/places/links). Kept
/// for the session; a failed lookup is asked again next time.
class PlaceLinksService {
  PlaceLinksService._();

  static final Map<String, Future<String?>> _asked = {};

  static Future<String?> website(String wikidata) =>
      _asked[wikidata] ??= _fetch(wikidata);

  static Future<String?> _fetch(String id) async {
    try {
      final uri = Uri.parse(
        "${ApiConfig.baseUrl}/api/places/links",
      ).replace(queryParameters: {"id": id});
      final response = await http.get(uri).timeout(const Duration(seconds: 12));

      if (response.statusCode != 200) {
        _asked.remove(id);
        return null;
      }

      final data = jsonDecode(response.body);

      return data is Map && data["success"] == true
          ? data["website"] as String?
          : null;
    } catch (_) {
      _asked.remove(id);
      return null;
    }
  }
}

/// "Book or visit their website" on a place's page and famous-place
/// sheet (Lokesh, 19 Oct 2026: "show them their website, they can book
/// from there directly"). Nothing while it's looked up, nothing for a
/// place without one, and nothing for a temple whose own app or site
/// TempleOfficialCard already shows.
class PlaceWebsiteCard extends StatelessWidget {
  const PlaceWebsiteCard({
    super.key,
    required this.place,
    required this.wikidata,
    this.color,
    this.margin,
  });

  final String place;
  final String? wikidata;

  /// The card's colour; the theme's card colour when not given.
  final Color? color;
  final EdgeInsets? margin;

  @override
  Widget build(BuildContext context) {
    final id = wikidata;

    if (id == null || !RegExp(r"^Q\d+$").hasMatch(id)) {
      return const SizedBox.shrink();
    }

    if (templeLinksFor(place, wikidata: id).isNotEmpty) {
      return const SizedBox.shrink();
    }

    return FutureBuilder<String?>(
      future: PlaceLinksService.website(id),
      builder: (context, snapshot) {
        final site = snapshot.data;
        if (site == null) return const SizedBox.shrink();

        final l = context.look;
        final host = (Uri.tryParse(site)?.host ?? site).replaceFirst(
          RegExp(r"^www\."),
          "",
        );

        return Padding(
          padding: margin ?? const EdgeInsets.only(top: 18),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            decoration: l.card(radius: 22, color: color),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.public, size: 16, color: l.success),
                    const SizedBox(width: 6),
                    CapsLabel("The place's own website", color: l.success),
                  ],
                ),
                const SizedBox(height: 8),
                Text(host, style: LookText.heading(19, color: l.ink)),
                const SizedBox(height: 4),
                Text(
                  "Tickets, timings and bookings, from $place itself. You "
                  "book with them directly - Batasari takes no money.",
                  style: TextStyle(fontSize: 13.5, height: 1.45, color: l.soft),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => LaunchService.openBooking(site),
                    style: FilledButton.styleFrom(
                      backgroundColor: l.navy,
                      foregroundColor: l.onNavy,
                      minimumSize: const Size(0, 48),
                      shape: const StadiumBorder(),
                    ),
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: const Text("Book or visit their website"),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
