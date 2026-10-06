import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../services/famous_places_service.dart';
import '../../services/launch_service.dart';
import '../../services/nearby_service.dart';
import '../../services/secret_place_service.dart';
import '../../services/user_location.dart';
import '../../widgets/famous_places.dart';
import '../../widgets/network_photo.dart';
import '../../widgets/secret_places.dart';
import '../../widgets/glass/glass.dart';

/// Real places around a point - sights, food, stays, emergency help.
///
/// Two ways in: around a destination (its fixed coordinates), or around
/// wherever the traveller is standing (their phone's location). The
/// screen it replaces showed five hand-written places per destination,
/// and opened on Ananthagiri Hills for anyone without a planned trip -
/// so "Nearby" in Hyderabad listed places 80 km away.
///
/// Opens at once: on the position Home already found, and on the list
/// kept from last time (or fetched by Home ahead of time), with a fresh
/// list fetched behind it. It used to ask for a new location fix (up to
/// 20 seconds) and then wait on the network, every time and every tab.
class LiveNearbyScreen extends StatefulWidget {
  /// Around a known point.
  const LiveNearbyScreen.around({
    super.key,
    required this.title,
    required double this.lat,
    required double this.lng,
    this.initialCategory = "sights",
  }) : nearMe = false;

  /// Around the traveller's current location.
  const LiveNearbyScreen.nearMe({super.key, this.initialCategory = "sights"})
    : title = "Near you",
      lat = null,
      lng = null,
      nearMe = true;

  final String title;
  final double? lat;
  final double? lng;
  final bool nearMe;

  /// The tab to open on: "sights", "food", "stays", "emergency" or
  /// "secret" - or "all": Sights with the small places too.
  final String initialCategory;

  @override
  State<LiveNearbyScreen> createState() => _LiveNearbyScreenState();
}

class _Category {
  const _Category(this.key, this.label, this.icon);

  final String key;
  final String label;
  final IconData icon;
}

const _categories = [
  _Category("sights", "Sights", Icons.photo_camera_outlined),
  _Category("food", "Food", Icons.restaurant_outlined),
  _Category("stays", "Stays", Icons.hotel_outlined),
  _Category("emergency", "Emergency", Icons.local_hospital_outlined),
];

/// Places travellers share - shown once the database has them
/// (supabase/v5_secret_places.sql).
const _secret = _Category("secret", "Secret places", Icons.diamond_outlined);

/// A move further than this from where the list was made makes a new
/// list.
const int _movedM = 700;

class _LiveNearbyScreenState extends State<LiveNearbyScreen> {
  String _category = "sights";

  /// Sights with the small places added ("See all places around here").
  bool _allSights = false;

  /// Whether the Secret places tab exists yet.
  bool _secretAvailable = false;

  double? _lat;
  double? _lng;

  /// The list shown - kept from earlier, or just fetched.
  NearbyResult? _result;

  /// Nothing to show yet: placeholders.
  bool _waiting = true;

  /// A fresh list is on its way behind the one shown.
  bool _refreshing = false;

  String? _error;

  /// The list the tab shows, as NearbyService keeps it.
  String get _listKey =>
      _category == "sights" && _allSights ? NearbyService.allSights : _category;

  @override
  void initState() {
    super.initState();
    _lat = widget.lat;
    _lng = widget.lng;

    if (widget.initialCategory == "secret") {
      _category = "secret";
      _secretAvailable = true;
    } else if (widget.initialCategory == "all") {
      // "See all places around <a place>": sights, the small ones too.
      _allSights = true;
    } else if (_categories.any((c) => c.key == widget.initialCategory)) {
      _category = widget.initialCategory;
    }

    if (widget.nearMe) UserLocation.position.addListener(_moved);

    SecretPlaceService.available().then((ok) {
      if (!mounted) return;

      setState(() {
        _secretAvailable = ok;

        // Opened on a tab that isn't there yet: Sights instead.
        if (!ok && _category == "secret") _category = "sights";
      });

      if (!ok && _waiting) _show();
    });

    _start();
  }

  @override
  void dispose() {
    if (widget.nearMe) UserLocation.position.removeListener(_moved);
    super.dispose();
  }

