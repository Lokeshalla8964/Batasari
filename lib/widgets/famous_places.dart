import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../data/india_places.dart';
import '../data/place_coordinates.dart';
import '../screens/explore/create_companion_trip_screen.dart';
import '../screens/nearby/live_nearby_screen.dart';
import '../screens/planner/plan_trip_screen.dart';
import '../services/famous_places_service.dart';
import '../services/launch_service.dart';
import '../services/user_location.dart';
import '../theme/app_theme.dart';
import 'network_photo.dart';
import '../services/verified_gate.dart';

/// Shown under every list of famous places: the photos are other
/// people's work, credited as their licences ask.
const String _photoCredit = "Photos: Wikimedia Commons";

IconData famousKindIcon(String kind) {
  switch (kind) {
    case "Temple":
      return Icons.temple_hindu_outlined;
    case "Mosque":
      return Icons.mosque_outlined;
    case "Church":
      return Icons.church_outlined;
    case "Fort":
      return Icons.fort_outlined;
    case "Palace":
      return Icons.castle_outlined;
    case "Waterfall":
    case "Lake":
      return Icons.water_outlined;
    case "Beach":
      return Icons.beach_access_outlined;
    case "Cave":
    case "Hilltop":
      return Icons.terrain_outlined;
    case "National park":
    case "Nature reserve":
      return Icons.forest_outlined;
    case "Park":
      return Icons.park_outlined;
    case "Garden":
      return Icons.local_florist_outlined;
    case "Zoo":
      return Icons.pets_outlined;
    case "Amusement park":
      return Icons.attractions_outlined;
    case "Museum":
      return Icons.museum_outlined;
    case "World Heritage Site":
      return Icons.public;
    case "Heritage site":
    case "Monument":
    case "Place of worship":
    case "Bridge":
    case "Tower":
      return Icons.account_balance_outlined;
    default:
      return Icons.photo_camera_outlined;
  }
}

/// The gold "World Heritage" tag.
class _HeritageTag extends StatelessWidget {
  const _HeritageTag();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.gold,
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.public, size: 12, color: Colors.white),
          SizedBox(width: 4),
          Text(
            "World Heritage",
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// CARDS
// ============================================================

/// One famous place in a horizontal strip.
class FamousPlaceCard extends StatelessWidget {
  const FamousPlaceCard({super.key, required this.place});

  static const double width = 240;
  static const double height = 238;

  final FamousPlace place;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showFamousPlaceSheet(
            context,
            place,
            distance: "${FamousPlace.kmLabel(place.distanceKm)} away",
          ),
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  children: [
                    NetworkPhoto(
                      url: place.image,
                      height: 130,
                      width: double.infinity,
                      radius: 0,
                      fallbackIcon: famousKindIcon(place.kind),
                    ),
                    if (place.worldHeritage)
                      const Positioned(
                        top: 10,
                        left: 10,
                        child: _HeritageTag(),
                      ),
                  ],
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          place.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14.5,
                            height: 1.25,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        // As many whole lines of "what it is" as fit
                        // under a one- or two-line name.
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, box) {
                              final summary = place.summary;
                              final line =
                                  MediaQuery.textScalerOf(context).scale(12) *
                                  1.35;
                              final lines = (box.maxHeight / line).floor();

                              if (summary == null || lines < 1) {
                                return const SizedBox.shrink();
                              }

                              return Text(
                                summary,
                                maxLines: lines,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  height: 1.35,
                                  color: AppTheme.muted,
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              famousKindIcon(place.kind),
                              size: 14,
                              color: AppTheme.primarySoft,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                place.kind,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primarySoft,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              "${FamousPlace.kmLabel(place.distanceKm)} away",
                              maxLines: 1,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppTheme.muted,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One famous place in a search's list.
class FamousPlaceTile extends StatelessWidget {
  const FamousPlaceTile({super.key, required this.place});

  final FamousPlace place;

  String? get _fromYou {
    final km = place.fromYouKm;
    return km == null ? null : "${FamousPlace.kmLabel(km)} from you";
  }

  @override
  Widget build(BuildContext context) {
    final fromYou = _fromYou;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showFamousPlaceSheet(context, place, distance: fromYou),
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                NetworkPhoto(
                  url: place.image,
                  height: 72,
                  width: 72,
                  radius: 12,
                  fallbackIcon: famousKindIcon(place.kind),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        place.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.25,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          place.worldHeritage &&
                                  place.kind != "World Heritage Site"
                              ? "${place.kind} · World Heritage"
                              : place.kind,
                          ?fromYou,
                        ].join(" · "),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: AppTheme.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right, color: AppTheme.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A grey block standing in for something still loading.
class _Placeholder extends StatelessWidget {
  const _Placeholder({this.width, required this.height, this.radius = 18});

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFE9ECF2),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// "Couldn't load famous places. Try again" with a button that does.
class _RetryCard extends StatelessWidget {
  const _RetryCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_outlined, color: AppTheme.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 13, color: AppTheme.ink),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text("Retry")),
        ],
      ),
    );
  }
}

