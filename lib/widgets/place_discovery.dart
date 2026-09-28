import 'package:flutter/material.dart';

import '../data/india_places.dart';
import '../screens/explore/place_trips_screen.dart';
import '../services/place_service.dart';
import '../theme/app_theme.dart';

void _openPlace(BuildContext context, String place) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => PlaceTripsScreen(place: place)),
  );
}

/// "Trending now" - places with the most upcoming trips on Batasari, as
/// chips. When nothing is posted yet it shows popular picks, headed
/// "Popular in India" so it never claims activity that isn't there.
class TrendingPlacesRow extends StatefulWidget {
  const TrendingPlacesRow({super.key, this.padding = EdgeInsets.zero});

  final EdgeInsets padding;

  @override
  State<TrendingPlacesRow> createState() => _TrendingPlacesRowState();
}

class _TrendingPlacesRowState extends State<TrendingPlacesRow> {
  List<TrendingPlace>? _trending;

  @override
  void initState() {
    super.initState();
    PlaceService.trending().then((t) {
      if (mounted) setState(() => _trending = t);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = _trending;

    if (t == null) return const SizedBox.shrink();

    final trending = t.isNotEmpty;
    final chips = trending
        ? [for (final p in t) (p.name, "${p.trips}")]
        : [for (final p in popularInIndia) (p, null)];

    return Padding(
      padding: widget.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                trending ? Icons.trending_up : Icons.star_border,
                size: 20,
                color: AppTheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                trending ? "Trending now" : "Popular in India",
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            trending
                ? "Where people are posting trips right now."
                : "Tap a place to see who's going, or post a trip there.",
            style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (name, count) in chips)
                ActionChip(
                  avatar: count == null
                      ? null
                      : CircleAvatar(
                          backgroundColor: AppTheme.primary,
                          child: Text(
                            count,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                  label: Text(name),
                  backgroundColor: Colors.white,
                  side: BorderSide(color: Colors.grey.shade300),
                  onPressed: () => _openPlace(context, name),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "Places in India" matching a search - any city or place, not only
/// the ones with a full guide. Tapping one shows who's going there.
class PlaceSuggestionList extends StatelessWidget {
  const PlaceSuggestionList({
    super.key,
    required this.query,
    this.padding = EdgeInsets.zero,
  });

  final String query;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final places = searchIndiaPlaces(query, limit: 6);

    if (places.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Places in India",
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.muted,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.line),
            ),
            child: Column(
              children: [
                for (var i = 0; i < places.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    leading: const Icon(
                      Icons.place_outlined,
                      color: AppTheme.primary,
                    ),
                    title: Text(
                      places[i].name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      "${places[i].state} · ${places[i].kindLabel}",
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _openPlace(context, places[i].name),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
