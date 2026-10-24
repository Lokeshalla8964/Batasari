import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../data/temple_links.dart';
import '../services/api_config.dart';
import '../services/launch_service.dart';
import '../theme/look.dart';
import 'look_widgets.dart';

/// A place's own links, looked up when its page opens (backend
/// /api/places/links): Wikidata's official website, only if it opens,
/// and its official booking page from Batasari's checked list, by its
/// name and spot (HMDA's parks). Kept for the session; a failed lookup
/// is asked again next time.
class PlaceLinksService {
  PlaceLinksService._();

  static final Map<
    String,
    Future<({String? website, String? booking, String? bookingBy})>
  >
  _asked = {};

  static Future<({String? website, String? booking, String? bookingBy})> links({
    String? wikidata,
    String? name,
    double? lat,
    double? lng,
  }) {
    final key = [
      wikidata,
      name,
      lat?.toStringAsFixed(4),
      lng?.toStringAsFixed(4),
    ].join("|");

    return _asked[key] ??= _fetch(key, wikidata, name, lat, lng);
  }

  static Future<({String? website, String? booking, String? bookingBy})> _fetch(
    String key,
    String? id,
    String? name,
    double? lat,
    double? lng,
  ) async {
    const none = (website: null, booking: null, bookingBy: null);

    try {
      final uri = Uri.parse("${ApiConfig.baseUrl}/api/places/links").replace(
        queryParameters: {
          "id": ?id,
          if (name != null && lat != null && lng != null) ...{
            "name": name,
            "lat": lat.toStringAsFixed(5),
            "lng": lng.toStringAsFixed(5),
          },
        },
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 12));

      if (response.statusCode != 200) {
        _asked.remove(key);
        return none;
      }

      final data = jsonDecode(response.body);

      if (data is! Map || data["success"] != true) return none;

      return (
        website: data["website"] as String?,
        booking: data["booking"] as String?,
        bookingBy: data["bookingBy"] as String?,
      );
    } catch (_) {
      _asked.remove(key);
      return none;
    }
  }
}

/// "Book tickets" or "Book or visit their website" on a place's page and
/// famous-place sheet (Lokesh, 19 Oct 2026: "show them their website,
/// they can book from there directly"; 24 Oct: HMDA's parks' own booking
/// page). Nothing while it's looked up, nothing for a place without
/// either, and nothing for a temple whose own app or site
/// TempleOfficialCard already shows.
class PlaceWebsiteCard extends StatelessWidget {
  const PlaceWebsiteCard({
    super.key,
    required this.place,
    required this.wikidata,
    this.lat,
    this.lng,
    this.color,
    this.margin,
  });

  final String place;

  /// "Q1437", or "wikidata/Q1437" as Near you's places have it.
  final String? wikidata;

  /// Where the place is - for its booking page.
  final double? lat;
  final double? lng;

  /// The card's colour; the theme's card colour when not given.
  final Color? color;
  final EdgeInsets? margin;

  @override
  Widget build(BuildContext context) {
    final raw = wikidata?.replaceFirst("wikidata/", "");
    final id = raw != null && RegExp(r"^Q\d+$").hasMatch(raw) ? raw : null;
    final located = lat != null && lng != null;

    if (id == null && !located) return const SizedBox.shrink();

    if (templeLinksFor(place, wikidata: id).isNotEmpty) {
      return const SizedBox.shrink();
    }

    return FutureBuilder(
      future: PlaceLinksService.links(
        wikidata: id,
        name: located ? place : null,
        lat: lat,
        lng: lng,
      ),
      builder: (context, snapshot) {
        final links = snapshot.data;
        final booking = links?.booking;
        final site = links?.website;

        if (booking != null) {
          return _card(
            context,
            label: "Official booking",
            heading: links?.bookingBy == null
                ? "Book tickets"
                : "Tickets from ${links!.bookingBy}",
            text:
                "Entry tickets for $place, from "
                "${links?.bookingBy == null ? "its own" : "${links!.bookingBy}'s"} "
                "booking page. You pay them directly - Batasari takes no money.",
            button: "Book tickets",
            url: booking,
          );
        }

        if (site == null) return const SizedBox.shrink();

        return _card(
          context,
          label: "The place's own website",
          heading: (Uri.tryParse(site)?.host ?? site).replaceFirst(
            RegExp(r"^www\."),
            "",
          ),
          text:
              "Tickets, timings and bookings, from $place itself. You "
              "book with them directly - Batasari takes no money.",
          button: "Book or visit their website",
          url: site,
        );
      },
    );
  }

  Widget _card(
    BuildContext context, {
    required String label,
    required String heading,
    required String text,
    required String button,
    required String url,
  }) {
    final l = context.look;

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
                CapsLabel(label, color: l.success),
              ],
            ),
            const SizedBox(height: 8),
            Text(heading, style: LookText.heading(19, color: l.ink)),
            const SizedBox(height: 4),
            Text(
              text,
              style: TextStyle(fontSize: 13.5, height: 1.45, color: l.soft),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => LaunchService.openBooking(url),
                style: FilledButton.styleFrom(
                  backgroundColor: l.navy,
                  foregroundColor: l.onNavy,
                  minimumSize: const Size(0, 48),
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: Text(button),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