class _Credit extends StatelessWidget {
  const _Credit();

  @override
  Widget build(BuildContext context) {
    return const Text(
      _photoCredit,
      style: TextStyle(fontSize: 10.5, color: AppTheme.muted),
    );
  }
}

// ============================================================
// HOME: FAMOUS PLACES NEAR YOU
// ============================================================

enum _Phase { locating, needsLocation, loading, ready, failed }

/// The best-known sights around wherever the traveller is - Mumbai's
/// Elephanta Caves, Chennai's Marina Beach - instead of a fixed list of
/// trips counted from Hyderabad.
///
/// Never shows the permission prompt by itself: it loads straight away
/// when location is already allowed, and otherwise offers a button.
class FamousPlacesNearYou extends StatefulWidget {
  const FamousPlacesNearYou({
    super.key,
    this.padding = EdgeInsets.zero,
    this.inset = 16,
  });

  final EdgeInsetsGeometry padding;

  /// The side margin inside it: 16 full width, 0 inside a padded page.
  final double inset;

  @override
  State<FamousPlacesNearYou> createState() => _FamousPlacesNearYouState();
}

class _FamousPlacesNearYouState extends State<FamousPlacesNearYou> {
  _Phase _phase = _Phase.locating;
  FamousResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    UserLocation.position.addListener(_onPosition);
    _start(ask: false);
  }

  @override
  void dispose() {
    UserLocation.position.removeListener(_onPosition);
    super.dispose();
  }

  /// A position found elsewhere (Nearby, say) fills this section in.
  void _onPosition() {
    if (_phase == _Phase.needsLocation && UserLocation.position.value != null) {
      _load();
    }
  }

  Future<void> _start({required bool ask}) async {
    if (UserLocation.position.value == null) {
      setState(() => _phase = _Phase.locating);

      final found = await UserLocation.locate(ask: ask);

      if (!mounted) return;

      if (found == null) {
        setState(() => _phase = _Phase.needsLocation);
        return;
      }
    }

    await _load();
  }

  Future<void> _load() async {
    final here = UserLocation.position.value;
    if (here == null) return;

    setState(() => _phase = _Phase.loading);

    try {
      final result = await FamousPlacesService.near(
        lat: here.lat,
        lng: here.lng,
      );

      if (!mounted) return;

      setState(() {
        _result = result;
        _phase = _Phase.ready;
      });
    } on FamousPlacesException catch (e) {
      if (!mounted) return;

      setState(() {
        _error = e.message;
        _phase = _Phase.failed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: widget.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(left: widget.inset, right: 4),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Famous places near you",
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ink,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        "The best-known sights around you, from forts to beaches.",
                        style: TextStyle(fontSize: 11.5, color: AppTheme.muted),
                      ),
                    ],
                  ),
                ),
                // Every place around, the small ones locals know too.
                if (_phase == _Phase.ready)
                  TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const LiveNearbyScreen.nearMe(
                          initialCategory: "all",
                        ),
                      ),
                    ),
                    child: const Text("See all"),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _body(),
        ],
      ),
    );
  }

  Widget _body() {
    switch (_phase) {
      case _Phase.locating:
      case _Phase.loading:
        return SizedBox(
          height: FamousPlaceCard.height,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(horizontal: widget.inset),
            itemCount: 3,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, _) => const _Placeholder(
              width: FamousPlaceCard.width,
              height: FamousPlaceCard.height,
            ),
          ),
        );

      case _Phase.needsLocation:
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.inset),
          child: _LocationCard(onAsk: () => _start(ask: true)),
        );

      case _Phase.failed:
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.inset),
          child: _RetryCard(
            message: _error ?? FamousPlacesService.failedMessage,
            onRetry: _load,
          ),
        );

      case _Phase.ready:
        final places = _result?.places ?? const <FamousPlace>[];

        if (places.isEmpty) {
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: widget.inset),
            child: const Text(
              "No well-known sights within 120 km of you yet.",
              style: TextStyle(fontSize: 12.5, color: AppTheme.muted),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: FamousPlaceCard.height,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: widget.inset),
                itemCount: places.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, i) => FamousPlaceCard(place: places[i]),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(widget.inset, 8, widget.inset, 0),
              child: const _Credit(),
            ),
          ],
        );
    }
  }
}