  Future<void> _start() async {
    if (widget.nearMe) {
      final known = UserLocation.position.value;

      if (known != null) {
        _lat = known.lat;
        _lng = known.lng;

        // Found a while ago: look again behind the list. A move shows up
        // through _moved.
        UserLocation.refreshIfOlderThan(const Duration(minutes: 2));
      } else {
        setState(() {
          _waiting = true;
          _error = null;
        });

        final found = await UserLocation.locate(ask: true);

        if (!mounted) return;

        if (found == null) {
          _fail(_locationProblem());
          return;
        }

        _lat = found.lat;
        _lng = found.lng;
      }
    }

    // Usually read long before; at most a few milliseconds otherwise.
    await NearbyService.restore();

    if (!mounted) return;

    await _show();

    // The other tabs, one by one behind this one, so switching is
    // instant.
    final lat = _lat;
    final lng = _lng;

    if (lat != null && lng != null) {
      unawaited(
        NearbyService.prefetch(
          lat: lat,
          lng: lng,
          categories: [
            for (final c in _categories)
              if (c.key != _listKey) c.key,
          ],
        ),
      );
    }
  }

  /// What would fix a missing position, in words.
  String _locationProblem() {
    return switch (UserLocation.problem) {
      LocationProblem.serviceOff =>
        "Turn on location in your phone settings to see what's near you.",
      LocationProblem.blocked when kIsWeb =>
        "Location is blocked for this site. Allow it in your browser's site "
            "settings, then try again.",
      LocationProblem.blocked =>
        "Location is blocked for Batasari. Allow it in your phone's settings "
            "to see what's near you.",
      LocationProblem.notAllowed =>
        "Location permission is needed to see what's near you.",
      _ => "Couldn't get a location fix. Try again in the open.",
    };
  }

  /// The traveller moved: a list for where they are now.
  void _moved() {
    final here = UserLocation.position.value;
    final lat = _lat;
    final lng = _lng;

    if (here == null || lat == null || lng == null) return;
    if (metresBetween(lat, lng, here.lat, here.lng) < _movedM) return;

    _lat = here.lat;
    _lng = here.lng;
    _show();
  }

  void _fail(String message) {
    if (!mounted) return;

    setState(() {
      _waiting = false;
      _refreshing = false;
      _error = message;
    });
  }

  /// Shows the kept list for this tab straight away, if there is one,
  /// and fetches a fresh one unless it is recent - or always, when
  /// [force]d by pulling down.
  Future<void> _show({bool force = false}) async {
    final lat = _lat;
    final lng = _lng;
    final category = _listKey;

    // Secret places load in their own list.
    if (lat == null || lng == null || _category == "secret") {
      if (lat != null && mounted) setState(() => _waiting = false);
      return;
    }

    final kept = NearbyService.peek(lat: lat, lng: lng, category: category);
    final fresh =
        !force && NearbyService.isFresh(lat: lat, lng: lng, category: category);

    setState(() {
      _result = kept;
      _waiting = kept == null;
      _refreshing = !fresh;
      _error = null;
    });

    if (fresh) return;

    final result = await NearbyService.fetch(
      lat: lat,
      lng: lng,
      category: category,
    );

    // Another tab was picked, or the traveller moved, while this was
    // out: a newer call answers for what is on screen.
    if (!mounted || category != _listKey || lat != _lat || lng != _lng) {
      return;
    }

    setState(() {
      _waiting = false;
      _refreshing = false;

      if (result != null) {
        _result = result;
      } else if (_result == null) {
        // A kept list stays up when a refresh fails; with none, say so.
        _error = "The map service is slow right now. Pull down to try again.";
      }
    });
  }

  void _select(String category) {
    if (category == _category) return;

    setState(() {
      _category = category;
      _allSights = false;
    });
    _show();
  }

  /// Every place around, the small ones too - or back to the best known.
  void _showAll(bool all) {
    setState(() => _allSights = all);
    _show();
  }

  /// A sight up close: photo, what it is, directions, read more.
  void _openSight(LivePlace p) {
    showFamousPlaceSheet(
      context,
      FamousPlace(
        id: p.id,
        name: p.name,
        lat: p.lat,
        lng: p.lng,
        kind: p.kind,
        distanceKm: p.distanceM / 1000,
        description: p.description,
        image: p.image,
        imagePage: p.imagePage,
        wikipedia: p.wikipedia,
      ),
      distance: "${p.distanceLabel} away",
    );
  }

