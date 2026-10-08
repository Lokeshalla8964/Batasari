import 'package:flutter/material.dart';

import '../../services/connect_service.dart';
import '../../services/verified_gate.dart';
import '../../theme/app_theme.dart';
import '../../widgets/connect_person_tile.dart';
import '../../widgets/heading_sheet.dart';
import '../../widgets/place_search_field.dart';
import '../../widgets/scam_alert.dart';
import '../../widgets/verify_banner.dart';
import 'connections_screen.dart';
import 'find_traveller_screen.dart';

/// Connect: people, not trips.
///
/// Lokesh, 8 Oct 2026: Connect is for finding who's going your way and
/// who's online now, and for connecting with one person at a time - a
/// request they accept or decline - with your connections and requests
/// (and how many) one tap away. Trips live on Home: "This weekend" and
/// its See all (OpenTripsScreen), so they're not repeated here.
///
/// Everyone listed has the Verified tick and lets others find them
/// (Privacy & Security). The Women / Men filter is for your own verified
/// gender only: women can look for women, men for men.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _placeText = TextEditingController();

  /// The place searched for, or null for everyone going anywhere.
  String? _place;

  /// "woman" or "man" - always your own verified gender - or null.
  String? _gender;
  bool _onlineOnly = false;

  /// Null while loading.
  List<ConnectPerson>? _people;
  String? _error;

  List<ConnectPerson> _mine = const [];
  Heading? _heading;

  @override
  void initState() {
    super.initState();
    _loadAll();

    // Once, the first time Connect is opened on this device.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScamAlert.forConnect(context);
    });
  }

  @override
  void dispose() {
    _placeText.dispose();
    super.dispose();
  }

  Future<void> _loadAll() =>
      Future.wait([_loadPeople(), _loadMine(), _loadHeading()]);

  Future<void> _loadPeople() async {
    setState(() {
      _people = null;
      _error = null;
    });

    try {
      final people = await ConnectService.people(
        place: _place,
        gender: _gender,
        onlineOnly: _onlineOnly,
      );

      if (mounted) setState(() => _people = people);
    } catch (_) {
      if (mounted) {
        setState(() {
          _people = const [];
          _error = "Couldn't load travellers. Pull down to try again.";
        });
      }
    }
  }

  Future<void> _loadMine() async {
    try {
      final mine = await ConnectService.mine();
      if (mounted) setState(() => _mine = mine);
    } catch (_) {}
  }

  Future<void> _loadHeading() async {
    final heading = await ConnectService.myHeading();
    if (mounted) setState(() => _heading = heading);
  }

  Future<void> _openConnections({bool requests = false}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ConnectionsScreen(requestsFirst: requests),
      ),
    );

    if (mounted) _loadAll();
  }

  Future<void> _editHeading({String? place}) async {
    final changed = await showHeadingSheet(
      context,
      current: _heading,
      place: place,
    );

    if (changed && mounted) {
      await _loadHeading();
      await _loadPeople();
    }
  }

  void _changed(ConnectPerson person) {
    setState(() {
      _people = [
        for (final p in _people ?? const <ConnectPerson>[])
          p.id == person.id ? person : p,
      ];
    });
    _loadMine();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        title: const Text(
          "Connect",
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        centerTitle: true,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: "Find by name or Batasari ID",
            icon: const Icon(Icons.person_search_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const FindTravellerScreen()),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadAll,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
          children: [
            const VerifyBanner(margin: EdgeInsets.only(bottom: 14)),
            _counts(),
            const SizedBox(height: 14),
            _headingCard(),
            const SizedBox(height: 16),
            PlaceSearchField(
              controller: _placeText,
              decoration: InputDecoration(
                hintText: "Where are you going?",
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
              ),
              onSelected: (value) {
                setState(() => _place = value);
                _loadPeople();
              },
              onChanged: (value) {
                // Clearing the box goes back to everyone.
                if (value.trim().isEmpty && _place != null) {
                  setState(() => _place = null);
                  _loadPeople();
                }
              },
            ),
            const SizedBox(height: 10),
            _filters(),
            const SizedBox(height: 14),
            ..._results(),
          ],
        ),
      ),
    );
  }

  /// "My connections 12" and "Requests 2", side by side.
  Widget _counts() {
    final connected = _mine
        .where((p) => p.link == ConnectState.connected)
        .length;
    final asked = _mine.where((p) => p.link == ConnectState.received).length;

    Widget card({
      required IconData icon,
      required String label,
      required int count,
      required bool alert,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: alert ? AppTheme.primary : Colors.grey.shade200,
                ),
              ),
              child: Row(
                children: [
                  Icon(icon, color: AppTheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: alert ? AppTheme.primary : AppTheme.primaryWash,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      "$count",
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: alert ? Colors.white : AppTheme.primary,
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

    return Row(
      children: [
        card(
          icon: Icons.people_alt_outlined,
          label: "My connections",
          count: connected,
          alert: false,
          onTap: _openConnections,
        ),
        const SizedBox(width: 10),
        card(
          icon: Icons.mark_email_unread_outlined,
          label: "Requests",
          count: asked,
          alert: asked > 0,
          onTap: () => _openConnections(requests: true),
        ),
      ],
    );
  }

  /// Where you're going next - what others going the same way see.
  Widget _headingCard() {
    final heading = _heading;
    final line = heading == null
        ? null
        : headingLine(heading.place, heading.from, heading.until);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: AppTheme.primaryWash,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.flight_takeoff, color: AppTheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line == null
                      ? "Where are you going next?"
                      : "You're ${line[0].toLowerCase()}${line.substring(1)}",
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  line == null
                      ? "Add it so travellers going the same way can find you."
                      : "Travellers going the same way can find you.",
                  style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _editHeading(),
            child: Text(line == null ? "Add" : "Change"),
          ),
        ],
      ),
    );
  }

  Widget _filters() {
    return ValueListenableBuilder<VerifiedStatus?>(
      valueListenable: VerifiedGate.status,
      builder: (context, status, _) {
        final mine = status?.isVerified == true ? status?.gender : null;

        Widget chip(String label, bool selected, VoidCallback onTap) {
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(label),
              selected: selected,
              showCheckmark: false,
              selectedColor: AppTheme.primary,
              labelStyle: TextStyle(
                color: selected ? Colors.white : AppTheme.ink,
                fontWeight: FontWeight.w600,
              ),
              backgroundColor: Colors.white,
              side: BorderSide(color: Colors.grey.shade300),
              onSelected: (_) => onTap(),
            ),
          );
        }

        void gender(String? value) {
          setState(() => _gender = value);
          _loadPeople();
        }

        return SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              chip("All", _gender == null, () => gender(null)),
              if (mine == "woman")
                chip("Women", _gender == "woman", () => gender("woman")),
              if (mine == "man")
                chip("Men", _gender == "man", () => gender("man")),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilterChip(
                  avatar: Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: AppTheme.success,
                      shape: BoxShape.circle,
                    ),
                  ),
                  label: const Text("Online now"),
                  selected: _onlineOnly,
                  showCheckmark: false,
                  selectedColor: const Color(0xFFE6F6EE),
                  backgroundColor: Colors.white,
                  side: BorderSide(color: Colors.grey.shade300),
                  onSelected: (value) {
                    setState(() => _onlineOnly = value);
                    _loadPeople();
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _results() {
    final people = _people;

    if (people == null) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: 40),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }

    if (_error != null) {
      return [
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.muted),
          ),
        ),
      ];
    }

    if (people.isEmpty) return [_empty()];

    final place = _place?.split(",").first.trim();

    return [
      Text(
        place != null
            ? "${people.length} going to $place"
            : _onlineOnly
            ? "${people.length} online now"
            : people.length == 1
            ? "1 traveller on the move"
            : "${people.length} travellers on the move",
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 12),
      for (final p in people)
        ConnectPersonTile(key: ValueKey(p.id), person: p, onChanged: _changed),
    ];
  }

  Widget _empty() {
    final place = _place?.split(",").first.trim();

    return Padding(
      padding: const EdgeInsets.only(top: 30),
      child: Column(
        children: [
          Icon(Icons.travel_explore, size: 52, color: Colors.grey.shade400),
          const SizedBox(height: 14),
          Text(
            place != null
                ? "Nobody's said they're going to $place yet"
                : _onlineOnly
                ? "Nobody's online right now"
                : "Nobody's shared where they're going yet",
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            place != null
                ? "Say you're going, and travellers who plan the same trip "
                      "will find you."
                : "Add where you're going next - you'll be the first "
                      "travellers going the same way see.",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.5,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () => _editHeading(place: _place),
            icon: const Icon(Icons.flight_takeoff, size: 18),
            label: Text(
              place != null ? "I'm going to $place" : "Add my next trip",
            ),
          ),
        ],
      ),
    );
  }
}
