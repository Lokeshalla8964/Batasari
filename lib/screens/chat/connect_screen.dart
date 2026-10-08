import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/connect_service.dart';
import '../../services/traveller_search_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/connect_person_tile.dart';
import '../../widgets/heading_sheet.dart';
import '../../widgets/scam_alert.dart';
import '../../widgets/traveller_search.dart';
import '../../widgets/verify_banner.dart';
import 'connections_screen.dart';

/// Connect: people, not trips.
///
/// Lokesh, 8 Oct 2026: Connect is for finding who's going your way and
/// who's online now, and for connecting with one person at a time - a
/// request they accept or decline - with your connections and requests
/// (and how many) one tap away. Trips live on Home: "This weekend" and
/// its See all (OpenTripsScreen), so they're not repeated here.
///
/// Everyone listed has the Verified tick and lets others find them
/// (Privacy & Security). Male / Female / Prefer not to say use the
/// gender staff confirmed. One search box finds a place (who's going
/// there), a name or a Batasari ID; people online now show first, with a
/// green dot, and Online now shows only them.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _searchText = TextEditingController();
  Timer? _typing;

  /// What's searched for - a place, a name or a Batasari ID - or empty
  /// for everyone going anywhere.
  String _query = "";

  /// "man", "woman", "unspecified", or null for everyone.
  String? _gender;
  bool _onlineOnly = false;

  /// Null while loading.
  List<ConnectPerson>? _people;
  String? _error;

  /// Travellers whose name or Batasari ID matches the search; null when
  /// it isn't one (too short) or while it's being looked up.
  List<TravellerCard>? _named;
  bool _namesLoading = false;

  /// "7009FEBD": eight letters and numbers that can only be an ID.
  static final _batasariId = RegExp(r"^[0-9a-fA-F]{8}$");

  bool get _isId => _batasariId.hasMatch(_query);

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
    _typing?.cancel();
    _searchText.dispose();
    super.dispose();
  }

  Future<void> _loadAll() =>
      Future.wait([_loadPeople(), _loadNames(), _loadMine(), _loadHeading()]);

  void _typed(String text) {
    setState(() {});
    _typing?.cancel();
    _typing = Timer(TravellerSearchResults.pause, () {
      final query = text.trim();
      if (query == _query) return;
      setState(() => _query = query);
      _loadPeople();
      _loadNames();
    });
  }

  void _clear() {
    _typing?.cancel();
    _searchText.clear();
    setState(() => _query = "");
    _loadPeople();
    _loadNames();
  }

  Future<void> _loadPeople() async {
    final query = _query;

    setState(() {
      _people = null;
      _error = null;
    });

    // An ID is nobody's destination.
    if (_isId) {
      setState(() => _people = const []);
      return;
    }

    try {
      final people = await ConnectService.people(
        place: query.isEmpty ? null : query,
        gender: _gender,
        onlineOnly: _onlineOnly,
      );

      if (mounted && query == _query) setState(() => _people = people);
    } catch (_) {
      if (mounted && query == _query) {
        setState(() {
          _people = const [];
          _error = "Couldn't load travellers. Pull down to try again.";
        });
      }
    }
  }

  /// Name or Batasari ID matches, when what's typed could be one.
  Future<void> _loadNames() async {
    final query = _query;

    if (!TravellerSearchService.canSearch(query)) {
      setState(() {
        _named = null;
        _namesLoading = false;
      });
      return;
    }

    setState(() => _namesLoading = true);

    List<TravellerCard> found = const [];

    try {
      found = await TravellerSearchService.search(query);
    } catch (_) {
      // Signed out or offline: the place results still show.
    }

    if (!mounted || query != _query) return;

    setState(() {
      _named = found;
      _namesLoading = false;
    });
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
            TextField(
              controller: _searchText,
              onChanged: _typed,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: "Search a place, name or Batasari ID",
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchText.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: "Clear",
                        icon: const Icon(Icons.close),
                        onPressed: _clear,
                      ),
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

  /// All, Male, Female, Prefer not to say - by the gender staff
  /// confirmed - and Online now.
  Widget _filters() {
    Widget chip(String label, String? value) {
      final selected = _gender == value;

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
          onSelected: (_) {
            setState(() => _gender = value);
            _loadPeople();
          },
        ),
      );
    }

    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          chip("All", null),
          chip("Male", "man"),
          chip("Female", "woman"),
          chip("Prefer not to say", "unspecified"),
          FilterChip(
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
            selectedColor: const Color(0xFFCDEFE0),
            labelStyle: TextStyle(
              color: _onlineOnly ? AppTheme.success : AppTheme.ink,
              fontWeight: FontWeight.w600,
            ),
            backgroundColor: Colors.white,
            side: BorderSide(
              color: _onlineOnly ? AppTheme.success : Colors.grey.shade300,
            ),
            onSelected: (value) {
              setState(() => _onlineOnly = value);
              _loadPeople();
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _results() {
    final people = _people;
    final named = _named;

    if (people == null || (_namesLoading && named == null)) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: 40),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }

    if (_error != null && (named == null || named.isEmpty)) {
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

    if (people.isEmpty && (named == null || named.isEmpty)) return [_empty()];

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 12, top: 4),
      child: Text(
        text,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
    );

    return [
      if (people.isNotEmpty) ...[
        heading(
          _query.isNotEmpty
              ? "${people.length} going to $_query"
              : _onlineOnly
              ? "${people.length} online now"
              : people.length == 1
              ? "1 traveller on the move"
              : "${people.length} travellers on the move",
        ),
        for (final p in people)
          ConnectPersonTile(
            key: ValueKey(p.id),
            person: p,
            onChanged: _changed,
          ),
      ],
      if (named != null && named.isNotEmpty) ...[
        const SizedBox(height: 8),
        heading(_isId ? "Batasari ID $_query" : "Named \"$_query\""),
        for (final t in named) TravellerTile(traveller: t),
      ],
    ];
  }

  Widget _empty() {
    final place = _query.isEmpty || _isId ? null : _query;

    return Padding(
      padding: const EdgeInsets.only(top: 30),
      child: Column(
        children: [
          Icon(Icons.travel_explore, size: 52, color: Colors.grey.shade400),
          const SizedBox(height: 14),
          Text(
            _isId
                ? "No traveller has the Batasari ID $_query"
                : place != null
                ? "No one found for \"$place\""
                : _onlineOnly
                ? "Nobody's online right now"
                : "Nobody's shared where they're going yet",
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            _isId
                ? "Check the ID - it's on their profile, under their name."
                : place != null
                ? "If it's a place, say you're going, and travellers who plan "
                      "the same trip will find you."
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
          if (!_isId)
            ElevatedButton.icon(
              onPressed: () => _editHeading(place: place),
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
