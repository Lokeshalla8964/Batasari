import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../data/day_activities.dart';
import '../../data/day_ideas.dart';
import '../../data/india_places.dart';
import '../../models/companion_trip_model.dart';
import '../../models/day_plan_model.dart';
import '../../services/auth_service.dart';
import '../../services/companion_trip_service.dart';
import '../../services/day_plan_service.dart';
import '../../services/nearby_service.dart';
import '../../services/user_location.dart';
import '../../services/verified_gate.dart';
import '../../theme/look.dart';
import '../../widgets/count_picker.dart';
import '../../widgets/day_stops.dart';
import '../../widgets/look_page.dart';
import '../../widgets/trip_safety.dart';
import '../explore/companion_trip_detail_screen.dart';
import '../explore/create_companion_trip_screen.dart';
import '../premium/premium_upsell_dialog.dart';
import 'place_picker_sheet.dart';
import 'plan_invite_sheet.dart';
import '../../widgets/today_plans.dart';

/// Plan a day out with as many stops as the day holds (Lokesh, 19-20 Oct
/// 2026; the pictures in build/tmp/samples-2026-10-18 and -19):
///
/// 1. Tick what you'll do - in the order you tick - from chips that show
///    only what's really in the city, or search for anything else, or
///    add your own words.
/// 2. Your day in order: a time and a real place for each stop (several
///    to choose from, each with its own website or WhatsApp), the time
///    it takes between them, and a warning when a stop leaves no time.
/// 3. Who can join: public (anyone can find it and ask - for the whole
///    day or some stops) or private (only people invited: family,
///    friends, colleagues).
class DayPlanBuilderScreen extends StatefulWidget {
  const DayPlanBuilderScreen({
    super.key,
    this.existing,
    this.initialActivity,
    this.initialPlace,
  });

  /// A day plan with stops, to change.
  final CompanionTrip? existing;

  /// Started from a place (Near you > Fun): its activity, and the place.
  final String? initialActivity;
  final LivePlace? initialPlace;

  @override
  State<DayPlanBuilderScreen> createState() => _DayPlanBuilderScreenState();
}

class _DayPlanBuilderScreenState extends State<DayPlanBuilderScreen> {
  int _step = 0;

  String _city = "";
  double? _cityLat;
  double? _cityLng;
  DateTime _date = CompanionTripService.todayInIndia;

  /// The day's stops, in order. Ticking a chip adds one; unticking takes
  /// it away.
  final List<DayStop> _stops = [];

  /// Near you's lists around the city, for which chips show (null while
  /// unknown - then every chip shows).
  final Map<String, List<LivePlace>?> _lists = {
    "fun": null,
    "town": null,
    "sights": null,
  };

  /// Lists that came back short because the map was busy: no sign that a
  /// kind of place isn't in the city, so they hide no chip (they hid
  /// go-karting).
  final Set<String> _partial = {};

  /// The lists as the chips read them: a partial one is as good as
  /// unknown.
  Map<String, List<LivePlace>?> get _chipLists => {
    for (final e in _lists.entries)
      e.key: _partial.contains(e.key) ? null : e.value,
  };

  /// A ready-made day's stops still looking for their place.
  final Set<DayStop> _finding = {};

  bool _private = false;
  String? _withWho;
  String _whoCanJoin = "anyone";
  int _spots = 5;
  bool _premium = false;
  final _title = TextEditingController();

  bool _saving = false;
  String? _error;

  static const int _freeSpots = 15;
  static const int _premiumSpots = 99;

  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();

    final existing = widget.existing;

    if (existing != null) {
      _city = existing.city;
      _date = existing.tripDate;
      _stops.addAll(existing.stops);
      _private = existing.isPrivate;
      _withWho = existing.withWho;
      _whoCanJoin = existing.whoCanJoin;
      _spots = existing.spotsTotal;
      _title.text = existing.notes ?? "";
      final place = IndiaPlaceIndex.named(existing.city);
      _cityLat = place?.lat;
      _cityLng = place?.lng;
    } else {
      _cityFromHere();

      // Where the phone is may come a moment later: the city then, unless
      // one was chosen by hand.
      if (_city.isEmpty) {
        UserLocation.position.addListener(_locationCame);
        UserLocation.refreshIfOlderThan(const Duration(minutes: 10));
      }

      final activity = widget.initialActivity;
      if (activity != null) {
        final place = widget.initialPlace;
        _stops.add(
          DayStop(
            activity: activity,
            placeName: place?.name,
            placeLat: place?.lat,
            placeLng: place?.lng,
            placeRef: place == null ? null : _refOf(place.id),
            startTime: timeOfDay(10 * 60),
          ),
        );
      }
    }

