import 'dart:async';

import 'package:flutter/material.dart';

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../services/connect_service.dart';
import '../../services/traveller_search_service.dart';
import '../../services/verified_gate.dart';
import '../../services/premium_gate.dart';
import '../../widgets/connect_person_tile.dart';
import '../../widgets/heading_sheet.dart';
import '../../widgets/look_widgets.dart';
import '../../widgets/place_image.dart';
import '../../widgets/scam_alert.dart';
import '../../widgets/traveller_search.dart';
import '../../widgets/verify_banner.dart';
import 'connections_screen.dart';
import '../../theme/look.dart';
import '../../theme/place_colours.dart';

/// Connect: people, not trips.
///
/// Lokesh, 8 Oct 2026: Connect is for finding who's going your way and
/// who's online now, and for connecting with one person at a time - a
/// request they accept or decline - with your connections and requests
/// (and how many) one tap away. Trips live on Home: "This weekend" and
/// its See all (OpenTripsScreen), so they're not repeated here.
///
/// Everyone listed has the Verified tick and lets others find them
/// (Privacy & Security). One search box finds a place (who's going
/// there), a name or a Batasari ID; people online now show first, with a
/// green dot, and Online now shows only them.
///
/// Who sees you (Lokesh: women feel unsafe when men can see them): All,
/// or only your own group - Women, or Prefer not to say, the group staff
/// confirmed. Men have no own group (Lokesh, 2026-10-14): they see and
/// are seen in All. In your own group you see only them and only they
/// see you; the choice is saved until you change it, and a woman's first
/// visit starts on Women. Someone there can still be found by their
/// exact name or Batasari ID.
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

  /// Your saved choice: only your own group (true), or All.
  ConnectMode _mode = const ConnectMode(own: false);
  bool _onlineOnly = false;

  /// Premium filters (v19): a language they speak, and an age range.
  String? _language;
  ({int min, int? max, String label})? _age;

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

  /// All at once: who's listed is decided by the saved choice on the
  /// server, so the list needn't wait for the chips.
  Future<void> _loadAll() async {
    await Future.wait([
      _loadMode(),
      _loadPeople(),
      _loadNames(),
      _loadMine(),
      _loadHeading(),
    ]);
  }

  Future<void> _loadMode() async {
    final mode = await ConnectService.myMode();
    if (!mounted) return;
    setState(() => _mode = mode);

    // A woman's first visit starts on Women: only women see her until
    // she taps All, as the line under the chips says.
    if (mode.group == "woman" &&
        !mode.own &&
        await ConnectService.womenStartPending()) {
      if (mounted && await _chooseOwn(true)) {
        await ConnectService.markWomenStartDone();
      }
    }
  }

  /// False when it couldn't be changed (a message says why).
  Future<bool> _chooseOwn(bool own) async {
    if (own == _mode.own) return true;

    final before = _mode;
    setState(() => _mode = ConnectMode(own: own, group: before.group));

    try {
      await ConnectService.setOwnOnly(own);
    } on ConnectException catch (e) {
      if (!mounted) return false;
      setState(() => _mode = before);

      final cause = e.cause;
      if (cause is PostgrestException &&
          await VerifiedGate.handleConnectError(context, cause)) {
        return false;
      }

      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(e.message)));
      }
      return false;
    }

    await _loadPeople();
    return true;
  }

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
        onlineOnly: _onlineOnly,
        language: _language,
        minAge: _age?.min,
        maxAge: _age?.max,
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
      backgroundColor: context.look.canvas,
      // The page's own title, not a second bar under the app's.
      body: RefreshIndicator(
        onRefresh: _loadAll,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
          children: [
            const LookPageTitle("Connect", padding: EdgeInsets.only(top: 8)),
            const VerifyBanner(margin: EdgeInsets.only(top: 14)),
            const SizedBox(height: 14),
            _headingCard(),
            const SizedBox(height: 14),
            _counts(),
            const SizedBox(height: 18),
            LookSearchField(
              controller: _searchText,
              hint: "Search a place, name or Batasari ID",
              showClear: _searchText.text.isNotEmpty,
              onChanged: _typed,
              onClear: _clear,
            ),
            const SizedBox(height: 14),
            _filters(),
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

    final l = context.look;

    Widget card({
      required IconData icon,
      required String label,
      required int count,
      required bool alert,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: LookCard(
          onTap: onTap,
          radius: 22,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 22, color: l.navy),
                  const Spacer(),
                  // Vermilion when someone is waiting for an answer.
                  Container(
                    height: 26,
                    constraints: const BoxConstraints(minWidth: 26),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: alert ? l.accent : l.wash,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      "$count",
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: alert ? l.onAccent : l.navy,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(label, style: LookText.heading(17.5, color: l.ink)),
            ],
          ),
        ),
      );
    }

    // Side by side, the same height even when a name wraps at large text.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          card(
            icon: Icons.people_alt_outlined,
            label: "My connections",
            count: connected,
            alert: false,
            onTap: _openConnections,
          ),
          const SizedBox(width: 12),
          card(
            icon: Icons.mark_email_unread_outlined,
            label: "Requests",
            count: asked,
            alert: asked > 0,
            onTap: () => _openConnections(requests: true),
          ),
        ],
      ),
    );
  }

  /// Where you're going next - what others going the same way see. In
  /// the place's colour, its photo fading in, once there is one; deep
  /// navy until then.
  Widget _headingCard() {
    final heading = _heading;
    final line = heading == null
        ? null
        : headingLine(heading.place, heading.from, heading.until);
    final place = line == null ? null : heading!.place.trim();
    final dates = line == null
        ? ""
        : headingDates(heading!.from, heading.until);
    final soft = Colors.white.withValues(alpha: 0.88);

    return Material(
      color: place == null
          ? context.look.brand
          : placeColour(PlaceImage.guideFor(place)?.name ?? place),
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _editHeading(),
        child: Stack(
          children: [
            if (place != null)
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: 180,
                child: ShaderMask(
                  shaderCallback: (rect) => const LinearGradient(
                    colors: [Colors.transparent, Colors.black],
                    stops: [0, 0.6],
                  ).createShader(rect),
                  blendMode: BlendMode.dstIn,
                  child: PlaceImage(place: place),
                ),
              )
            else
              Positioned(
                right: -16,
                bottom: -26,
                child: Icon(
                  Icons.flight_takeoff,
                  size: 130,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: ConstrainedBox(
                // Clear of the photo.
                constraints: BoxConstraints(
                  maxWidth: place == null ? double.infinity : 200,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CapsLabel("Your next trip", color: soft),
                    const SizedBox(height: 8),
                    Text(
                      place ?? "Where are you going next?",
                      style: LookText.heading(
                        24,
                        color: Colors.white,
                        height: 1.12,
                      ),
                    ),
                    if (dates.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        dates,
                        style: LookText.heading(18, color: Colors.white),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      line == null
                          ? "Add it so travellers going the same way can "
                                "find you."
                          : "Travellers going the same way can find you.",
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.4,
                        color: soft,
                      ),
                    ),
                    const SizedBox(height: 14),
                    GlassPill(
                      line == null ? "Add" : "Change",
                      icon: line == null ? Icons.add : Icons.edit_outlined,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const _languages = [
    "Telugu", "Hindi", "English", "Tamil", "Kannada", "Malayalam",
    "Marathi", "Bengali", "Gujarati", "Odia", "Punjabi", "Urdu",
  ];

  static const _ages = [
    (min: 18, max: 24, label: "18-24"),
    (min: 25, max: 34, label: "25-34"),
    (min: 35, max: 44, label: "35-44"),
    (min: 45, max: null, label: "45+"),
  ];

  /// A Premium filter: the crown says so; for anyone else a tap shows
  /// what Premium includes instead of the choices.
  Widget _premiumChip(String label, bool selected, Future<void> Function() onTap) {
    final l = context.look;

    return FilterChip(
      avatar: Icon(Icons.workspace_premium, size: 16, color: l.gold),
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      selectedColor: l.gold.withValues(alpha: 0.16),
      labelStyle: TextStyle(color: l.ink, fontWeight: FontWeight.w600),
      side: BorderSide(color: selected ? l.gold : l.rule),
      onSelected: (_) => onTap(),
    );
  }

  Future<bool> _premiumFilters() => PremiumGate.require(
    context,
    feature: "filter travellers by language and age",
    benefit: "Find people who speak your language, in the age group you want.",
  );

  Future<void> _pickLanguage() async {
    if (!await _premiumFilters() || !mounted) return;

    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text("People who speak")),
            ListTile(title: const Text("Any language"), onTap: () => Navigator.pop(sheet, "")),
            for (final language in _languages)
              ListTile(
                title: Text(language),
                trailing: _language == language ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(sheet, language),
              ),
          ],
        ),
      ),
    );

    if (picked == null || !mounted) return;

    setState(() => _language = picked.isEmpty ? null : picked);
    _loadPeople();
  }

  Future<void> _pickAge() async {
    if (!await _premiumFilters() || !mounted) return;

    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text("Age")),
            ListTile(title: const Text("Any age"), onTap: () => Navigator.pop(sheet, "")),
            for (final age in _ages)
              ListTile(
                title: Text(age.label),
                trailing: _age?.label == age.label ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(sheet, age.label),
              ),
          ],
        ),
      ),
    );

    if (picked == null || !mounted) return;

    setState(() {
      _age = picked.isEmpty ? null : _ages.firstWhere((a) => a.label == picked);
    });
    _loadPeople();
  }

  /// All, or your own group - and Online now. A line under them says
  /// who can see you.
  Widget _filters() {
    final group = _mode.group;
    // Men have no own group: All and Online now only.
    final ownLabel = switch (group) {
      "woman" => "Women",
      "unspecified" => "Prefer not to say",
      _ => null,
    };

    final l = context.look;

    Widget chip(String label, bool own) {
      final selected = _mode.own == own;

      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: selected,
          showCheckmark: false,
          labelStyle: TextStyle(
            color: selected ? l.onNavy : l.ink,
            fontWeight: FontWeight.w600,
          ),
          onSelected: (_) => _chooseOwn(own),
        ),
      );
    }

    final note = switch ((group, _mode.own && ownLabel != null)) {
      (null, _) => "Get the Verified tick to choose who sees you.",
      ("woman", true) =>
        "Only women can see you. Tap All to be seen by everyone.",
      ("woman", false) =>
        "Everyone can see you. Tap Women so only women can see you.",
      ("unspecified", true) =>
        "Only people who chose Prefer not to say can see you. Tap All to "
            "be seen by everyone.",
      ("unspecified", false) =>
        "Everyone can see you. Tap Prefer not to say so only they can see "
            "you.",
      _ => "Everyone can see you, except women who choose to see only women.",
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 42,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              chip("All", false),
              if (ownLabel != null) chip(ownLabel, true),
              FilterChip(
                avatar: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: l.success,
                    shape: BoxShape.circle,
                  ),
                ),
                label: const Text("Online now"),
                selected: _onlineOnly,
                showCheckmark: false,
                selectedColor: l.success.withValues(alpha: 0.16),
                labelStyle: TextStyle(
                  color: _onlineOnly ? l.success : l.ink,
                  fontWeight: FontWeight.w600,
                ),
                side: BorderSide(color: _onlineOnly ? l.success : l.rule),
                onSelected: (value) {
                  setState(() => _onlineOnly = value);
                  _loadPeople();
                },
              ),
              const SizedBox(width: 8),
              _premiumChip(_language ?? "Language", _language != null, _pickLanguage),
              const SizedBox(width: 8),
              _premiumChip(_age?.label ?? "Age", _age != null, _pickAge),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                _mode.own && ownLabel != null
                    ? Icons.lock_outline
                    : Icons.visibility_outlined,
                size: 15,
                color: l.soft,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(note, style: LookText.hint(color: l.soft, size: 14)),
            ),
          ],
        ),
      ],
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
            style: TextStyle(color: context.look.soft),
          ),
        ),
      ];
    }

    if (people.isEmpty && (named == null || named.isEmpty)) return [_empty()];

    Widget heading(String text) => LookSection(
      title: text,
      padding: const EdgeInsets.fromLTRB(0, 22, 0, 14),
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
        heading(_isId ? "Batasari ID $_query" : "Named \"$_query\""),
        for (final t in named) TravellerTile(traveller: t),
      ],
    ];
  }

  Widget _empty() {
    final place = _query.isEmpty || _isId ? null : _query;

    return Padding(
      padding: const EdgeInsets.only(top: 34),
      child: Column(
        children: [
          Icon(Icons.travel_explore, size: 52, color: context.look.faint),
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
            style: LookText.heading(21, color: context.look.ink),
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
              fontSize: 13.5,
              height: 1.5,
              color: context.look.soft,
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