  Future<void> _pulled() async {
    if (widget.nearMe) UserLocation.refreshIfOlderThan(Duration.zero);

    if (_lat == null) {
      await _start();
    } else {
      await _show(force: true);
    }
  }

  IconData _iconFor(String kind) {
    switch (kind) {
      case "Temple":
      case "Mosque":
      case "Church":
      case "Gurudwara":
      case "Jain temple":
      case "Buddhist site":
      case "Place of worship":
        return Icons.temple_hindu_outlined;
      case "Fort":
      case "Palace":
      case "Ruins":
      case "Heritage site":
      case "Monument":
      case "Memorial":
        return Icons.account_balance_outlined;
      case "Waterfall":
        return Icons.water_outlined;
      case "Hilltop":
      case "Viewpoint":
        return Icons.landscape_outlined;
      case "Park":
      case "Nature reserve":
      case "Zoo":
        return Icons.park_outlined;
      case "Museum":
      case "Gallery":
        return Icons.museum_outlined;
      case "Restaurant":
      case "Café":
      case "Quick bites":
        return Icons.restaurant_outlined;
      case "Hotel":
      case "Guest house":
      case "Hostel":
      case "Resort":
      case "Motel":
        return Icons.hotel_outlined;
      case "Hospital":
      case "Clinic":
        return Icons.local_hospital_outlined;
      case "Pharmacy":
        return Icons.medication_outlined;
      case "Police":
        return Icons.local_police_outlined;
      case "Fire station":
        return Icons.local_fire_department_outlined;
      default:
        return Icons.place_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final places = _result?.places ?? const <LivePlace>[];

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          SizedBox(
            height: 62,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
              children: [
                for (final c in [..._categories, if (_secretAvailable) _secret])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GlassChip(
                      icon: Icon(
                        c.icon,
                        size: 18,
                        color: _category == c.key
                            ? (c.key == "emergency"
                                  ? Colors.white
                                  : context.glass.navyInk)
                            : (c.key == "emergency"
                                  ? context.glass.danger
                                  : context.glass.sky),
                      ),
                      label: Text(c.label),
                      selected: _category == c.key,
                      selectedGradient: c.key == "emergency"
                          ? context.glass.dangerGlass
                          : null,
                      onSelected: (_) => _select(c.key),
                    ),
                  ),
              ],
            ),
          ),

