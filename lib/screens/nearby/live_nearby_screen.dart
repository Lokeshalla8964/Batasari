import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../services/famous_places_service.dart';
import '../../services/launch_service.dart';
import '../../services/nearby_service.dart';
import '../../services/secret_place_service.dart';
import '../../services/user_location.dart';
import '../../widgets/famous_places.dart';
import '../../widgets/fun_places.dart';
import '../../widgets/network_photo.dart';
import '../../widgets/secret_places.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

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

  /// The tab to open on: "sights", "temples", "fun", "food", "stays",
  /// "emergency" or "secret" - or "all": Sights with the small places too.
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
  // Every temple around, the famous ones first (Lokesh, 24 Oct 2026: "some
  // of the temples are missing") - Sights shows only a few.
  _Category("temples", "Temples", Icons.temple_hindu_outlined),
  // Everything fun around in one tab (Lokesh, 19 Oct 2026): parks, zoos,
  // go-karting and the like, with their own websites (fun_places.dart).
  _Category("fun", "Fun", Icons.attractions_outlined),
  _Category("food", "Food", Icons.restaurant_outlined),
  _Category("stays", "Stays", Icons.hotel_outlined),
  _Category("emergency", "Emergency", Icons.local_hospital_outlined),
];

/// What Google Maps is asked for on each tab, when the list can't help.
const _mapsWords = {
  "sights": "tourist attractions",
  "temples": "temples",
  "fun": "amusement parks",
  "food": "restaurants",
  "stays": "hotels",
  "emergency": "hospitals",
};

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

    final l = context.look;

    // A chosen chip's words: the look's colour on navy (navy turns light
    // in dark mode); on the red of Emergency, white or the dark canvas.
    Color chosenText(String key) =>
        key == "emergency" ? (l.isDark ? l.canvas : Colors.white) : l.onNavy;

    return Scaffold(
      appBar: const LookBar(),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LookPageTitle(
            widget.title,
            padding: const EdgeInsets.symmetric(horizontal: 20),
          ),
          SizedBox(
            height: 66,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
              children: [
                for (final c in [..._categories, if (_secretAvailable) _secret])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: Icon(
                        c.icon,
                        size: 18,
                        color: _category == c.key
                            ? chosenText(c.key)
                            : context.look.navy,
                      ),
                      label: Text(c.label),
                      selected: _category == c.key,
                      selectedColor: c.key == "emergency"
                          ? context.look.danger
                          : context.look.navy,
                      labelStyle: TextStyle(
                        color: _category == c.key
                            ? chosenText(c.key)
                            : context.look.ink,
                        fontWeight: FontWeight.w600,
                      ),
                      showCheckmark: false,
                      onSelected: (_) => _select(c.key),
                    ),
                  ),
              ],
            ),
          ),

          if (_category == "emergency")
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(20, 6, 20, 4),
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
              decoration: BoxDecoration(
                color: l.danger.withValues(alpha: l.isDark ? 0.14 : 0.08),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Icon(Icons.call, color: context.look.danger, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "In an emergency, call 112 first - police, fire and "
                      "ambulance, anywhere in India.",
                      style: TextStyle(fontSize: 13, height: 1.4, color: l.ink),
                    ),
                  ),
                  TextButton(
                    onPressed: () => LaunchService.call("112"),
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
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        itemCount: 7,
        itemBuilder: (_, _) => Container(
          height: 70,
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: context.look.raised,
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      );
    }

    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.all(32),
        children: [
          const SizedBox(height: 60),
          Icon(Icons.map_outlined, size: 44, color: context.look.soft),
          const SizedBox(height: 12),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.look.soft, height: 1.45),
          ),
          const SizedBox(height: 14),
          Center(
            child: OutlinedButton(
              onPressed: _lat == null ? _start : () => _show(force: true),
              child: const Text("Try again"),
            ),
          ),
          ..._mapsSearch(),
        ],
      );
    }

    if (places.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(32),
        children: [
          SizedBox(height: 60),
          Icon(Icons.explore_off_outlined, size: 44, color: context.look.soft),
          SizedBox(height: 12),
          Text(
            _category == "fun"
                ? "No parks, zoos or go-karting are on the map within 40 km "
                      "yet."
                : "Nothing of this kind is mapped around here yet. Try "
                      "another category.",
            textAlign: TextAlign.center,
            style: TextStyle(color: context.look.soft, height: 1.45),
          ),
          ..._mapsSearch(),
        ],
      );
    }

    if (_category == "fun") {
      return FunPlacesView(
        places: places,
        attribution: _result?.attribution ?? "© OpenStreetMap contributors",
      );
    }

    final sights = _category == "sights";

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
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
              style: TextStyle(fontSize: 11, color: context.look.soft),
            ),
          );
        }

        if (i == places.length + 1) return _seeAllButton();

        return _tile(places[i]);
      },
    );
  }

  /// Google Maps' own search for this tab's kind of place around here:
  /// somewhere to go when the free map can't list them (Lokesh, 24 Oct
  /// 2026: Around Gulbarga showed nothing on every tab).
  List<Widget> _mapsSearch() {
    final lat = _lat;
    final lng = _lng;
    final words = _mapsWords[_category];

    if (lat == null || lng == null || words == null) return const [];

    return [
      const SizedBox(height: 6),
      Center(
        child: TextButton.icon(
          onPressed: () => LaunchService.searchNear(words, lat: lat, lng: lng),
          icon: const Icon(Icons.map_outlined, size: 18),
          label: const Text("Search on Google Maps"),
        ),
      ),
    ];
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
              style: LookText.hint(size: 14, color: context.look.soft),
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
      child: OutlinedButton.icon(
        onPressed: () => _showAll(true),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          backgroundColor: context.look.surface,
        ),
        icon: const Icon(Icons.travel_explore, size: 18),
        label: const Text("See all places around here, small ones too"),
      ),
    );
  }

  Widget _tile(LivePlace p) {
    final emergency = _category == "emergency";
    final sight = _category == "sights" || _category == "temples";
    final image = p.image;

    // The look's card: a soft shadow in light, a hairline in dark.
    return LookCard(
      margin: const EdgeInsets.only(bottom: 10),
      radius: 20,
      padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
      // A sight opens up close; food, stays and help have their call
      // and directions buttons.
      onTap: sight ? () => _openSight(p) : null,
      child: _tileRow(p, emergency: emergency, image: image),
    );
  }

  Widget _tileRow(LivePlace p, {required bool emergency, String? image}) {
    return Row(
      children: [
        if (image != null)
          NetworkPhoto(
            url: image,
            height: 48,
            width: 48,
            radius: 14,
            fallbackIcon: _iconFor(p.kind),
          )
        else
          CircleAvatar(
            radius: 22,
            backgroundColor: emergency
                ? context.look.danger.withValues(
                    alpha: context.look.isDark ? 0.18 : 0.10,
                  )
                : context.look.wash,
            child: Icon(
              _iconFor(p.kind),
              size: 21,
              color: emergency ? context.look.danger : context.look.navy,
            ),
          ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      p.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: context.look.ink,
                      ),
                    ),
                  ),
                  if (p.notable) ...[
                    const SizedBox(width: 5),
                    Icon(Icons.star, size: 14, color: context.look.gold),
                  ],
                ],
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
                style: TextStyle(fontSize: 12.5, color: context.look.soft),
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
              color: emergency ? context.look.danger : context.look.navy,
            ),
          ),
        IconButton(
          tooltip: "Directions",
          onPressed: () => LaunchService.directionsTo(lat: p.lat, lng: p.lng),
          icon: Icon(Icons.directions, color: context.look.navy),
        ),
      ],
    );
  }
}
