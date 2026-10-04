import 'dart:async';

import 'package:flutter/material.dart';

import '../data/india_places.dart';
import '../screens/explore/place_trips_screen.dart';
import '../services/famous_places_service.dart';
import '../services/place_service.dart';
import '../theme/app_theme.dart';
import 'famous_places.dart';
import 'network_photo.dart';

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

/// Places in India matching a search, as each letter is typed - from
/// the app's own list of about 4,000, so they appear at once ("ra":
/// Rajasthan, Raipur, Ranchi, Rameswaram...). Only when that list knows
/// almost nothing by the name is the server asked as well. Tapping one
/// opens it: its famous sights, and who's going there.
///
/// When nothing at all matches and the screen has nothing else to show
/// ([otherResults] false), this says so.
class PlaceSuggestionList extends StatefulWidget {
  const PlaceSuggestionList({
    super.key,
    required this.query,
    this.padding = EdgeInsets.zero,
    this.otherResults = false,
  });

  final String query;
  final EdgeInsets padding;
  final bool otherResults;

  @override
  State<PlaceSuggestionList> createState() => _PlaceSuggestionListState();
}

class _PlaceSuggestionListState extends State<PlaceSuggestionList> {
  static const int _shown = 8;
  static const int _most = 40;

  bool _expanded = false;

  Timer? _timer;
  String? _remoteFor;
  List<IndiaPlace> _remote = const [];
  bool _remoteLoading = false;

  @override
  void initState() {
    super.initState();
    IndiaPlaceIndex.loaded.addListener(_reindexed);
    _askServerIfNeeded();
  }

  @override
  void didUpdateWidget(PlaceSuggestionList old) {
    super.didUpdateWidget(old);

    if (widget.query.trim() != old.query.trim()) {
      _expanded = false;
      _askServerIfNeeded();
    }
  }

  @override
  void dispose() {
    IndiaPlaceIndex.loaded.removeListener(_reindexed);
    _timer?.cancel();
    super.dispose();
  }

  /// The full index came in: the list may be fuller now.
  void _reindexed() {
    if (!mounted) return;

    setState(() {});
    _askServerIfNeeded();
  }

  /// The server, after a pause in typing, for a name the app's own list
  /// barely knows - a small town, a lesser-known temple.
  void _askServerIfNeeded() {
    _timer?.cancel();

    final q = widget.query.trim();

    if (q.length < 3 || countIndiaPlaces(q) >= 3) {
      _remoteFor = null;
      _remote = const [];
      _remoteLoading = false;
      return;
    }

    _timer = Timer(const Duration(milliseconds: 300), () async {
      if (!mounted) return;

      setState(() {
        _remoteFor = q;
        _remote = const [];
        _remoteLoading = true;
      });

      final found = await FamousPlacesService.suggest(q);

      if (!mounted || _remoteFor != q) return;

      setState(() {
        _remote = found;
        _remoteLoading = false;
      });
    });
  }

  IconData _iconFor(IndiaPlace p) => switch (p.kindLabel) {
    "State" || "Union territory" || "District" => Icons.map_outlined,
    "City" ||
    "Town" ||
    "Village" ||
    "Neighbourhood" => Icons.location_city_outlined,
    "Hill station" ||
    "Mountain" ||
    "Hill" ||
    "Mountain pass" ||
    "Valley" => Icons.landscape_outlined,
    "Island" => Icons.beach_access_outlined,
    _ when p.label == null => switch (p.kind) {
      PlaceKind.city => Icons.location_city_outlined,
      PlaceKind.hills => Icons.landscape_outlined,
      PlaceKind.beach => Icons.beach_access_outlined,
      PlaceKind.pilgrimage => Icons.temple_hindu_outlined,
      PlaceKind.heritage => Icons.account_balance_outlined,
      PlaceKind.nature => Icons.forest_outlined,
      PlaceKind.adventure => Icons.hiking,
    },
    _ => famousKindIcon(p.kindLabel),
  };

  void _open(IndiaPlace place) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlaceTripsScreen(place: place.name, info: place),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.query.trim();

    if (q.isEmpty) return const SizedBox.shrink();

    final total = countIndiaPlaces(q);
    final local = searchIndiaPlaces(q, limit: _expanded ? _most : _shown);
    final listed = {for (final p in local) p.name.toLowerCase()};
    final remote = _remoteFor == q
        ? [
            for (final p in _remote)
              if (!listed.contains(p.name.toLowerCase())) p,
          ]
        : const <IndiaPlace>[];
    final places = [...local, ...remote];
    final more = (total < _most ? total : _most) - local.length;
    final looking = _remoteLoading && _remoteFor == q;

    if (places.isEmpty) {
      if (looking) {
        return Padding(
          padding: widget.padding,
          child: const Row(
            children: [
              SizedBox(
                height: 16,
                width: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 10),
              Text(
                "Looking for more places…",
                style: TextStyle(fontSize: 12.5, color: AppTheme.muted),
              ),
            ],
          ),
        );
      }

      if (widget.otherResults) return const SizedBox.shrink();

      return Padding(
        padding: widget.padding.add(const EdgeInsets.only(top: 34)),
        child: Center(
          child: Column(
            children: [
              Icon(Icons.search_off, size: 52, color: Colors.grey.shade400),
              const SizedBox(height: 12),
              Text(
                "Nothing matches \"$q\"",
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                "Try the name of a city, a state or a sight, like "
                "\"Goa\", \"Ooty\" or \"Charminar\".",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.5,
                  color: AppTheme.muted,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: widget.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Places",
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.muted,
            ),
          ),
          const SizedBox(height: 8),
          // A Material, not a coloured box: a tap's ripple is drawn on
          // the nearest Material, and a box's colour would hide it.
          Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AppTheme.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < places.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _tile(places[i]),
                ],
              ],
            ),
          ),
          if (!_expanded && more > 0)
            TextButton(
              onPressed: () => setState(() => _expanded = true),
              child: Text("Show $more more ${more == 1 ? "place" : "places"}"),
            ),
          if (looking)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                "Looking for more places…",
                style: TextStyle(fontSize: 12, color: AppTheme.muted),
              ),
            ),
          // The photos are other people's work, credited as their
          // licences ask.
          if (places.any((p) => p.photo != null))
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                "Photos: Wikimedia Commons",
                style: TextStyle(fontSize: 10.5, color: AppTheme.muted),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tile(IndiaPlace place) {
    final photo = place.photoUrl(120);

    return ListTile(
      dense: true,
      // Its photo where Wikimedia has one, so a name is never all there
      // is to go on.
      leading: photo != null
          ? NetworkPhoto(
              url: photo,
              height: 38,
              width: 38,
              radius: 10,
              fallbackIcon: _iconFor(place),
            )
          : CircleAvatar(
              radius: 19,
              backgroundColor: AppTheme.primaryWash,
              child: Icon(_iconFor(place), size: 18, color: AppTheme.primary),
            ),
      title: Text(
        place.name,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppTheme.ink,
        ),
      ),
      subtitle: Text(
        place.worldHeritage
            ? "${place.subtitle} · World Heritage"
            : place.subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12, color: AppTheme.muted),
      ),
      trailing: const Icon(Icons.chevron_right, color: AppTheme.muted),
      onTap: () => _open(place),
    );
  }
}