          if (_category == "emergency")
            GlassSurface(
              width: double.infinity,
              radius: 18,
              shadow: false,
              fill: context.glass.dangerWash,
              borderColor: context.glass.danger.withValues(alpha: 0.3),
              margin: const EdgeInsets.fromLTRB(20, 2, 20, 6),
              padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
              child: Row(
                children: [
                  Icon(Icons.call, color: context.glass.danger, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "In an emergency, call 112 first - police, fire and "
                      "ambulance, anywhere in India.",
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: context.glass.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GlassButton(
                    onPressed: () => LaunchService.call("112"),
                    tone: GlassTone.danger,
                    small: true,
                    child: const Text("Call 112"),
                  ),
                ],
              ),
            ),

          // A list is up and a fresher one is coming: a thin line, not a
          // spinner in the way.
          SizedBox(
            height: 2,
            child: _refreshing && !_waiting && _category != "secret"
                ? const LinearProgressIndicator(minHeight: 2)
                : null,
          ),

          Expanded(
            child: _category == "secret"
                ? _secretBody()
                : RefreshIndicator(onRefresh: _pulled, child: _body(places)),
          ),
        ],
      ),
    );
  }

  /// Secret places around the same point, once it is known.
  Widget _secretBody() {
    final lat = _lat;
    final lng = _lng;

    if (lat == null || lng == null) {
      return _error != null
          ? _body(const [])
          : const Center(child: CircularProgressIndicator());
    }

    return SecretPlacesList(lat: lat, lng: lng);
  }

  Widget _body(List<LivePlace> places) {
    if (_waiting) {
      // The shape of the list to come, so the screen never sits empty.
      return ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
        itemCount: 7,
        itemBuilder: (_, _) => Container(
          height: 70,
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: context.glass.chip,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: context.glass.glassLine),
          ),
        ),
      );
    }

    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(0, 28, 0, 32),
        children: [
          GlassEmpty(
            icon: Icons.map_outlined,
            body: _error!,
            action: GlassButton(
              onPressed: _lat == null ? _start : () => _show(force: true),
              tone: GlassTone.quiet,
              small: true,
              child: const Text("Try again"),
            ),
          ),
        ],
      );
    }

    if (places.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(0, 28, 0, 32),
        children: const [
          GlassEmpty(
            icon: Icons.explore_off_outlined,
            body:
                "Nothing of this kind is mapped around here yet. Try another "
                "category.",
          ),
        ],
      );
    }

    final sights = _category == "sights";

    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        20,
        6,
        20,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: places.length + (sights ? 3 : 1),
      itemBuilder: (context, index) {
        // Sights: a line saying which list this is, at the top.
        if (sights && index == 0) return _sightsHeader();

        final i = sights ? index - 1 : index;

        if (i == places.length) {
          // ODbL requires the credit wherever the data is shown.
          return Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              "Map data ${_result?.attribution ?? "© OpenStreetMap contributors"}",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: context.glass.ink2),
            ),
          );
        }

        if (i == places.length + 1) return _seeAllButton();

        return _tile(places[i]);
      },
    );
  }

  Widget _sightsHeader() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              !_allSights
                  ? "The best-known places around here."
                  : _result?.partial == true
                  ? "The map couldn't list the smaller places just now - "
                        "these are the best known. Pull down to try again."
                  : "Every place around here - the best known first, then "
                        "the small ones locals know.",
              style: TextStyle(fontSize: 12.5, color: context.glass.ink2),
            ),
          ),
          if (_allSights)
            TextButton(
              onPressed: () => _showAll(false),
              child: const Text("Best known only"),
            ),
        ],
      ),
    );
  }

  /// "See all places around here" - the small ones too, which a list of
  /// famous places leaves out: a lake, a viewpoint, an old temple.
  Widget _seeAllButton() {
    if (_allSights) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: GlassButton.icon(
        onPressed: () => _showAll(true),
        tone: GlassTone.quiet,
        expand: true,
        height: 50,
        icon: const Icon(Icons.travel_explore, size: 18),
        label: const Text(
          "See all places around here, small ones too",
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _tile(LivePlace p) {
    final emergency = _category == "emergency";
    final sight = _category == "sights";
    final image = p.image;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PressScale(
        enabled: sight,
        child: GlassSurface(
          radius: 22,
          soft: true,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              // A sight opens up close; food, stays and help have their
              // call and directions buttons.
              onTap: sight ? () => _openSight(p) : null,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
                child: _tileRow(p, emergency: emergency, image: image),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tileRow(LivePlace p, {required bool emergency, String? image}) {
    return Row(
      children: [
        if (image != null)
          NetworkPhoto(
            url: image,
            height: 46,
            width: 46,
            radius: 14,
            fallbackIcon: _iconFor(p.kind),
          )
        else
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: emergency ? context.glass.dangerWash : context.glass.chip,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: emergency
                    ? context.glass.danger.withValues(alpha: 0.25)
                    : context.glass.glassLine,
              ),
            ),
            child: Icon(
              _iconFor(p.kind),
              size: 21,
              color: emergency ? context.glass.danger : context.glass.sky,
            ),
          ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // The star follows the last word, however the name wraps.
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: p.name),
                    if (p.notable) ...[
                      const WidgetSpan(child: SizedBox(width: 5)),
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Icon(
                          Icons.star,
                          size: 14,
                          color: context.glass.gold,
                        ),
                      ),
                    ],
                  ],
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GlassTheme.heading(16, color: context.glass.ink),
              ),
              const SizedBox(height: 3),
              Text(
                [
                  p.kind,
                  p.distanceLabel,
                  if (p.openingHours != null) p.openingHours!,
                ].join(" · "),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: context.glass.ink2),
              ),
            ],
          ),
        ),
        if (p.dialable != null)
          IconButton(
            tooltip: "Call",
            onPressed: () => LaunchService.call(p.dialable),
            icon: Icon(
              Icons.call_outlined,
              color: emergency ? context.glass.danger : context.glass.sky,
            ),
          ),
        IconButton(
          tooltip: "Directions",
          onPressed: () => LaunchService.directionsTo(lat: p.lat, lng: p.lng),
          icon: Icon(Icons.directions, color: context.glass.sky),
        ),
      ],
    );
  }
}
