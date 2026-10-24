import 'package:flutter/material.dart';

import '../services/launch_service.dart';
import '../theme/look.dart';

/// One small rounded link: an icon and a word.
class LinkPill extends StatelessWidget {
  const LinkPill({
    super.key,
    required this.icon,
    required this.label,
    required this.fg,
    required this.bg,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color fg;
  final Color bg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: fg),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// When a place's Google Maps pill shows.
enum MapsPill {
  /// On every place: a list to choose from, where seeing a place helps.
  always,

  /// Only when the place has no booking page, website or WhatsApp - so
  /// every place still has a way to call or book.
  whenNoLink,

  never,
}

/// A place's ways to book or reach it, as pills (Lokesh, 24 Oct 2026, of
/// Plan a day out: "give them" a way to book every place): its official
/// booking page from Batasari's checked list, its own website and
/// WhatsApp, and Google Maps, where people can call, see timings and
/// book. Every link is the place's own, or Google's; Batasari takes no
/// money.
class PlaceLinkPills extends StatelessWidget {
  const PlaceLinkPills({
    super.key,
    required this.name,
    this.lat,
    this.lng,
    this.booking,
    this.website,
    this.websiteLabel = "Website",
    this.whatsapp,
    this.maps = MapsPill.whenNoLink,
    this.trailing = const [],
  });

  final String name;
  final double? lat;
  final double? lng;

  /// The official booking page (LivePlace.booking).
  final String? booking;
  final String? website;
  final String websiteLabel;

  /// A wa.me link.
  final String? whatsapp;
  final MapsPill maps;

  /// More pills after these - a stop's Directions.
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final booking = this.booking;
    final website = this.website;
    final whatsapp = this.whatsapp;
    final lat = this.lat;
    final lng = this.lng;

    final anyLink = booking != null || website != null || whatsapp != null;
    final showMaps =
        lat != null &&
        lng != null &&
        (maps == MapsPill.always || (maps == MapsPill.whenNoLink && !anyLink));

    final pills = [
      if (booking != null)
        LinkPill(
          icon: Icons.confirmation_number_outlined,
          label: "Book tickets",
          fg: l.accent,
          bg: l.accent.withValues(alpha: l.isDark ? 0.22 : 0.10),
          onTap: () => LaunchService.openBooking(booking),
        ),
      if (website != null)
        LinkPill(
          icon: Icons.public,
          label: websiteLabel,
          fg: l.navy,
          bg: l.wash,
          onTap: () => LaunchService.openBooking(website),
        ),
      if (whatsapp != null)
        LinkPill(
          icon: Icons.chat_outlined,
          label: "WhatsApp",
          fg: const Color(0xFF13804A),
          bg: const Color(0xFF13804A).withValues(alpha: l.isDark ? 0.22 : 0.10),
          onTap: () => LaunchService.openLink(whatsapp),
        ),
      if (showMaps)
        LinkPill(
          icon: Icons.map_outlined,
          label: "Google Maps",
          fg: l.ink,
          bg: l.raised,
          onTap: () => LaunchService.placeOnMaps(name, lat: lat, lng: lng),
        ),
      ...trailing,
    ];

    if (pills.isEmpty) return const SizedBox.shrink();

    return Wrap(spacing: 6, runSpacing: 6, children: pills);
  }
}
