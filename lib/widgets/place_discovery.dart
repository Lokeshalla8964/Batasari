import 'dart:async';

import 'package:flutter/material.dart';

import '../data/india_places.dart';
import '../screens/explore/place_trips_screen.dart';
import '../services/famous_places_service.dart';
import 'famous_places.dart';
import 'network_photo.dart';
import '../theme/look.dart';
import 'look_page.dart';

/// A sight from one of Batasari's guides, as a row in the place list.
typedef GuidePlaceRow = ({
  String name,
  String subtitle,
  IconData icon,
  VoidCallback onTap,
});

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
    this.guidePlaces = const [],
  });

  final String query;
  final EdgeInsets padding;
  final bool otherResults;

  /// Sights from Batasari's own guides that match - places no public
  /// list has, like Swarnagiri Temple - listed after the others unless
  /// one of those has the same name.
  final List<GuidePlaceRow> guidePlaces;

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

    // Only places found by name count: three near spellings of other
    // places mustn't stop the server finding the one that was meant.
    if (q.length < 3 || countIndiaPlaces(q, spelling: false) >= 3) {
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
    final shownNames = {for (final p in places) p.name.toLowerCase()};
    final guides = [
      for (final g in widget.guidePlaces)
        if (!shownNames.contains(g.name.toLowerCase())) g,
    ];
    final more = (total < _most ? total : _most) - local.length;
    final looking = _remoteLoading && _remoteFor == q;

    if (places.isEmpty && guides.isEmpty) {
      if (looking) {
        return Padding(
          padding: widget.padding,
          child: Row(
            children: [
              SizedBox(
                height: 16,
                width: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 10),
              Text(
                "Looking for more places…",
                style: TextStyle(fontSize: 12.5, color: context.look.soft),
              ),
            ],
          ),
        );
      }

      if (widget.otherResults) return const SizedBox.shrink();

      return Padding(
        padding: widget.padding.add(const EdgeInsets.only(top: 10)),
        child: LookEmpty(
          icon: Icons.search_off,
          title: "Nothing matches \"$q\"",
          hint:
              "Try the name of a city, a state or a sight, like "
              "\"Goa\", \"Ooty\" or \"Charminar\".",
        ),
      );
    }

    return Padding(
      padding: widget.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              "Places",
              style: LookText.heading(21, color: context.look.ink),
            ),
          ),
          const SizedBox(height: 14),
          // A see-through Material on the card: a tap's ripple is drawn
          // on the nearest Material, and a box's colour would hide it.
          DecoratedBox(
            decoration: context.look.card(radius: 22),
            child: Material(
              type: MaterialType.transparency,
              borderRadius: BorderRadius.circular(22),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < places.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        indent: 70,
                        endIndent: 16,
                        color: context.look.rule,
                      ),
                    _tile(places[i]),
                  ],
                  for (var i = 0; i < guides.length; i++) ...[
                    if (places.isNotEmpty || i > 0)
                      Divider(
                        height: 1,
                        indent: 70,
                        endIndent: 16,
                        color: context.look.rule,
                      ),
                    _guideTile(guides[i]),
                  ],
                ],
              ),
            ),
          ),
          if (!_expanded && more > 0)
            TextButton(
              onPressed: () => setState(() => _expanded = true),
              child: Text("Show $more more ${more == 1 ? "place" : "places"}"),
            ),
          if (looking)
            Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                "Looking for more places…",
                style: TextStyle(fontSize: 12, color: context.look.soft),
              ),
            ),
        ],
      ),
    );
  }

  Widget _guideTile(GuidePlaceRow place) {
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 16, right: 12),
      minVerticalPadding: 10,
      leading: CircleAvatar(
        radius: 20,
        backgroundColor: context.look.wash,
        child: Icon(place.icon, size: 18, color: context.look.navy),
      ),
      title: Text(
        place.name,
        style: TextStyle(
          fontSize: 15.5,
          fontWeight: FontWeight.w600,
          color: context.look.ink,
        ),
      ),
      subtitle: Text(
        place.subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 13, color: context.look.soft),
      ),
      trailing: Icon(Icons.chevron_right_rounded, color: context.look.faint),
      onTap: place.onTap,
    );
  }

  Widget _tile(IndiaPlace place) {
    final photo = place.photoUrl(120);

    return ListTile(
      contentPadding: const EdgeInsets.only(left: 16, right: 12),
      minVerticalPadding: 10,
      // Its photo where Wikimedia has one, so a name is never all there
      // is to go on.
      leading: photo != null
          ? NetworkPhoto(
              url: photo,
              height: 40,
              width: 40,
              radius: 12,
              fallbackIcon: _iconFor(place),
            )
          : CircleAvatar(
              radius: 20,
              backgroundColor: context.look.wash,
              child: Icon(_iconFor(place), size: 18, color: context.look.navy),
            ),
      title: Text(
        place.name,
        style: TextStyle(
          fontSize: 15.5,
          fontWeight: FontWeight.w600,
          color: context.look.ink,
        ),
      ),
      subtitle: Text(
        place.worldHeritage
            ? "${place.subtitle} · World Heritage"
            : place.subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 13, color: context.look.soft),
      ),
      trailing: Icon(Icons.chevron_right_rounded, color: context.look.faint),
      onTap: () => _open(place),
    );
  }
}