/// What to do when there is no position yet - worded for the reason.
class _LocationCard extends StatelessWidget {
  const _LocationCard({required this.onAsk});

  final VoidCallback onAsk;

  @override
  Widget build(BuildContext context) {
    final problem = UserLocation.problem;

    final (
      String? hint,
      String button,
      VoidCallback onPressed,
    ) = switch (problem) {
      LocationProblem.serviceOff => (
        "Location is switched off on your phone.",
        "Open settings",
        () => Geolocator.openLocationSettings(),
      ),
      LocationProblem.blocked when !kIsWeb => (
        "Location is blocked for Batasari. Allow it in your phone's settings.",
        "Open settings",
        () => Geolocator.openAppSettings(),
      ),
      LocationProblem.blocked => (
        "Location is blocked for this site. Allow it in your browser's "
            "site settings, then try again.",
        "Try again",
        onAsk,
      ),
      LocationProblem.failed => (
        "Couldn't find where you are just now.",
        "Try again",
        onAsk,
      ),
      _ => (null, "Turn on location", onAsk),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.primaryWash,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.primaryTint),
      ),
      child: Row(
        children: [
          Container(
            height: 42,
            width: 42,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.location_on_outlined,
              color: AppTheme.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Turn on location to see famous places near you",
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink,
                  ),
                ),
                if (hint != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    hint,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      color: AppTheme.muted,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: onPressed,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(button),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// SEARCH: FAMOUS PLACES IN <PLACE>
// ============================================================

/// "Famous places in Goa" for a place being searched.
///
/// Shown for a place the search box names exactly ([place] - "goa",
/// "Bombay"), a moment after typing stops, or for whatever was typed
/// once the box is submitted - the parent bumps [submitted] for that.
/// Not for part of a word: "ram" used to show the sights around Ram
/// Mandir while the traveller was still typing "Rameswaram".
class FamousSearchResults extends StatefulWidget {
  const FamousSearchResults({
    super.key,
    required this.query,
    this.submitted = 0,
    this.place,
    this.immediate = false,
  });

  final String query;
  final int submitted;

  /// The place [query] names exactly, if it does.
  final IndiaPlace? place;

  /// Look [place] up at once rather than after a pause: for a screen
  /// opened on one place, not a box still being typed in.
  final bool immediate;

  static const Duration pause = Duration(milliseconds: 350);

  /// Whether this will show anything for [query] - so a screen knows
  /// not to say "nothing matches" while this is still going to answer.
  static bool willSearch(
    String query, {
    bool submitted = false,
    IndiaPlace? place,
  }) {
    return place != null || (submitted && query.trim().length >= 2);
  }

  @override
  State<FamousSearchResults> createState() => _FamousSearchResultsState();
}

class _FamousSearchResultsState extends State<FamousSearchResults> {
  Timer? _timer;

  /// What the box held when it was last submitted.
  String? _submittedText;

  /// What was last looked up ("id:Q1171", "q:goa"), and what came of it.
  String? _term;
  bool _loading = false;
  FamousResult? _result;
  FamousPlacesException? _error;

  /// What the box asks for now, in the same form as [_term] - or null
  /// when it asks for nothing.
  String? get _wanted {
    final place = widget.place;

    if (place != null) {
      return "id:${place.wikidata ?? place.name.toLowerCase()}";
    }

    final q = widget.query.trim();

    if (q.length >= 2 && q.toLowerCase() == _submittedText?.toLowerCase()) {
      return "q:${q.toLowerCase()}";
    }

    return null;
  }

  @override
  void initState() {
    super.initState();

    if (widget.place != null) {
      widget.immediate ? _search() : _schedule();
    }
  }

  @override
  void didUpdateWidget(FamousSearchResults old) {
    super.didUpdateWidget(old);

    if (widget.submitted != old.submitted) {
      _timer?.cancel();
      _submittedText = widget.query.trim();
      _search();
    } else if (_wanted != null && _wanted != _term) {
      _schedule();
    } else if (_wanted == null) {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(FamousSearchResults.pause, _search);
  }

  Future<void> _search({bool again = false}) async {
    final wanted = _wanted;

    if (wanted == null || (!again && wanted == _term && _error == null)) return;

    final here = UserLocation.position.value;
    final place = widget.place;
    final text = widget.query.trim();

    setState(() {
      _term = wanted;
      _loading = true;
      _error = null;
    });

    try {
      final result = place != null
          ? await FamousPlacesService.inPlace(
              id: place.wikidata,
              name: place.name,
              lat: here?.lat,
              lng: here?.lng,
            )
          : await FamousPlacesService.search(
              text,
              lat: here?.lat,
              lng: here?.lng,
            );

      // Typing moved on while this was out: a newer search will answer.
      if (!mounted || wanted != _term) return;

      setState(() {
        _result = result;
        _loading = false;
      });
    } on FamousPlacesException catch (e) {
      if (!mounted || wanted != _term) return;

      setState(() {
        _error = e;
        _result = null;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final wanted = _wanted;

    // Nothing asked for, or the box moved on to other words: an older
    // answer would be for a different place.
    if (wanted == null || wanted != _term) {
      return const SizedBox.shrink();
    }

    if (_loading) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header("Famous places"),
          for (var i = 0; i < 3; i++)
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: _Placeholder(height: 92, radius: 16),
            ),
        ],
      );
    }

    final error = _error;

    if (error != null) {
      if (error.notFound) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.travel_explore, size: 20, color: AppTheme.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  error.message,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: AppTheme.muted,
                  ),
                ),
              ),
            ],
          ),
        );
      }

      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _RetryCard(
          message: error.message,
          onRetry: () => _search(again: true),
        ),
      );
    }

    final result = _result;
    if (result == null) return const SizedBox.shrink();

    final name =
        widget.place?.name ?? result.place?.name ?? widget.query.trim();

    if (result.places.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          "No famous sights found around $name yet.",
          style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header("Famous places in $name"),
        for (final p in result.places) FamousPlaceTile(place: p),
        const Padding(padding: EdgeInsets.only(bottom: 12), child: _Credit()),
      ],
    );
  }

  Widget _header(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w800,
          color: AppTheme.ink,
        ),
      ),
    );
  }
}

