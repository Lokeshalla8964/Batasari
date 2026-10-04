import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../services/launch_service.dart';
import '../../services/nearby_service.dart';
import '../../services/user_location.dart';
import '../../theme/app_theme.dart';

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
  }) : nearMe = false;

  /// Around the traveller's current location.
  const LiveNearbyScreen.nearMe({super.key})
    : title = "Near you",
      lat = null,
      lng = null,
      nearMe = true;

  final String title;
  final double? lat;
  final double? lng;
  final bool nearMe;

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

/// A move further than this from where the list was made makes a new
/// list.
const int _movedM = 700;

class _LiveNearbyScreenState extends State<LiveNearbyScreen> {
  String _category = "sights";

  double? _lat;
  double? _lng;

  /// The list shown - kept from earlier, or just fetched.
  NearbyResult? _result;

  /// Nothing to show yet: placeholders.
  bool _waiting = true;

  /// A fresh list is on its way behind the one shown.
  bool _refreshing = false;

  String? _error;

  @override
  void initState() {
    super.initState();
    _lat = widget.lat;
    _lng = widget.lng;

    if (widget.nearMe) UserLocation.position.addListener(_moved);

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
              if (c.key != _category) c.key,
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
    final category = _category;

    if (lat == null || lng == null) return;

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
    if (!mounted || category != _category || lat != _lat || lng != _lng) {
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

    _category = category;
    _show();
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
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              children: [
                for (final c in _categories)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: Icon(
                        c.icon,
                        size: 18,
                        color: _category == c.key
                            ? Colors.white
                            : AppTheme.primary,
                      ),
                      label: Text(c.label),
                      selected: _category == c.key,
                      selectedColor: c.key == "emergency"
                          ? AppTheme.danger
                          : AppTheme.primary,
                      labelStyle: TextStyle(
                        color: _category == c.key ? Colors.white : AppTheme.ink,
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
              margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1F1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.call, color: AppTheme.danger, size: 20),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      "In an emergency, call 112 first - police, fire and "
                      "ambulance, anywhere in India.",
                      style: TextStyle(fontSize: 12.5, height: 1.4),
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
            child: _refreshing && !_waiting
                ? const LinearProgressIndicator(minHeight: 2)
                : null,
          ),

          Expanded(
            child: RefreshIndicator(
              onRefresh: _pulled,
              child: _body(places),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(List<LivePlace> places) {
    if (_waiting) {
      // The shape of the list to come, so the screen never sits empty.
      return ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
        itemCount: 7,
        itemBuilder: (_, _) => Container(
          height: 66,
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFE9ECF2),
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );
    }

    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.all(32),
        children: [
          const SizedBox(height: 60),
          const Icon(Icons.map_outlined, size: 44, color: AppTheme.muted),
          const SizedBox(height: 12),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.muted, height: 1.45),
          ),
          const SizedBox(height: 14),
          Center(
            child: OutlinedButton(
              onPressed: _lat == null ? _start : () => _show(force: true),
              child: const Text("Try again"),
            ),
          ),
        ],
      );
    }

    if (places.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(32),
        children: const [
          SizedBox(height: 60),
          Icon(Icons.explore_off_outlined, size: 44, color: AppTheme.muted),
          SizedBox(height: 12),
          Text(
            "Nothing of this kind is mapped around here yet. Try another "
            "category.",
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.muted, height: 1.45),
          ),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
      itemCount: places.length + 1,
      itemBuilder: (context, index) {
        if (index == places.length) {
          // ODbL requires the credit wherever the data is shown.
          return Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              "Map data ${_result?.attribution ?? "© OpenStreetMap contributors"}",
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: AppTheme.muted),
            ),
          );
        }

        return _tile(places[index]);
      },
    );
  }

  Widget _tile(LivePlace p) {
    final emergency = _category == "emergency";

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.line),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 21,
            backgroundColor: emergency
                ? const Color(0xFFFFF1F1)
                : AppTheme.primaryWash,
            child: Icon(
              _iconFor(p.kind),
              size: 21,
              color: emergency ? AppTheme.danger : AppTheme.primary,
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
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink,
                        ),
                      ),
                    ),
                    if (p.notable) ...[
                      const SizedBox(width: 5),
                      const Icon(Icons.star, size: 14, color: AppTheme.gold),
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
                  style: const TextStyle(fontSize: 12, color: AppTheme.muted),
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
                color: emergency ? AppTheme.danger : AppTheme.primary,
              ),
            ),
          IconButton(
            tooltip: "Directions",
            onPressed: () => LaunchService.directionsTo(lat: p.lat, lng: p.lng),
            icon: const Icon(Icons.directions, color: AppTheme.primary),
          ),
        ],
      ),
    );
  }
}