    _loadLists();
    AuthService.isPremium().then((p) {
      if (mounted) setState(() => _premium = p);
    });
  }

  @override
  void dispose() {
    UserLocation.position.removeListener(_locationCame);
    _title.dispose();
    super.dispose();
  }

  /// The city the phone is in (or near), if known.
  bool _cityFromHere() {
    final here = UserLocation.position.value;
    final city = here == null ? null : nearestIndiaCity(here.lat, here.lng);
    if (city == null) return false;

    _city = city.name;
    _cityLat = city.lat;
    _cityLng = city.lng;
    return true;
  }

  void _locationCame() {
    UserLocation.position.removeListener(_locationCame);
    if (!mounted || _city.isNotEmpty || !_cityFromHere()) return;

    setState(() {});
    _loadLists();
  }

  static String? _refOf(String id) =>
      RegExp(r"^((node|way|relation)/\d+|wikidata/Q\d+)$").hasMatch(id)
      ? id
      : null;

  /// Fun, Town and Sights around the city: which chips to show.
  Future<void> _loadLists() async {
    final lat = _cityLat;
    final lng = _cityLng;
    if (lat == null || lng == null) return;

    await NearbyService.restore();

    for (final category in _lists.keys.toList()) {
      final kept = NearbyService.peek(lat: lat, lng: lng, category: category);
      if (kept != null) _lists[category] = kept.places;

      unawaited(
        NearbyService.fetch(lat: lat, lng: lng, category: category).then((r) {
          if (!mounted || lat != _cityLat || r == null) return;
          setState(() {
            _lists[category] = r.places;
            r.partial ? _partial.add(category) : _partial.remove(category);
          });
        }),
      );
    }

    // Lists no chip waits on - lunch places, temples - fetched now too, so
    // "Pick a place" opens on them (Lokesh, 24 Oct 2026: "pick a place
    // was also slow").
    unawaited(
      NearbyService.prefetch(
        lat: lat,
        lng: lng,
        categories: const ["food", "temples"],
      ),
    );

    if (mounted) setState(() {});
  }

  // ------------------------------------------------------------
  // Step 1: ticking
  // ------------------------------------------------------------

  int _indexOf(String activity) =>
      _stops.indexWhere((s) => s.activity == activity);

  void _toggle(String activity) {
    setState(() {
      final at = _indexOf(activity);
      if (at >= 0) {
        _stops.removeAt(at);
      } else {
        _addStop(DayStop(activity: activity));
      }
    });
  }

  /// A stop at the end of the day, two hours after the one before (or
  /// mid-morning, first).
  void _addStop(DayStop stop) {
    final before = _stops.isEmpty ? null : minutesOfDay(_stops.last.startTime);
    final start = before == null
        ? (stop.activity == "Breakfast" ? 8 * 60 + 30 : 10 * 60)
        : before + 120;

    _stops.add(
      stop.startTime == null
          ? stop.copyWith(startTime: timeOfDay(start))
          : stop,
    );
  }

  Future<void> _pickCity() async {
    final picked = await showModalBottomSheet<IndiaPlace>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.look.canvas,
      builder: (_) => const _CityPicker(),
    );

    if (picked == null || !mounted) return;

    setState(() {
      _city = picked.name;
      _cityLat = picked.lat;
      _cityLng = picked.lng;
      for (final k in _lists.keys.toList()) {
        _lists[k] = null;
      }
      _partial.clear();
    });

    _loadLists();
  }

  Future<void> _search() async {
    final picked = await showModalBottomSheet<DayStop>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.look.canvas,
      builder: (_) => _SearchSheet(
        city: _city.isEmpty ? "your city" : _city,
        lists: _lists,
        ticked: {for (final s in _stops) s.activity},
      ),
    );

    if (picked == null || !mounted) return;

    setState(() {
      if (picked.placeName == null && _indexOf(picked.activity) >= 0) {
        _stops.removeAt(_indexOf(picked.activity));
      } else {
        _addStop(picked);
      }
    });
  }

  // ------------------------------------------------------------
  // Step 2: the day
  // ------------------------------------------------------------

  Future<void> _pickDate() async {
    final today = CompanionTripService.todayInIndia;
    final picked = await showDatePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 180)),
      initialDate: _date.isBefore(today) ? today : _date,
    );

    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime(int i) async {
    final m = minutesOfDay(_stops[i].startTime) ?? 10 * 60;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
    );

    if (picked == null) return;

    setState(() {
      _stops[i] = _stops[i].copyWith(
        startTime: timeOfDay(picked.hour * 60 + picked.minute),
      );
    });
  }

  Future<void> _pickPlace(int i) async {
    // Near the stop before, when it has a place; otherwise the city.
    DayStop? before;
    for (var j = i - 1; j >= 0; j--) {
      if (_stops[j].hasPlace) {
        before = _stops[j];
        break;
      }
    }

    final lat = before?.placeLat ?? _cityLat;
    final lng = before?.placeLng ?? _cityLng;

    if (lat == null || lng == null) {
      setState(() => _error = "Choose the city first, at the top of step 1.");
      return;
    }

    final picked = await showPlacePicker(
      context,
      stop: _stops[i],
      lat: lat,
      lng: lng,
      near: before?.where ?? _city,
    );

    if (picked != null && mounted) setState(() => _stops[i] = picked);
  }

  String _spanLine() {
    final times = [
      for (final s in _stops) minutesOfDay(s.startTime),
    ].whereType<int>().toList();
    if (times.isEmpty) return "";

    final last = times.reduce((a, b) => a > b ? a : b);
    return "${timeOfDay(times.reduce((a, b) => a < b ? a : b))} to about ${timeOfDay(last + 120)}";
  }

  // ------------------------------------------------------------
  // Posting
  // ------------------------------------------------------------

  Future<void> _setSpots(int n) async {
    if (n > _freeSpots && !_premium) {
      setState(() => _spots = _freeSpots);
      await PremiumUpsellDialog.show(context);
      if (!mounted) return;
      final premium = await AuthService.isPremium();
      if (!mounted || !premium) return;
      setState(() => _premium = true);
    }

    setState(() => _spots = n);
  }

  Future<void> _post() async {
    if (_stops.isEmpty) return;

    if (_private && _withWho == null) {
      setState(
        () => _error =
            "Say who it's with - family, friends, colleagues or other.",
      );
      return;
    }

    if (!_editing && !await TripSafetyGate.ensureReady(context)) return;
    if (!mounted) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    final first = _stops.first;
    final firstKnown = CompanionTrip.activities.contains(first.activity)
        ? first.activity
        : "Something else";
    final existing = widget.existing;
    String? id = existing?.id;

    if (existing != null) {
      final ok = await CompanionTripService.update(
        tripId: existing.id,
        city: _city,
        destination: first.placeName ?? _city,
        tripDate: _date,
        notes: _title.text.trim(),
        transportCost: 0,
        hotelCost: 0,
        spotsTotal: _spots < existing.spotsFilled
            ? existing.spotsFilled
            : _spots,
        whoCanJoin: _private ? "anyone" : _whoCanJoin,
        activity: firstKnown,
        startTime: first.startTime,
        visibility: _private ? "private" : "public",
        withWho: _private ? _withWho : null,
      );
      if (!ok) id = null;
    } else {
      id = await CompanionTripService.create(
        category: CompanionTrip.cityPlansCategory,
        city: _city,
        destination: first.placeName ?? _city,
        tripDate: _date,
        notes: _title.text.trim(),
        transportCost: 0,
        hotelCost: 0,
        spotsTotal: _spots,
        whoCanJoin: _private ? "anyone" : _whoCanJoin,
        activity: firstKnown,
        startTime: first.startTime,
        visibility: _private ? "private" : "public",
        withWho: _private ? _withWho : null,
      );
    }

    if (!mounted) return;

    if (id == null) {
      setState(() => _saving = false);

      if (!_editing &&
          await VerifiedGate.handleConnectError(
            context,
            CompanionTripService.lastError,
          )) {
        return;
      }
      if (!mounted) return;

      final failure = CompanionTripService.lastError;
      final duplicate =
          failure is PostgrestException &&
          (failure.hint == "duplicate_trip" || failure.code == "23505");

      setState(
        () => _error = duplicate
            ? "You've already posted a plan for this day - it's in My trips."
            : "Couldn't save your plan. Please try again.",
      );
      return;
    }

    final why = await DayPlanService.saveStops(id, _stops);

    if (!mounted) return;

    if (why != null) {
      // A new plan without its stops would be half a plan: take it back.
      if (!_editing) await CompanionTripService.delete(id);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = why;
      });
      return;
    }

    setState(() => _saving = false);
    TodayPlans.reload.value++;

    final title = _title.text.trim().isNotEmpty
        ? _title.text.trim()
        : "A day out in $_city";

    if (_private && !_editing) {
      await showPlanInvites(context, tripId: id, title: title);
      if (!mounted) return;
    }

    if (_editing) {
      Navigator.pop(context, true);
      return;
    }

    final view = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => AlertDialog(
        icon: Icon(Icons.check_circle, color: context.look.success, size: 48),
        title: const Text("Plan posted"),
        content: Text(
          _private
              ? "Your day is saved. Only the people you invite can see it - "
                    "you'll find it in My trips."
              : "Your day is live. People can ask to join all of it or some "
                    "stops - you'll get a notification.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text("Done"),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text("View it"),
          ),
        ],
      ),
    );

    if (!mounted) return;

    if (view == true) {
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => CompanionTripDetailScreen(tripId: id!),
        ),
        result: true,
      );
      return;
    }

    Navigator.pop(context, true);
  }

  // ------------------------------------------------------------
  // Building
  // ------------------------------------------------------------

  void _next() {
    setState(() {
      _error = null;

      if (_step == 0 && _city.trim().isEmpty) {
        _error = "Choose the city first.";
        return;
      }

      if (_step < 2) _step++;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => _step--);
      },
      child: Scaffold(
        appBar: const LookBar(),
        body: Column(
          children: [
            Expanded(
              child: switch (_step) {
                0 => _tickStep(),
                1 => _dayStep(),
                _ => _whoStep(),
              },
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                child: Text(
                  _error!,
                  style: TextStyle(color: context.look.danger, fontSize: 13),
                ),
              ),
            _bar(),
          ],
        ),
      ),
    );
  }

  Widget _bar() {
    final l = context.look;
    final (title, line, action) = switch (_step) {
      0 => (
        _stops.isEmpty
            ? "Tick what you'll do"
            : "${_stops.length} ${_stops.length == 1 ? "thing" : "things"} ticked",
        _stops.map((s) => s.activity).join(" → "),
        _stops.isEmpty ? null : _next,
      ),
      1 => (
        "${_stops.length} ${_stops.length == 1 ? "stop" : "stops"}",
        _spanLine(),
        _stops.isEmpty ? null : _next,
      ),
      _ => (
        _private
            ? "Private${_withWho == null ? "" : " · ${_label(_withWho!)}"}"
            : "Public",
        _private ? "Only the people you invite" : "Anyone can ask to join",
        _saving ? null : _post,
      ),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: l.surface,
        border: Border(top: BorderSide(color: l.rule)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: l.ink,
                      ),
                    ),
                    if (line.isNotEmpty)
                      Text(
                        line,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: l.soft),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                onPressed: action,
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        _step == 2
                            ? (_editing ? "Save changes" : "Post my day")
                            : "Next",
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _label(String withWho) => switch (withWho) {
    "family" => "Family",
    "friends" => "Friends",
    "colleagues" => "Colleagues",
    _ => "Other",
  };

  Widget _tickStep() {
    final l = context.look;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      children: [
        InkWell(
          onTap: _pickCity,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.place_outlined, size: 15, color: l.accent),
                const SizedBox(width: 4),
                Text(
                  _city.isEmpty ? "CHOOSE YOUR CITY" : _city.toUpperCase(),
                  style: TextStyle(
                    fontSize: 12,
                    letterSpacing: 1.4,
                    fontWeight: FontWeight.w700,
                    color: l.accent,
                  ),
                ),
                Icon(Icons.expand_more, size: 18, color: l.accent),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          _editing ? "Change your day" : "Plan a day out",
          style: LookText.heading(30),
        ),
        const SizedBox(height: 10),
        InkWell(
          onTap: _search,
          borderRadius: BorderRadius.circular(99),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: l.surface,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: l.rule),
            ),
            child: Row(
              children: [
                Icon(Icons.search, size: 18, color: l.soft),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "Search anything - boating, snow park, biryani…",
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, color: l.faint),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!_editing) _ideas(),
        for (final (group, items) in DayActivities.groups) ...[
          if (items.any(_shows)) ...[
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 8),
              child: Text(
                group.toUpperCase(),
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.w600,
                  color: l.soft,
                ),
              ),
            ),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final a in items)
                  if (_shows(a)) _chip(a),
              ],
            ),
          ],
        ],
        // Own words and searched places, ticked but not chips.
        if (_stops.any((s) => !DayActivities.all.contains(s.activity))) ...[
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 8),
            child: Text(
              "YOUR OWN",
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 1.4,
                fontWeight: FontWeight.w600,
                color: l.soft,
              ),
            ),
          ),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final s in _stops)
                if (!DayActivities.all.contains(s.activity)) _chip(s.activity),
            ],
          ),
        ],
        const SizedBox(height: 12),
        Text(
          "Only things that are really in ${_city.isEmpty ? "the city" : _city} show. "
          "Not in the list? Search, or add your own.",
          style: TextStyle(fontSize: 12, color: l.soft),
        ),
      ],
    );
  }

  // ------------------------------------------------------------
  // Ready-made days
  // ------------------------------------------------------------

  /// Ready-made days to start from (Lokesh, 24 Oct 2026: "Plan a day for
  /// all those go-kartings, whatever in it, give them"): only those whose
  /// every stop is in the city.
  Widget _ideas() {
    final l = context.look;
    final lists = _chipLists;
    final ideas = [
      for (final idea in DayIdeas.all)
        if (DayIdeas.fits(idea, lists)) idea,
    ];

    if (ideas.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Text(
            "READY-MADE DAYS",
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 1.4,
              fontWeight: FontWeight.w600,
              color: l.soft,
            ),
          ),
        ),
        SizedBox(
          height: 112,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: ideas.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) => _ideaCard(ideas[i]),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          "Tap one: real places near you go in, each with its way to book. "
          "Change anything after.",
          style: TextStyle(fontSize: 12, color: l.soft),
        ),
      ],
    );
  }

  Widget _ideaCard(DayIdea idea) {
    final l = context.look;

    return SizedBox(
      width: 200,
      child: Material(
        color: l.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _useIdea(idea),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: l.rule),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: l.accent.withValues(
                          alpha: l.isDark ? 0.22 : 0.10,
                        ),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(idea.icon, size: 19, color: l.accent),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        idea.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: LookText.heading(16, color: l.ink),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  idea.line,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, height: 1.35, color: l.soft),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The day of [idea], straight to step 2, its stops filling with real
  /// places one after another - each near the stop before it, so lunch is
  /// by the go-kart track.
  Future<void> _useIdea(DayIdea idea) async {
    final lat = _cityLat;
    final lng = _cityLng;

    if (_city.isEmpty || lat == null || lng == null) {
      setState(() => _error = "Choose the city first, at the top.");
      return;
    }

    final before = List<DayStop>.of(_stops);
    final stops = [
      for (final (activity, at) in idea.stops)
        DayStop(activity: activity, startTime: timeOfDay(at)),
    ];
    final name = "${idea.title} in $_city";

    setState(() {
      _error = null;
      _stops
        ..clear()
        ..addAll(stops);
      _finding
        ..clear()
        ..addAll(stops);
      if (_title.text.trim().isEmpty) {
        _title.text = name.length <= 48 ? name : idea.title;
      }
      _step = 1;
    });

    // What was ticked before comes back with Undo.
    if (before.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Started from “${idea.title}”."),
          action: SnackBarAction(
            label: "Undo",
            onPressed: () {
              if (!mounted) return;
              setState(() {
                _stops
                  ..clear()
                  ..addAll(before);
                _finding.clear();
                _step = 0;
              });
            },
          ),
        ),
      );
    }

    var hereLat = lat;
    var hereLng = lng;
    final used = <String>{};

    for (final stop in stops) {
      final place = await DayIdeas.placeFor(
        stop.activity,
        lat: hereLat,
        lng: hereLng,
        used: used,
      );
      if (!mounted) return;

      // Changed or taken away meanwhile: left as it is now.
      final i = _stops.indexWhere((s) => identical(s, stop));

      setState(() {
        _finding.remove(stop);
        if (place != null && i >= 0) {
          _stops[i] = stop.copyWith(
            placeName: place.name,
            placeLat: place.lat,
            placeLng: place.lng,
            placeRef: _refOf(place.id),
          );
        }
      });

      if (place != null) {
        used.add(place.id);
        hereLat = place.lat;
        hereLng = place.lng;
      }
    }
  }

  /// A chip shows when its kind of place is in the city - or it's
  /// already ticked.
  bool _shows(String activity) =>
      _indexOf(activity) >= 0 || DayActivities.isThere(activity, _chipLists);

  Widget _chip(String activity) {
    final l = context.look;
    final at = _indexOf(activity);
    final on = at >= 0;

    return InkWell(
      onTap: () => _toggle(activity),
      borderRadius: BorderRadius.circular(99),
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 11, 6),
        decoration: BoxDecoration(
          color: on ? l.navy : l.surface,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: on ? l.navy : l.rule),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              on ? Icons.check_box : Icons.check_box_outline_blank,
              size: 17,
              color: on ? l.onNavy : l.faint,
            ),
            const SizedBox(width: 5),
            Text(
              activity,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: on ? l.onNavy : l.ink,
              ),
            ),
            if (DayActivities.fresh.contains(activity)) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: on
                      ? Colors.white24
                      : l.success.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  "NEW",
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                    color: on ? l.onNavy : l.success,
                  ),
                ),
              ),
            ],
            if (on) ...[
              const SizedBox(width: 6),
              CircleAvatar(
                radius: 9.5,
                backgroundColor: l.accent,
                child: Text(
                  "${at + 1}",
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dayStep() {
    final l = context.look;
    final dayName = const [
      "Monday",
      "Tuesday",
      "Wednesday",
      "Thursday",
      "Friday",
      "Saturday",
      "Sunday",
    ][_date.weekday - 1];
    final month = const [
      "Jan",
      "Feb",
      "Mar",
      "Apr",
      "May",
      "Jun",
      "Jul",
      "Aug",
      "Sep",
      "Oct",
      "Nov",
      "Dec",
    ][_date.month - 1];

    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      buildDefaultDragHandles: false,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("Your day", style: LookText.heading(30)),
          const SizedBox(height: 2),
          InkWell(
            onTap: _pickDate,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                "$dayName ${_date.day} $month · $_city · change the date",
                style: LookText.hint(size: 14, color: l.soft),
              ),
            ),
          ),
          Text(
            "Hold ⋮⋮ to move a stop. Pick a place for each - on the day it "
            "ticks itself when you get there.",
            style: TextStyle(fontSize: 12, color: l.soft),
          ),
          const SizedBox(height: 12),
        ],
      ),
      footer: Padding(
        padding: const EdgeInsets.only(top: 10, left: 62),
        child: OutlinedButton.icon(
          onPressed: _search,
          icon: const Icon(Icons.add, size: 18),
          label: const Text("Add another stop"),
        ),
      ),
      itemCount: _stops.length,
      onReorderItem: (from, to) {
        setState(() {
          final stop = _stops.removeAt(from);
          _stops.insert(to, stop);
        });
      },
      itemBuilder: (context, i) => _stopRow(i),
    );
  }

  Widget _stopRow(int i) {
    final l = context.look;
    final stop = _stops[i];
    final finding = _finding.contains(stop);
    final travel = i == 0 ? null : StopTravel.between(_stops[i - 1], stop);
    final gap = i == 0
        ? null
        : (minutesOfDay(stop.startTime) ?? 0) -
              (minutesOfDay(_stops[i - 1].startTime) ?? 0);
    final tight =
        travel != null &&
        travel.minutes > 0 &&
        gap != null &&
        gap < travel.minutes + 30;

    return Column(
      key: ValueKey("stop-$i-${stop.activity}-${stop.id}"),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (travel != null && travel.minutes > 0)
          Padding(
            padding: const EdgeInsets.only(left: 62, top: 2, bottom: 2),
            child: tight
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: l.gold.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      "Tight: about ${travel.minutes} min to get here - leave "
                      "by ${timeOfDay((minutesOfDay(stop.startTime) ?? 0) - travel.minutes)}",
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: l.gold,
                      ),
                    ),
                  )
                : Text(
                    "↓ ${travel.label}",
                    style: TextStyle(fontSize: 11.5, color: l.soft),
                  ),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: () => _pickTime(i),
              child: SizedBox(
                width: 64,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  // "10:00 AM" on one line, whatever the phone's text size.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      stop.startTime ?? "Time",
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: l.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: CircleAvatar(
                radius: 11,
                backgroundColor: l.navy,
                child: Text(
                  "${i + 1}",
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: l.onNavy,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                margin: const EdgeInsets.only(bottom: 4),
                padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                decoration: l.card(radius: 18),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(stop.activity, style: LookText.heading(16.5)),
                          const SizedBox(height: 3),
                          InkWell(
                            onTap:
                                DayActivities.sources.containsKey(
                                      stop.activity,
                                    ) ||
                                    stop.placeName != null
                                ? () => _pickPlace(i)
                                : null,
                            child: Row(
                              children: [
                                if (finding)
                                  const Padding(
                                    padding: EdgeInsets.all(1),
                                    child: SizedBox(
                                      width: 12,
                                      height: 12,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 1.6,
                                      ),
                                    ),
                                  )
                                else
                                  Icon(
                                    Icons.place_outlined,
                                    size: 14,
                                    color: l.soft,
                                  ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    finding
                                        ? "Finding a place…"
                                        : stop.placeName ??
                                              (DayActivities.sources
                                                      .containsKey(
                                                        stop.activity,
                                                      )
                                                  ? "Pick a place"
                                                  : "No place needed"),
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: stop.placeName == null
                                          ? l.accent
                                          : l.soft,
                                      fontWeight: stop.placeName == null
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ),
                                if (stop.placeName != null)
                                  Text(
                                    "Change",
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: l.accent,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          // The place's way to book - its booking page,
                          // website, WhatsApp or Google Maps - while the
                          // day is planned.
                          if (stop.hasPlace)
                            StopLinks(stop: stop, directions: false),
                        ],
                      ),
                    ),
                    // Side by side, so a stop stays two lines tall.
                    InkWell(
                      onTap: () => setState(() => _stops.removeAt(i)),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Icon(Icons.close, size: 18, color: l.faint),
                      ),
                    ),
                    ReorderableDragStartListener(
                      index: i,
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Icon(
                          Icons.drag_indicator,
                          size: 20,
                          color: l.faint,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _whoStep() {
    final l = context.look;

    Widget option(bool private, IconData icon, String title, String text) {
      final on = _private == private;

      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: InkWell(
          onTap: () => setState(() => _private = private),
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: l.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: on ? l.navy : l.rule,
                width: on ? 2 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  on ? Icons.radio_button_checked : Icons.radio_button_off,
                  color: on ? l.navy : l.faint,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(icon, size: 16, color: l.ink),
                          const SizedBox(width: 6),
                          Text(title, style: LookText.heading(18)),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        text,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: l.soft,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget pick(String label, bool on, VoidCallback onTap) => ChoiceChip(
      label: Text(label),
      selected: on,
      showCheckmark: false,
      selectedColor: l.navy,
      labelStyle: TextStyle(
        fontWeight: FontWeight.w600,
        color: on ? l.onNavy : l.ink,
      ),
      onSelected: (_) => onTap(),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      children: [
        Text("Who can join?", style: LookText.heading(30)),
        const SizedBox(height: 2),
        Text(
          "${_stops.length} ${_stops.length == 1 ? "stop" : "stops"} · $_city",
          style: LookText.hint(size: 14, color: l.soft),
        ),
        option(
          false,
          Icons.public,
          "Public",
          "Travellers nearby can find your day and ask to join - the whole day "
              "or only some stops. You decide who comes.",
        ),
        option(
          true,
          Icons.lock_outline,
          "Private",
          "Only the people you invite. It never shows in Explore, search or "
              "Connect.",
        ),
        if (_private) ...[
          const SizedBox(height: 16),
          Text("Who is it with?", style: LookText.heading(18)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (key, label) in const [
                ("family", "Family"),
                ("friends", "Friends"),
                ("colleagues", "Colleagues"),
                ("other", "Other"),
              ])
                pick(
                  label,
                  _withWho == key,
                  () => setState(() => _withWho = key),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            "After posting, invite your connections or share the plan's link.",
            style: TextStyle(fontSize: 12, color: l.soft),
          ),
        ] else ...[
          const SizedBox(height: 16),
          Text("Open to", style: LookText.heading(18)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final (key, label) in const [
                ("anyone", "Anyone"),
                ("women_only", "Women only"),
                ("men_only", "Men only"),
              ])
                pick(
                  label,
                  _whoCanJoin == key,
                  () => setState(() => _whoCanJoin = key),
                ),
            ],
          ),
        ],
        const SizedBox(height: 18),
        CountPicker(
          label: "How many can join?",
          value: _spots,
          min: 1,
          max: _premiumSpots,
          helperText: _premium
              ? "Up to $_premiumSpots with Premium."
              : "Up to $_freeSpots on a free account. Premium allows up to $_premiumSpots.",
          onChanged: _setSpots,
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _title,
          maxLength: 48,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: "Name your day (optional)",
            hintText: "A day in the Old City",
          ),
        ),
      ],
    );
  }
}

/// Choosing the plan's city from places across India.
class _CityPicker extends StatefulWidget {
  const _CityPicker();

  @override
  State<_CityPicker> createState() => _CityPickerState();
}

class _CityPickerState extends State<_CityPicker> {
  final _query = TextEditingController();
  List<IndiaPlace> _found = const [];

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: TextField(
                controller: _query,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  hintText: "Which city or place?",
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (q) => setState(
                  () => _found = [
                    for (final p in searchIndiaPlaces(q, limit: 12))
                      if (p.lat != null && p.lng != null) p,
                  ],
                ),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final p in _found)
                    ListTile(
                      leading: Icon(Icons.place_outlined, color: l.navy),
                      title: Text(p.name),
                      subtitle: Text(
                        [p.label, p.state]
                            .whereType<String>()
                            .where((s) => s.isNotEmpty)
                            .join(" · "),
                      ),
                      onTap: () => Navigator.pop(context, p),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Not in the list? Search for it": activities, real places in the
/// city (from the lists already in), or the traveller's own words.
class _SearchSheet extends StatefulWidget {
  const _SearchSheet({
    required this.city,
    required this.lists,
    required this.ticked,
  });

  final String city;
  final Map<String, List<LivePlace>?> lists;
  final Set<String> ticked;

  @override
  State<_SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<_SearchSheet> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// The activity a place counts as, from its kind - or its own name.
  static String _activityFor(LivePlace p) {
    for (final entry in DayActivities.sources.entries) {
      if (entry.value.$2.contains(p.kind)) return entry.key;
    }
    return p.name.length <= 40 ? p.name : p.name.substring(0, 40);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final q = _query.text.trim();
    final activities = DayActivities.search(q);
    final seen = <String>{};
    final places = q.length < 2
        ? const <LivePlace>[]
        : [
            for (final list in widget.lists.values)
              for (final p in list ?? const <LivePlace>[])
                if (p.name.toLowerCase().contains(q.toLowerCase()) &&
                    seen.add(p.id))
                  p,
          ];

    Widget head(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          letterSpacing: 1.4,
          fontWeight: FontWeight.w600,
          color: l.soft,
        ),
      ),
    );

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.86,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
              child: TextField(
                controller: _query,
                autofocus: true,
                maxLength: 40,
                decoration: const InputDecoration(
                  hintText: "Boating, snow park, biryani…",
                  prefixIcon: Icon(Icons.search),
                  counterText: "",
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  if (activities.isNotEmpty) head("Activities"),
                  for (final a in activities)
                    ListTile(
                      leading: Icon(
                        widget.ticked.contains(a)
                            ? Icons.check_box
                            : Icons.check_box_outline_blank,
                        color: l.navy,
                      ),
                      title: Text(a),
                      subtitle: Text(
                        widget.ticked.contains(a)
                            ? "Ticked - tap to untick"
                            : "Add to your day",
                      ),
                      onTap: () => Navigator.pop(context, DayStop(activity: a)),
                    ),
                  if (places.isNotEmpty) head("Places in ${widget.city}"),
                  for (final p in places.take(12))
                    ListTile(
                      leading: Icon(Icons.place_outlined, color: l.navy),
                      title: Text(p.name),
                      subtitle: Text("${p.kind} · ${p.distanceLabel}"),
                      trailing: Icon(Icons.add_circle_outline, color: l.navy),
                      onTap: () => Navigator.pop(
                        context,
                        DayStop(
                          activity: _activityFor(p),
                          placeName: p.name,
                          placeLat: p.lat,
                          placeLng: p.lng,
                          placeRef: _DayPlanBuilderScreenState._refOf(p.id),
                        ),
                      ),
                    ),
                  if (q.length >= 2) ...[
                    head("Your own"),
                    ListTile(
                      leading: Icon(Icons.edit_outlined, color: l.gold),
                      title: Text("Add \"$q\" as your own stop"),
                      subtitle: const Text("Name it however you like"),
                      onTap: () => Navigator.pop(context, DayStop(activity: q)),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Plan a day out: the builder with many stops once the database has
/// them (supabase/v13), the one-activity form until then. [activity]
/// and [place]: started from a place (Near you > Fun).
Future<bool?> openPlanADayOut(
  BuildContext context, {
  String? activity,
  LivePlace? place,
}) async {
  final stops = await DayPlanService.available();
  if (!context.mounted) return null;

  return Navigator.push<bool>(
    context,
    MaterialPageRoute(
      builder: (_) => stops
          ? DayPlanBuilderScreen(initialActivity: activity, initialPlace: place)
          : CreateCompanionTripScreen(
              category: CompanionTrip.cityPlansCategory,
              initialDestination: place?.name,
              initialActivity: activity,
            ),
    ),
  );
}