// ============================================================
// SHEET
// ============================================================

/// A famous place up close: photo, what it is, how far, and what to do
/// about it - directions, read more, find people, plan the trip.
Future<void> showFamousPlaceSheet(
  BuildContext context,
  FamousPlace place, {
  String? distance,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (sheetContext) => _FamousPlaceSheet(
      place: place,
      distance: distance,
      navigator: Navigator.of(context),
    ),
  );
}

class _FamousPlaceSheet extends StatelessWidget {
  const _FamousPlaceSheet({
    required this.place,
    required this.distance,
    required this.navigator,
  });

  final FamousPlace place;
  final String? distance;

  /// The screen underneath, which the next screen opens on once the
  /// sheet has closed.
  final NavigatorState navigator;

  void _then(BuildContext context, Widget screen) {
    Navigator.pop(context);
    navigator.push(MaterialPageRoute(builder: (_) => screen));
  }

  /// A sight with no station or bus stand of its own (Elephanta Caves)
  /// is planned as a trip to its town (Mumbai), with the sight as the
  /// plan - so travel can still be priced.
  void _plan(BuildContext context) {
    final known = placeCoordinates.containsKey(placeKey(place.name));
    final town = known
        ? null
        : nearestKnownPlace(place.lat, place.lng, citiesOnly: true) ??
              nearestKnownPlace(place.lat, place.lng);

    _then(
      context,
      PlanTripScreen(
        initialDestination: town ?? place.name,
        initialPlan: town == null ? null : "See ${place.name}",
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final summary = place.summary;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            NetworkPhoto(
              url: place.image,
              height: 210,
              width: double.infinity,
              radius: 16,
              fallbackIcon: famousKindIcon(place.kind),
            ),
            if (place.imagePage != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => LaunchService.openLink(place.imagePage),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.muted,
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.open_in_new, size: 13),
                  label: const Text(
                    "Photo: Wikimedia Commons",
                    style: TextStyle(fontSize: 11.5),
                  ),
                ),
              )
            else
              const SizedBox(height: 12),
            Text(
              place.name,
              style: const TextStyle(
                fontSize: 21,
                height: 1.2,
                fontWeight: FontWeight.w800,
                color: AppTheme.ink,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryWash,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        famousKindIcon(place.kind),
                        size: 14,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        place.kind,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (place.worldHeritage) const _HeritageTag(),
                if (distance != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.near_me_outlined,
                        size: 14,
                        color: AppTheme.muted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        distance!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.muted,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            if (summary != null) ...[
              const SizedBox(height: 14),
              Text(
                summary,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: AppTheme.ink,
                ),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _SheetButton(
                    icon: Icons.directions_outlined,
                    label: "Directions",
                    onTap: () => LaunchService.directionsTo(
                      lat: place.lat,
                      lng: place.lng,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SheetButton(
                    icon: Icons.menu_book_outlined,
                    label: "Read more",
                    onTap: place.wikipedia == null
                        ? null
                        : () => LaunchService.openLink(place.wikipedia),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _SheetButton(
                    icon: Icons.group_add_outlined,
                    label: "Find people going",
                    onTap: () async {
                      if (!await VerifiedGate.ensureVerified(context) ||
                          !context.mounted) {
                        return;
                      }
                      _then(
                        context,
                        CreateCompanionTripScreen(
                          category: "Weekend Trips",
                          initialDestination: place.name,
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SheetButton(
                    icon: Icons.calculate_outlined,
                    label: "Plan a trip",
                    filled: true,
                    onTap: () => _plan(context),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetButton extends StatelessWidget {
  const _SheetButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 6),
        Flexible(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );

    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 8),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );

    return filled
        ? FilledButton(
            onPressed: onTap,
            style: style.copyWith(
              backgroundColor: const WidgetStatePropertyAll(AppTheme.primary),
            ),
            child: child,
          )
        : OutlinedButton(onPressed: onTap, style: style, child: child);
  }
}
