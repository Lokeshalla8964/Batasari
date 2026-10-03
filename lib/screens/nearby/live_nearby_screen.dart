import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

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

class _LiveNearbyScreenState extends State<LiveNearbyScreen> {
  String _category = "sights";

  double? _lat;
  double? _lng;

  bool _loading = true;
  String? _error;
  NearbyResult? _result;

  @override
  void initState() {
    super.initState();
    _lat = widget.lat;
    _lng = widget.lng;
    _start();
  }

  Future<void> _start() async {
    if (widget.nearMe) {
      final ok = await _locate();

      if (!ok) return;
    }

    await _load();
  }

  /// The traveller's position, asked for once. Refusing is respected -
  /// the screen says what it needs rather than nagging.
  Future<bool> _locate() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _fail(
          "Turn on location in your phone settings to see what's near you.",
        );
        return false;
      }

      var permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _fail("Location permission is needed to see what's near you.");
        return false;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 20),
        ),
      );

      _lat = position.latitude;
      _lng = position.longitude;

      UserLocation.publish(position.latitude, position.longitude);

      return true;
    } on TimeoutException {
      _fail("Couldn't get a location fix. Try again in the open.");
      return false;
    } catch (_) {
      _fail("Couldn't get your location.");
      return false;
    }
  }

  void _fail(String message) {
    if (!mounted) return;

    setState(() {
      _loading = false;
      _error = message;
    });
  }

  Future<void> _load() async {
    final lat = _lat;
    final lng = _lng;

    if (lat == null || lng == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    final result = await NearbyService.fetch(
      lat: lat,
      lng: lng,
      category: _category,
    );

    if (!mounted) return;

    setState(() {
      _loading = false;
      _result = result;
      _error = result == null
          ? "The map service is slow right now. Pull down to try again."
          : null;
    });
  }

  void _select(String category) {
    if (category == _category) return;

    setState(() => _category = category);
    _load();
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

          Expanded(
            child: RefreshIndicator(
              onRefresh: widget.nearMe
                  ? () async {
                      if (await _locate()) await _load();
                    }
                  : _load,
              child: _body(places),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(List<LivePlace> places) {
    if (_loading) {
      return ListView(
        children: const [
          SizedBox(height: 140),
          Center(child: CircularProgressIndicator()),
          SizedBox(height: 14),
          Center(
            child: Text(
              "Finding real places nearby…",
              style: TextStyle(color: AppTheme.muted),
            ),
          ),
        ],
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
              onPressed: _start,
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
