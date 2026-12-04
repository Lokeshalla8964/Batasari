import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/destination_data.dart';
import '../../data/place_coordinates.dart';
import '../../models/companion_trip_model.dart';
import '../../models/destination_model.dart';
import '../../models/nearby_place_model.dart';
import '../../models/transport_model.dart';
import '../../models/trip_estimate.dart';
import '../../services/affiliate_service.dart';
import '../../services/companion_trip_service.dart';
import '../../services/saved_plans.dart';
import '../../services/transport_service.dart';
import '../../services/user_location.dart';
import '../../widgets/companion_trip_card.dart';
import '../../widgets/network_photo.dart';
import '../../widgets/place_search_field.dart';
import '../explore/companion_trip_detail_screen.dart';
import '../explore/create_companion_trip_screen.dart';
import '../groups/create_group_screen.dart';
import '../transport/travel_compare_screen.dart';
import 'plan_share_sheet.dart';
import 'plan_widgets.dart';
import '../../services/verified_gate.dart';
import '../../theme/look.dart';
import '../../theme/place_colours.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

/// Plan a trip: where, when, who - and what it will cost.
///
/// Built from the owner's sketch (from, to, the plan, dates; travel,
/// stay, food and tours, only what's picked; per person and for the
/// group; post it or make it a trip with friends) and from how people
/// actually plan: tap a popular place or a weekend instead of typing,
/// see the total first, change one thing and watch it move.
///
/// Who's going decides how the cost splits (his notes, 3 Dec 2026): a
/// couple or a group of friends share equally; open to all, each
/// person's figure depends on how many join ([CostSplit]).
///
/// Train and flight fares are live. Bus and car are typical figures,
/// labelled as estimates wherever they appear - good for planning, not a
/// quote. Stay and food are the traveller's own budget. The arithmetic
/// lives in models/trip_estimate.dart, where it is tested.
class PlanTripScreen extends StatefulWidget {
  const PlanTripScreen({super.key, this.initialDestination, this.initialPlan});

  /// Opens with this place filled in and works the cost out at once -
  /// from a destination's page, or a famous place.
  final String? initialDestination;

  /// What the trip is for, e.g. "See Elephanta Caves" when a famous
  /// place is planned as a trip to its town.
  final String? initialPlan;

  @override
  State<PlanTripScreen> createState() => _PlanTripScreenState();
}

enum _When { thisWeekend, nextWeekend, custom }

/// Who's going: just you, the two of you, your own group of friends -
/// or open to all, where anyone can ask to join and how many go isn't
/// fixed.
enum _Who { solo, couple, friends, anyone }

const _months = [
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
];
const _weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];

String _day(DateTime d) =>
    "${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}";

class _PlanTripScreenState extends State<PlanTripScreen> {
  /// Empty until the traveller says where they start (his notes, 3 Dec
  /// 2026: "keep nothing on it"). It used to start as Hyderabad, or
  /// their home city - a guess to clear before typing their own.
  final _from = TextEditingController();
  late final TextEditingController _to = TextEditingController(
    text: widget.initialDestination ?? "",
  );
  late final TextEditingController _plan = TextEditingController(
    text: widget.initialPlan ?? "",
  );
  final _resultsKey = GlobalKey();

  _When _when = _When.thisWeekend;
  late DateTimeRange _dates = _weekend(0);

  _Who _who = _Who.couple;

  /// How many go. Open to all: how many can go at most, you included.
  int _travellers = 2;

  // Working it out ----------------------------------------------------

  bool _loading = false;
  bool _shown = false;
  bool _trainDone = false;
  bool _flightDone = false;

  /// Each run gets a number; answers from an older run are ignored, so
  /// a slow fare lookup can't overwrite a newer route.
  int _run = 0;

  List<TransportModel> _trains = const [];
  List<TransportModel> _flights = const [];

  /// Whether the fare service answered (even with nothing), as opposed
  /// to being unreachable.
  bool _trainChecked = true;
  bool _flightChecked = true;

  /// The stations and airports the fare lookups used at each end - the
  /// nearest ones, for a place with none of its own.
  TransportHub? _trainFrom;
  TransportHub? _trainTo;
  TransportHub? _flightFrom;
  TransportHub? _flightTo;

  String _routeFrom = "";
  String _routeTo = "";
  int? _roadKm;
  Destination? _guide;
  List<CompanionTrip>? _companions;

  // What the traveller picked - only these count ---------------------

  TravelWay? _way;

  /// They tapped their travel off on purpose: don't pick one for them.
  bool _wayLeftOut = false;

  /// The style they tapped, while the way there is still the one it
  /// picked. Null once they pick a way themselves.
  TripStyle? _style;

  /// Their own budgets: stay per room per night, food per person per
  /// day. Null: no stay, skip food.
  int? _stay;
  int? _food;
  Set<String> _skipped = {};
  bool _picked = false;
  bool _savedNow = false;

  /// This plan was posted as a trip: Post trip says so instead of
  /// posting it again.
  bool _posted = false;

  bool _staysPartner = false;
  List<SavedPlan> _saved = const [];

  /// The traveller chose a way themselves; until then the cheapest is
  /// picked, again as each live fare arrives.
  bool _userPicked = false;

  /// Starts asking for live fares a moment after the places and date
  /// are picked (see [_schedulePrefetch]).
  Timer? _prefetch;

  @override
  void initState() {
    super.initState();
    _loadPartner();
    _loadSaved();
  }

  @override
  void dispose() {
    _prefetch?.cancel();
    _from.dispose();
    _to.dispose();
    _plan.dispose();
    super.dispose();
  }

  Future<void> _loadPartner() async {
    try {
      final found = await AffiliateService.partners("hotel");
      if (mounted) setState(() => _staysPartner = found.isNotEmpty);
    } catch (_) {}
  }

  Future<void> _loadSaved() async {
    final saved = await SavedPlans.load();
    if (mounted) setState(() => _saved = saved);
  }

  // Dates -------------------------------------------------------------

  static DateTimeRange _weekend(int weeksAhead) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // The coming Saturday - today, if it is one. Sunday rolls over to
    // the next.
    final saturday = today.add(
      Duration(days: (DateTime.saturday - today.weekday) % 7 + 7 * weeksAhead),
    );

    return DateTimeRange(
      start: saturday,
      end: saturday.add(const Duration(days: 1)),
    );
  }

  int get _days => _dates.end.difference(_dates.start).inDays + 1;

  String get _whenLabel =>
      "${_day(_dates.start)} – ${_day(_dates.end)} · $_days "
      "${_days == 1 ? "day" : "days"}";

  Future<void> _setWhen(_When when) async {
    if (when == _When.custom) {
      final now = DateTime.now();

      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(now.year, now.month, now.day),
        lastDate: now.add(const Duration(days: 365)),
        initialDateRange: _dates,
      );

      if (picked == null || !mounted) return;

      setState(() {
        _dates = picked;
        _when = _When.custom;
      });
    } else {
      setState(() {
        _dates = _weekend(when == _When.nextWeekend ? 1 : 0);
        _when = when;
      });
    }

    // Fares belong to a date: new dates, fresh fares.
    if (_shown || _loading) {
      _work();
    } else {
      _schedulePrefetch();
    }
  }

  // Route -------------------------------------------------------------

  void _routeEdited() {
    setState(() {
      if (_shown || _loading) {
        _shown = false;
        _loading = false;
        _run++;
      }
    });

    _schedulePrefetch();
  }

  /// Once both places are real ones and the date is set, ask for train
  /// and flight fares quietly, so they're ready - or nearly - when the
  /// button is tapped (Lokesh's list, item 10). Waits until typing stops,
  /// and asks only for places the app knows, so half-typed names never
  /// reach a fare provider.
  void _schedulePrefetch() {
    _prefetch?.cancel();

    final from = _from.text.trim();
    final to = _to.text.trim();

    if (from.isEmpty || to.isEmpty || placeKey(from) == placeKey(to)) return;
    if (positionOf(from) == null || positionOf(to) == null) return;

    final date = _dates.start;

    _prefetch = Timer(const Duration(milliseconds: 1200), () {
      final service = TransportService();
      for (final type in const ["Train", "Flight"]) {
        service
            .getFares(
              fromCity: from,
              destination: to,
              departureDate: date,
              transportType: type,
            )
            .ignore();
      }
    });
  }

  void _swap() {
    final a = _from.text;

    setState(() {
      _from.text = _to.text;
      _to.text = a;
    });

    if (_from.text.trim().isNotEmpty && _to.text.trim().isNotEmpty) _work();
  }

  void _goTo(String place) {
    setState(() => _to.text = place);
    _work();
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  // Working it out ----------------------------------------------------

  Future<void> _work() async {
    final from = _from.text.trim();
    final to = _to.text.trim();

    if (from.isEmpty || to.isEmpty) {
      _snack("Where from, and where to?");
      return;
    }

    if (placeKey(from) == placeKey(to)) {
      _snack("From and To are the same place - pick where you're going.");
      return;
    }

    FocusScope.of(context).unfocus();

    final run = ++_run;
    final guide = guideFor(to);

    _prefetch?.cancel();

    setState(() {
      // Everything that doesn't wait for a live fare shows straight away;
      // the train and flight rows fill in as each answer arrives (it used
      // to wait for both, the slower of the two, ~5-12 s).
      _loading = false;
      _shown = true;
      _trains = const [];
      _flights = const [];
      _trainDone = false;
      _flightDone = false;
      _savedNow = false;
      _posted = false;
      _companions = null;

      // Ticked places belong to a destination.
      if (guide?.name != _guide?.name) _skipped = {};

      _routeFrom = from;
      _routeTo = to;
      _guide = guide;
      _roadKm = roadKmBetween(from, to);
      _trainFrom = _trainTo = _flightFrom = _flightTo = null;
      _applyPicks();
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _resultsKey.currentContext;

      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
          alignment: 0.02,
        );
      }
    });

    final service = TransportService();

    Future<void> fares(String type) async {
      ({
        List<TransportModel> options,
        String? status,
        TransportHub? fromHub,
        TransportHub? toHub,
      })
      result;

      try {
        result = await service.getFares(
          fromCity: from,
          destination: to,
          departureDate: _dates.start,
          transportType: type,
        );
      } catch (_) {
        result = (
          options: <TransportModel>[],
          status: "unavailable",
          fromHub: null,
          toHub: null,
        );
      }

      if (!mounted || run != _run) return;

      // Live fares only. A demo fare in a plan would be worse than none
      // - it would be the one number presented as real.
      final live = result.options
          .where((t) => t.isLive && t.price > 0)
          .toList();

      setState(() {
        if (type == "Train") {
          _trains = live;
          _trainChecked = result.status != "unavailable";
          _trainFrom = result.fromHub;
          _trainTo = result.toHub;
          _trainDone = true;
        } else {
          _flights = live;
          _flightChecked = result.status != "unavailable";
          _flightFrom = result.fromHub;
          _flightTo = result.toHub;
          _flightDone = true;
        }
        _applyPicks();
      });
    }

    _loadCompanions(to, run);

    await Future.wait([fares("Train"), fares("Flight")]);
  }

  /// The first plan starts with the cheapest way there; after that the
  /// traveller's own picks stand - only a way that no longer has a price
  /// is dropped. Stay and food are never picked for them.
  void _applyPicks() {
    final est = _estimate;

    // While live fares are still arriving, a traveller who hasn't chosen
    // keeps getting the cheapest way so far.
    final settling = !_trainDone || !_flightDone;

    if (!_picked || (settling && !_userPicked)) {
      _way = est.wayFor(TripStyle.budget);
      _style = _way == null ? null : TripStyle.budget;
      _picked = true;
    }

    if (_way != null && est.wayPerPerson(_way!) == null) _way = null;
    if (_way == null && !_wayLeftOut) _way = est.cheapestWay;

    // New fares can make another way the cheapest: the highlight goes,
    // the traveller's way stays.
    if (_style != null && est.wayFor(_style!) != _way) _style = null;
  }

  Future<void> _loadCompanions(String to, int run) async {
    try {
      final trips = await CompanionTripService.browse(
        destination: to,
        limit: 20,
      );

      if (!mounted || run != _run) return;

      final today = DateUtils.dateOnly(DateTime.now());
      final start = _dates.start;

      final upcoming = trips.where((t) => !t.tripDate.isBefore(today)).toList()
        ..sort(
          (a, b) => a.tripDate
              .difference(start)
              .inDays
              .abs()
              .compareTo(b.tripDate.difference(start).inDays.abs()),
        );

      setState(() => _companions = upcoming.take(3).toList());
    } catch (_) {
      if (mounted && run == _run) setState(() => _companions = const []);
    }
  }

  // The numbers -------------------------------------------------------

  double? _cheapest(List<TransportModel> options) => options.isEmpty
      ? null
      : options.map((o) => o.price).reduce((a, b) => a < b ? a : b);

  TripEstimate get _estimate => TripEstimate(
    days: _days,
    travellers: _travellers,
    trainOneWay: _cheapest(_trains),
    flightOneWay: _cheapest(_flights),
    roadKm: _roadKm,
    trainRoadKm: _roadPart(_trainFrom, _trainTo),
    flightRoadKm: _roadPart(_flightFrom, _flightTo),
  );

  static bool _outOfTown(TransportHub? hub) =>
      (hub?.km ?? 0) > TripRates.inTownKm;

  /// One way, by road, to and from stations or airports out of town.
  static int? _roadPart(TransportHub? from, TransportHub? to) {
    final km =
        (_outOfTown(from) ? from!.km! : 0) + (_outOfTown(to) ? to!.km! : 0);

    return km == 0 ? null : km;
  }

  int get _tickets {
    final guide = _guide;

    if (guide == null) return 0;

    return guide.nearbyPlaces
        .where((p) => !_skipped.contains(p.name))
        .fold(0, (sum, p) => sum + p.costFor(1));
  }

  List<CostLine> get _lines => _estimate.lines(
    way: _way,
    stay: _stay,
    food: _food,
    tickets: _tickets,
  );

  /// The same picks as what each person pays for themselves and what's
  /// shared, so the cost can be shown for any number going.
  CostSplit get _split => _estimate.split(
    way: _way,
    stay: _stay,
    food: _food,
    tickets: _tickets,
  );

  bool get _open => _who == _Who.anyone;

  double get _perPerson => _lines.fold(0, (sum, l) => sum + l.perPerson);

  /// A change to the picks: the saved copy no longer matches.
  void _update(VoidCallback change) {
    setState(() {
      change();
      _savedNow = false;
    });
  }

  /// Solo, couple or friends, from how many are going.
  static _Who _whoFor(int n) => switch (n) {
    1 => _Who.solo,
    2 => _Who.couple,
    _ => _Who.friends,
  };

  void _pickWho(_Who who) => _update(() {
    _who = who;
    _travellers = switch (who) {
      _Who.solo => 1,
      _Who.couple => 2,
      // A group is three or more; it starts at four, as "4 friends" did.
      _Who.friends || _Who.anyone => _travellers >= 3 ? _travellers : 4,
    };
  });

  /// The - and + beside Who's going. For a fixed group the number says
  /// who it is; open to all stays open, from two (you and one more).
  void _stepTravellers(int by) => _update(() {
    _travellers = (_travellers + by).clamp(_open ? 2 : 1, 20);
    if (!_open) _who = _whoFor(_travellers);
  });

  /// Under Who's going: what the choice means for the cost.
  String get _whoLine => switch (_who) {
    _Who.solo => "Just you.",
    _Who.couple => "The two of you - shared costs split between you.",
    _Who.friends => "$_travellers of you - shared costs split equally.",
    _Who.anyone =>
      "Open to all: up to $_travellers people, you included. Shared "
          "costs split between whoever goes.",
  };

  void _pickWay(TravelWay way) => _update(() {
    _userPicked = true;
    _style = null;

    if (_way == way) {
      _way = null;
      _wayLeftOut = true;
    } else {
      _way = way;
      _wayLeftOut = false;
    }
  });

  void _pickStyle(TripStyle style) {
    final way = _estimate.wayFor(style);

    _update(() {
      _userPicked = true;
      _style = style;
      _way = way;
      _wayLeftOut = way == null;
    });
  }

  Future<void> _askStay() async {
    final value = await BudgetDialog.show(
      context,
      title: "Your stay budget",
      hint: "Per night, for one room - two people share a room",
      current: _stay,
    );

    if (value != null && mounted) _update(() => _stay = value);
  }

  Future<void> _askFood() async {
    final value = await BudgetDialog.show(
      context,
      title: "Your food budget",
      hint: "Per person, per day",
      current: _food,
    );

    if (value != null && mounted) _update(() => _food = value);
  }

  List<String> get _dayPlanLines {
    final guide = _guide;

    if (guide == null) return const [];

    final days = planDays(guide, _days);

    return [
      for (var d = 0; d < days.length; d++)
        if (days[d].any((p) => !_skipped.contains(p.name)))
          "${days.length == 1 ? "The day" : "Day ${d + 1}"} · "
              "${days[d].where((p) => !_skipped.contains(p.name)).map((p) => p.name).join(", ")}",
    ];
  }

  // Build -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final lines = _shown ? _lines : const <CostLine>[];
    final perPerson = lines.fold<double>(0, (s, l) => s + l.perPerson);

    return Scaffold(
      backgroundColor: context.look.canvas,
      appBar: LookBar(
        actions: [
          if (_shown)
            LookRoundButton(
              icon: Icons.ios_share,
              tooltip: "Share this plan",
              onPressed: _openShare,
            ),
        ],
      ),
      bottomNavigationBar: _shown
          ? PlanTotalBar(
              perPerson: perPerson,
              travellers: _travellers,
              open: _open,
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
        children: [
          _hero(),
          if (_saved.isNotEmpty && !_shown && !_loading) _savedStrip(),
          const SizedBox(height: 14),
          _tripCard(),
          if (_loading) _loadingCard(),
          if (_shown) ...[
            KeyedSubtree(
              key: _resultsKey,
              child: _summaryCard(lines, perPerson),
            ),
            ..._results(),
          ],
        ],
      ),
    );
  }

  // Header ------------------------------------------------------------

  Widget _hero() {
    final guide = guideFor(_to.text);
    final cover = guide?.coverImage;
    final typed = _to.text.trim();

    final title = guide?.name ?? (typed.isEmpty ? "Where to next?" : typed);

    final String subtitle;

    if (guide != null) {
      final km = roadKmBetween(_from.text, guide.name);

      subtitle = [
        if (guide.categories.isNotEmpty) guide.categories.first,
        if (guide.duration.isNotEmpty)
          "best for ${guide.duration.toLowerCase()}",
        if (km != null && km >= TripRates.minRoadTripKm)
          "about $km km from ${_from.text.trim()}",
      ].join(" · ");
    } else {
      subtitle =
          "Know what your trip costs before you go - travel, stay, food and "
          "more, per person.";
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: ClipRRect(
        key: ValueKey(guide?.name ?? "plain"),
        borderRadius: BorderRadius.circular(26),
        child: SizedBox(
          height: 176,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (cover != null) ...[
                NetworkPhoto(url: cover, fit: BoxFit.cover),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0, 0.85],
                      colors: [
                        Colors.transparent,
                        placeColour(guide!.name).withValues(alpha: 0.96),
                      ],
                    ),
                  ),
                ),
              ] else ...[
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [context.look.brand, context.look.brandSoft],
                    ),
                  ),
                ),
                Positioned(
                  right: -24,
                  top: -18,
                  child: Icon(
                    Icons.travel_explore,
                    size: 160,
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
              ],
              Positioned(
                left: 18,
                right: 18,
                bottom: 16,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CapsLabel(
                      "Plan a trip",
                      color: Colors.white.withValues(alpha: 0.78),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: LookText.heading(30, color: Colors.white),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: Colors.white.withValues(alpha: 0.88),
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

  // Saved plans -------------------------------------------------------

  Widget _savedStrip() {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Your saved plans",
            style: LookText.heading(20, color: context.look.ink),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _saved.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) => _savedCard(_saved[i]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _savedCard(SavedPlan plan) {
    return Material(
      color: context.look.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: () => _restore(plan),
        onLongPress: () => _forget(plan),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: 196,
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: context.look.rule),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.bookmark, size: 16, color: context.look.navy),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      plan.to,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: LookText.heading(17, color: context.look.ink),
                    ),
                  ),
                  InkWell(
                    onTap: () => _forget(plan),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(
                        Icons.close,
                        size: 15,
                        color: context.look.soft,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                "from ${plan.from} · ${_day(plan.start)}",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: context.look.soft),
              ),
              const Spacer(),
              Text(
                "${formatRupees(plan.perPerson)} each · ${plan.travellers} "
                "${plan.travellers == 1 ? "person" : "people"}",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: context.look.navy,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _restore(SavedPlan plan) {
    final today = DateUtils.dateOnly(DateTime.now());
    final length = plan.end.difference(plan.start).inDays;
    final passed = plan.start.isBefore(today);

    setState(() {
      _from.text = plan.from;
      _to.text = plan.to;
      _plan.text = plan.plan;
      _travellers = plan.travellers.clamp(1, 20);
      _who = plan.open && _travellers > 1
          ? _Who.anyone
          : _whoFor(_travellers);

      if (passed) {
        final weekend = _weekend(0);
        _dates = DateTimeRange(
          start: weekend.start,
          end: weekend.start.add(Duration(days: length)),
        );
        _when = length == 1 ? _When.thisWeekend : _When.custom;
      } else {
        _dates = DateTimeRange(start: plan.start, end: plan.end);
        _when = _When.custom;
      }

      _way = TravelWay.values.where((w) => w.name == plan.way).firstOrNull;
      _wayLeftOut = plan.way == null;
      _style = null;
      _stay = plan.stay;
      _food = plan.food;
      _skipped = plan.skippedPlaces.toSet();
      _picked = true;
    });

    if (passed) _snack("Those dates have passed - moved to this weekend.");

    _work();
  }

  Future<void> _forget(SavedPlan plan) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Remove this plan?"),
        content: Text("${plan.from} → ${plan.to}, ${_day(plan.start)}."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text("Keep"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text("Remove"),
          ),
        ],
      ),
    );

    if (sure != true) return;

    await SavedPlans.remove(plan.id);
    _loadSaved();
  }

  SavedPlan _currentPlan() => SavedPlan(
    from: _routeFrom,
    to: _routeTo,
    plan: _plan.text.trim(),
    start: _dates.start,
    end: _dates.end,
    travellers: _travellers,
    way: _way?.name,
    stay: _stay,
    food: _food,
    open: _open,
    skippedPlaces: _skipped.toList(),
    perPerson: _perPerson.round(),
    savedAt: DateTime.now(),
  );

  /// Save plan is a toggle (Lokesh's list, item 9): the first tap saves,
  /// tapping "Saved" again unsaves - with Undo, in case it was a slip.
  Future<void> _toggleSave() async {
    if (_savedNow) {
      await _unsavePlan();
    } else {
      await _savePlan();
    }
  }

  Future<void> _savePlan({bool quiet = false}) async {
    final ok = await SavedPlans.save(_currentPlan());

    if (!mounted) return;

    if (!ok) {
      _snack("Couldn't save the plan on this device.");
      return;
    }

    setState(() => _savedNow = true);
    _loadSaved();
    if (!quiet) {
      _snack("Saved. It's at the top of Plan a trip whenever you come back.");
    }
  }

  Future<void> _unsavePlan() async {
    await SavedPlans.remove(_currentPlan().id);

    if (!mounted) return;

    setState(() => _savedNow = false);
    _loadSaved();

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text("Removed from saved plans."),
          action: SnackBarAction(
            label: "Undo",
            onPressed: () => _savePlan(quiet: true),
          ),
        ),
      );
  }

  // Trip details --------------------------------------------------------

  Widget _label(String text) {
    return Text(
      text.toUpperCase(),
      style: LookText.caps(color: context.look.soft),
    );
  }

  /// Guide places, nearest the starting point first - or, before one is
  /// picked, nearest where the traveller is now, when that's known.
  List<(Destination, int?)> get _popular {
    final from = _from.text.trim();
    final here = from.isEmpty ? UserLocation.position.value : null;

    int? km(Destination d) {
      if (from.isNotEmpty) return roadKmBetween(from, d.name);

      final there = positionOf(d.name);
      if (here == null || there == null) return null;

      return roadKmFromPoints((here.lat, here.lng), there);
    }

    final ranked =
        [for (final d in destinations) (d, km(d))]
            .where((e) => e.$2 == null || e.$2! >= TripRates.minRoadTripKm)
            .toList()
          ..sort((a, b) => (a.$2 ?? 99999).compareTo(b.$2 ?? 99999));

    return ranked;
  }

  /// "Nearest first" only when there's somewhere to measure from.
  String get _popularLabel {
    final from = _from.text.trim();

    if (from.isNotEmpty) return "Trips from $from · nearest first";
    if (UserLocation.position.value != null) {
      return "Trips near you · nearest first";
    }

    return "Popular trips";
  }

  Widget _tripCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.look.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.look.rule),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    PlaceSearchField(
                      controller: _from,
                      onChanged: (_) => _routeEdited(),
                      onSelected: (_) {
                        _routeEdited();
                        if (_to.text.trim().isNotEmpty) _work();
                      },
                      decoration: const InputDecoration(
                        labelText: "From",
                        prefixIcon: Icon(Icons.trip_origin, size: 20),
                      ),
                    ),
                    const SizedBox(height: 12),
                    PlaceSearchField(
                      controller: _to,
                      onChanged: (_) => _routeEdited(),
                      onSelected: (_) {
                        _routeEdited();
                        if (_from.text.trim().isNotEmpty) _work();
                      },
                      decoration: const InputDecoration(
                        labelText: "Where to?",
                        prefixIcon: Icon(Icons.place_outlined, size: 20),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filledTonal(
                tooltip: "Swap",
                onPressed: _swap,
                icon: const Icon(Icons.swap_vert),
              ),
            ],
          ),

          if (_to.text.trim().isEmpty) ...[
            const SizedBox(height: 14),
            _label(_popularLabel),
            const SizedBox(height: 8),
            // One swipeable line: every guide place, without pushing the
            // rest of the form down the screen.
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (place, km) in _popular) ...[
                    PlanChip(
                      icon: Icons.place_outlined,
                      label: km == null ? place.name : "${place.name} · $km km",
                      onTap: () => _goTo(place.name),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),

          TextField(
            controller: _plan,
            minLines: 1,
            maxLines: 3,
            maxLength: 300,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: "The plan (optional)",
              hintText: "e.g. Temple darshan, waterfall, local food",
              prefixIcon: Icon(Icons.edit_note, size: 22),
            ),
          ),

          const SizedBox(height: 6),
          _label("When"),
          const SizedBox(height: 8),
          PlanSegments<_When>(
            options: const [
              (_When.thisWeekend, "This weekend", null),
              (_When.nextWeekend, "Next weekend", null),
              (_When.custom, "Dates", Icons.calendar_month),
            ],
            selected: _when,
            onSelect: _setWhen,
          ),
          const SizedBox(height: 8),
          Text(
            _whenLabel,
            style: TextStyle(fontSize: 12.5, color: context.look.soft),
          ),

          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _label("Who's going")),
              IconButton.outlined(
                visualDensity: VisualDensity.compact,
                onPressed: _travellers > (_open ? 2 : 1)
                    ? () => _stepTravellers(-1)
                    : null,
                icon: const Icon(Icons.remove, size: 18),
              ),
              SizedBox(
                width: 40,
                child: Text(
                  "$_travellers",
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton.outlined(
                visualDensity: VisualDensity.compact,
                onPressed: _travellers < 20 ? () => _stepTravellers(1) : null,
                icon: const Icon(Icons.add, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 6),
          PlanSegments<_Who>(
            options: const [
              (_Who.solo, "Solo", null),
              (_Who.couple, "Couple", null),
              (_Who.friends, "Friends", null),
              (_Who.anyone, "Anyone", null),
            ],
            selected: _who,
            onSelect: _pickWho,
          ),
          const SizedBox(height: 8),
          Text(
            _whoLine,
            style: TextStyle(fontSize: 12.5, color: context.look.soft),
          ),

          const SizedBox(height: 18),
          SizedBox(
            height: 54,
            child: ElevatedButton.icon(
              onPressed: _loading ? null : _work,
              icon: const Icon(Icons.auto_awesome),
              label: Text(_shown ? "Work it out again" : "See my trip cost"),
            ),
          ),
        ],
      ),
    );
  }

  Widget _loadingCard() {
    Widget step(String label, bool done) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: done
                  ? Icon(
                      Icons.check_circle,
                      size: 18,
                      color: context.look.success,
                    )
                  : const CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                color: done ? context.look.ink : context.look.soft,
              ),
            ),
          ],
        ),
      );
    }

    final km = _roadKm;

    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.look.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.look.rule),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Working out your trip…",
            style: LookText.heading(20, color: context.look.ink),
          ),
          const SizedBox(height: 12),
          step("Live train fares", _trainDone),
          step("Live flight fares", _flightDone),
          if (km != null && km >= TripRates.minRoadTripKm)
            step("Road distance · about $km km", true),
          step("Stay and food", true),
        ],
      ),
    );
  }

  // Results -----------------------------------------------------------

  Widget _summaryCard(List<CostLine> lines, double perPerson) {
    return Container(
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [context.look.brand, context.look.brandSoft],
        ),
        boxShadow: [
          BoxShadow(
            color: context.look.navy.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "YOUR TRIP BUDGET",
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w800,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            "$_routeFrom → $_routeTo · $_days ${_days == 1 ? "day" : "days"}",
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withValues(alpha: 0.88),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: AnimatedRupees(
                    perPerson,
                    style: const TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                "per person",
                style: TextStyle(fontSize: 14, color: Colors.white70),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            _summaryLine(perPerson),
            style: const TextStyle(fontSize: 13, color: Colors.white70),
          ),
          const SizedBox(height: 16),
          CostBreakdownBar(lines: lines),
        ],
      ),
    );
  }

  /// Under the big figure: who it's for - and, open to all, what it is
  /// if nobody else joins.
  String _summaryLine(double perPerson) {
    final n = _travellers;

    if (!_open) {
      return n > 1
          ? "${formatRupees(perPerson * n)} for all $n, split equally"
          : "Just you";
    }

    final split = _split;
    if (split.isEven) return "The same for each, however many join";

    return "If all $n go · ${formatRupees(split.perPersonFor(1))} if it's "
        "just you";
  }

  List<Widget> _results() {
    final est = _estimate;

    return [
      PlanSection(
        icon: Icons.tune,
        title: "Trip style",
        subtitle: _style == null
            ? "Your own pick - or tap a style to pick how you travel"
            : "One tap picks how you travel",
        child: StyleSelector(selected: _style, onSelect: _pickStyle),
      ),
      _gettingThere(est),
      _staySection(est),
      _foodSection(est),
      _thingsToDo(),
      _splitSection(),
      _companionsSection(),
      _actions(),
      _footnote(),
    ];
  }

  /// Every train, flight and bus site for the trip, side by side.
  void _openCompare(TravelMode mode) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TravelCompareScreen(
          fromCity: _routeFrom,
          destination: _routeTo,
          departureDate: _dates.start,
          travellers: _travellers,
          initialMode: mode,
        ),
      ),
    );
  }

  String _cheapestDuration(List<TransportModel> options) {
    final cheapest = options.reduce((a, b) => a.price <= b.price ? a : b);
    return cheapest.duration.isEmpty ? "one way" : cheapest.duration;
  }

  void _openBuses() => _openCompare(TravelMode.bus);

  Widget _gettingThere(TripEstimate est) {
    final km = _roadKm;
    final cheapest = est.availableWays.length > 1 ? est.cheapestWay : null;

    if (est.isLocal) {
      return PlanSection(
        icon: Icons.route_outlined,
        title: "Getting there",
        subtitle: "$_routeTo is right next to $_routeFrom",
        child: _note(
          Icons.near_me_outlined,
          "No long trip to pay for - it's close enough to get around locally.",
        ),
      );
    }

    String? money(TravelWay way) {
      final v = est.wayPerPerson(way);
      return v == null ? null : formatRupees(v);
    }

    final bus = est.busRange;
    final car = est.wayPerPerson(TravelWay.car);
    final cars = (_travellers / TripRates.carSeats).ceil();

    /// "Nearest station to Munnar: Aluva, 110 km away" for each end whose
    /// station or airport is out of town - and, when there's a fare, the
    /// road part it now includes.
    String? place(
      String kind,
      TransportHub? from,
      TransportHub? to,
      int? roadKm,
      bool priced,
    ) {
      // "Hyderabad's airport is 32 km away" when it has the town's name;
      // "Nearest station to Munnar: Aluva, 45 km away" when it's another.
      String where(String place, TransportHub hub) =>
          placeKey(hub.name).startsWith(placeKey(place))
          ? "${place.split(",").first.trim()}'s $kind is ${hub.km} km away"
          : "Nearest $kind to ${place.split(",").first.trim()}: "
                "${hub.name}, ${hub.km} km away";

      final lines = [
        if (_outOfTown(from)) where(_routeFrom, from!),
        if (_outOfTown(to)) where(_routeTo, to!),
      ];

      if (lines.isEmpty) return null;

      final road = est.roadPartPerPerson(roadKm);

      if (priced && road > 0) {
        lines.add(
          "Includes about ${formatRupees(road)} each for the road there and back",
        );
      }

      return lines.join("\n");
    }

    return PlanSection(
      icon: Icons.route_outlined,
      title: "Getting there",
      subtitle:
          "Pick one · per person, there and back"
          "${km != null ? " · about $km km by road" : ""}",
      child: Column(
        children: [
          WayOptionCard(
            way: TravelWay.train,
            value: money(TravelWay.train),
            // "None" only when the fare service actually answered. When it
            // couldn't be reached, "no trains" would be a guess dressed as
            // a fact.
            note: !_trainDone
                ? "Checking live train fares…"
                : _trains.isNotEmpty
                ? "Cheapest of ${_trains.length} · ${_cheapestDuration(_trains)}"
                : _trainChecked
                ? "No direct trains on this date · tap for the train sites"
                : "Every train and its fare · tap to compare",
            live: true,
            available: money(TravelWay.train) != null,
            selected: _way == TravelWay.train,
            cheapest: cheapest == TravelWay.train,
            place: place(
              "station",
              _trainFrom,
              _trainTo,
              est.trainRoadKm,
              money(TravelWay.train) != null,
            ),
            onTap: !_trainDone
                ? null
                : money(TravelWay.train) != null
                ? () => _pickWay(TravelWay.train)
                : () => _openCompare(TravelMode.train),
            // Every train, priced or not, and the train sites.
            detailsLabel: !_trainDone ? null : "See trains",
            onDetails: !_trainDone ? null : () => _openCompare(TravelMode.train),
          ),
          WayOptionCard(
            way: TravelWay.bus,
            value: bus == null ? null : "about ${money(TravelWay.bus)}",
            note: bus == null
                ? "No estimate for this route yet · tap to compare bus sites"
                : "${formatRupees(bus.$1)} – ${formatRupees(bus.$2)} · express to AC sleeper",
            live: false,
            available: bus != null,
            selected: _way == TravelWay.bus,
            cheapest: cheapest == TravelWay.bus,
            onTap: bus != null ? () => _pickWay(TravelWay.bus) : _openBuses,
            detailsLabel: "Compare bus sites",
            onDetails: _openBuses,
          ),
          WayOptionCard(
            way: TravelWay.car,
            value: money(TravelWay.car),
            note: car == null
                ? "No estimate for this route yet"
                : "Fuel and tolls, ${_travellers < TripRates.carSeats ? _travellers : TripRates.carSeats} to a car"
                      "${cars > 1 ? " · $cars cars" : ""}",
            live: false,
            available: car != null,
            selected: _way == TravelWay.car,
            cheapest: cheapest == TravelWay.car,
            onTap: car != null ? () => _pickWay(TravelWay.car) : null,
          ),
          WayOptionCard(
            way: TravelWay.flight,
            value: money(TravelWay.flight),
            note: !_flightDone
                ? "Checking live flight fares…"
                : _flights.isNotEmpty
                ? "Cheapest of ${_flights.length} · ${_cheapestDuration(_flights)}"
                : _flightChecked
                ? "No flights on this route · tap to see why"
                : "Couldn't check live flight fares right now · tap to compare",
            live: true,
            available: money(TravelWay.flight) != null,
            selected: _way == TravelWay.flight,
            cheapest: cheapest == TravelWay.flight,
            place: place(
              "airport",
              _flightFrom,
              _flightTo,
              est.flightRoadKm,
              money(TravelWay.flight) != null,
            ),
            onTap: !_flightDone
                ? null
                : money(TravelWay.flight) != null
                ? () => _pickWay(TravelWay.flight)
                : () => _openCompare(TravelMode.flight),
            detailsLabel: !_flightDone ? null : "See flights",
            onDetails: !_flightDone ? null : () => _openCompare(TravelMode.flight),
          ),
        ],
      ),
    );
  }

  Widget _note(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.look.wash,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: context.look.navy),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: context.look.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _staySection(TripEstimate est) {
    if (est.nights == 0) {
      return PlanSection(
        icon: Icons.hotel_outlined,
        title: "Stay",
        subtitle: "A day trip - back the same day",
        child: _note(
          Icons.wb_sunny_outlined,
          "No stay needed. Pick more days above to add one.",
        ),
      );
    }

    return PlanSection(
      icon: Icons.hotel_outlined,
      title: "Stay",
      subtitle:
          "${est.nights} ${est.nights == 1 ? "night" : "nights"} · "
          "${est.rooms} ${est.rooms == 1 ? "room" : "rooms"}, two to a room",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BudgetChoice(
            noneLabel: "No stay",
            budget: _stay,
            unit: "a night, one room",
            perPerson: _stay == null ? null : est.stayPerPerson(_stay!),
            onNone: () => _update(() => _stay = null),
            onBudget: _askStay,
          ),
          if (_staysPartner) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final hotels = await AffiliateService.partners("hotel");

                if (hotels.isEmpty) return;

                await AffiliateService.open(
                  slug: hotels.first.slug,
                  fromCity: _routeFrom,
                  destination: _routeTo,
                  date: _dates.start,
                  dateEnd: _dates.end,
                  travellers: _travellers,
                );
              },
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text("Find real stays and prices"),
            ),
            const SizedBox(height: 6),
            Text(
              "Opens a partner site - booking happens there. We may earn a "
              "commission at no extra cost to you.",
              style: TextStyle(
                fontSize: 11.5,
                color: context.look.soft,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _foodSection(TripEstimate est) {
    return PlanSection(
      icon: Icons.restaurant_outlined,
      title: "Food",
      subtitle: "$_days ${_days == 1 ? "day" : "days"}",
      child: BudgetChoice(
        noneLabel: "Skip food",
        budget: _food,
        unit: "a day, per person",
        perPerson: _food == null ? null : est.foodPerPerson(_food!),
        onNone: () => _update(() => _food = null),
        onBudget: _askFood,
      ),
    );
  }

  Widget _thingsToDo() {
    final guide = _guide;
    final planned = guide == null
        ? const <List<NearbyPlace>>[]
        : planDays(guide, _days);

    // Only a guide place has places to tick. Local travel used to be
    // here too (his notes, 3 Dec 2026: "remove this one, no need").
    if (guide == null || planned.isEmpty) return const SizedBox.shrink();

    return PlanSection(
      icon: Icons.local_activity_outlined,
      title: "Things to do in ${guide.name}",
      subtitle: "A suggested plan · tick the places you'll visit",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var d = 0; d < planned.length; d++) ...[
            Padding(
              padding: EdgeInsets.only(bottom: 8, top: d == 0 ? 0 : 8),
              child: Text(
                planned.length == 1 ? "YOUR DAY" : "DAY ${d + 1}",
                style: TextStyle(
                  fontSize: 11.5,
                  letterSpacing: 1,
                  fontWeight: FontWeight.w800,
                  color: context.look.navy,
                ),
              ),
            ),
            for (final place in planned[d])
              TickRow(
                icon: place.icon,
                title: place.name,
                note: "${place.type} · ${place.distance}",
                amount: place.costFor(1) > 0
                    ? formatRupees(place.costFor(1))
                    : "Free",
                selected: !_skipped.contains(place.name),
                onChanged: (v) => _update(() {
                  if (v) {
                    _skipped.remove(place.name);
                  } else {
                    _skipped.add(place.name);
                  }
                }),
              ),
          ],
          if (_days > planned.length)
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 6),
              child: Text(
                "Day ${planned.length + 1}"
                "${_days > planned.length + 1 ? "–$_days" : ""}: free time - "
                "explore, rest, or add your own plans.",
                style: TextStyle(fontSize: 12.5, color: context.look.soft),
              ),
            ),
        ],
      ),
    );
  }

  /// How the cost divides between the people going (his notes, 3 Dec
  /// 2026): what each pays for themselves, what's shared - and, open to
  /// all, what each pays for every number that might go.
  Widget _splitSection() {
    final split = _split;
    final n = _travellers;

    // Nothing picked, or just you: nothing to divide.
    if (split.isEmpty || n == 1) return const SizedBox.shrink();

    final l = context.look;
    final est = _estimate;
    final rooms = CostSplit.roomsFor(n);
    final cars = CostSplit.carsFor(n);

    final own = [
      if (_way != null && _way != TravelWay.car && est.wayPerPerson(_way!) != null)
        _way!.label,
      if (_food != null && _food! > 0) "food",
      if (_tickets > 0) "entry tickets",
    ];

    String join(List<String> parts) {
      final text = parts.join(", ");
      return text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
    }

    Widget row(String title, String note, String amount, {bool strong = false}) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: strong ? FontWeight.w800 : FontWeight.w700,
                      color: l.ink,
                    ),
                  ),
                  if (note.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      note,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: l.soft,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              amount,
              style: TextStyle(
                fontSize: strong ? 15 : 14,
                fontWeight: FontWeight.w800,
                color: l.navy,
              ),
            ),
          ],
        ),
      );
    }

    final parts = <Widget>[
      if (split.each > 0)
        row("Each pays their own", join(own), formatRupees(split.each)),
      if (split.room > 0)
        _open
            ? row(
                "Stay, shared",
                "Two to a room, split between whoever goes",
                "${formatRupees(split.room)} a room",
              )
            : row(
                "Stay, shared",
                "$rooms ${rooms == 1 ? "room" : "rooms"}, two to a room · "
                    "split $n ways",
                formatRupees(split.room * rooms),
              ),
      if (split.car > 0)
        _open
            ? row(
                "Car, shared",
                "Fuel and tolls, ${TripRates.carSeats} to a car, split "
                    "between whoever goes",
                "${formatRupees(split.car)} a car",
              )
            : row(
                "Car, shared",
                "$cars ${cars == 1 ? "car" : "cars"}, fuel and tolls · "
                    "split $n ways",
                formatRupees(split.car * cars),
              ),
    ];

    final Widget outcome;

    if (!_open) {
      outcome = Column(
        children: [
          row("Each of you", "", formatRupees(split.perPersonFor(n)),
              strong: true),
          row("All $n together", "", formatRupees(split.totalFor(n))),
        ],
      );
    } else if (split.isEven) {
      // Nothing shared: the same for each, however many go.
      outcome = row(
        "Each person",
        "The same however many join",
        formatRupees(split.perPersonFor(n)),
        strong: true,
      );
    } else {
      outcome = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            "EACH PAYS, BY HOW MANY GO",
            style: LookText.caps(color: l.soft),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = (constraints.maxWidth - 16) / 3;

              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var going = 1; going <= n; going++)
                    Container(
                      width: width,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: going == n ? l.navy : l.wash,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            going == 1 ? "Just you" : "$going going",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: going == n ? l.onNavy : l.soft,
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              formatRupees(split.perPersonFor(going)),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: going == n ? l.onNavy : l.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
          if (split.room > 0 && n >= 3) ...[
            const SizedBox(height: 8),
            Text(
              "Two to a room: with an odd number, one room has one person, "
              "so each pays a little more.",
              style: TextStyle(fontSize: 12, height: 1.4, color: l.soft),
            ),
          ],
        ],
      );
    }

    return PlanSection(
      icon: Icons.pie_chart_outline_rounded,
      title: "How it splits",
      subtitle: _open
          ? "Open to all · up to $n going"
          : "Between the $n of you",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...parts,
          if (parts.isNotEmpty) ...[
            Divider(height: 8, color: l.rule),
            const SizedBox(height: 10),
          ],
          outcome,
        ],
      ),
    );
  }

  Widget _companionsSection() {
    final list = _companions;

    // Still looking: say nothing rather than flash "nobody's going".
    if (list == null) return const SizedBox.shrink();

    if (list.isEmpty) {
      return PlanSection(
        icon: Icons.groups_2_outlined,
        title: "Go with others",
        subtitle: "Nobody has posted a trip to $_routeTo yet",
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: context.look.wash,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                "Be the first: tap Post trip below, and travellers heading to "
                "$_routeTo can ask to join and share the cost.",
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: context.look.ink,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return PlanSection(
      icon: Icons.groups_2_outlined,
      title: "Travellers going to $_routeTo",
      subtitle: "Join one and split the cost - nearest dates first",
      child: Column(
        children: [
          for (final trip in list)
            CompanionTripCard(
              trip: trip,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CompanionTripDetailScreen(tripId: trip.id),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _actions() {
    Widget caption(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, color: context.look.soft),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 54,
            child: _posted
                ? OutlinedButton.icon(
                    onPressed: null,
                    icon: Icon(Icons.check_circle, color: context.look.success),
                    label: Text(
                      "Posted",
                      style: TextStyle(color: context.look.success),
                    ),
                  )
                : ElevatedButton.icon(
                    onPressed: _postTrip,
                    icon: const Icon(Icons.campaign_outlined),
                    label: const Text("Post trip"),
                  ),
          ),
          caption(
            _posted
                ? "It's on Home and in My trips. Travellers heading there can "
                      "ask to join."
                : "Other travellers heading there can ask to join and split "
                      "the cost.",
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              onPressed: _createTrip,
              icon: const Icon(Icons.groups_outlined),
              label: const Text("Create trip with friends"),
            ),
          ),
          caption(
            "A private squad: plan together in a group chat and split costs.",
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: _openShare,
                    icon: const Icon(Icons.ios_share, size: 18),
                    label: const Text("Share plan"),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: _toggleSave,
                    icon: Icon(
                      _savedNow ? Icons.bookmark : Icons.bookmark_add_outlined,
                      size: 18,
                    ),
                    label: Text(_savedNow ? "Saved" : "Save plan"),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _footnote() {
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Text(
        "Train and flight fares are live. Bus and car are typical figures for "
        "planning - real prices vary. Stay and food are your own budget. "
        "Batasari doesn't sell tickets: every Book button opens the official "
        "site.",
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 11.5,
          height: 1.45,
          color: context.look.soft,
        ),
      ),
    );
  }

  // Sharing and handing the plan on -----------------------------------

  /// The costs in words, for the trip post's notes: what each person
  /// pays for themselves and what's shared. The post carries the figures
  /// too; the words are for app versions from before costs moved as
  /// people join, which show only these notes.
  String _costsNote() {
    final est = _estimate;
    final split = _split;
    final travel = _way == null || _way == TravelWay.car
        ? null
        : est.wayPerPerson(_way!);

    final own = [
      if (travel != null)
        "${_way!.label.toLowerCase()} about ${formatRupees(travel)} there "
            "and back",
      if (_food != null && _food! > 0)
        "food about ${formatRupees(est.foodPerPerson(_food!))}",
      if (_tickets > 0) "entry tickets ${formatRupees(_tickets)}",
    ];

    final shared = [
      if (split.room > 0)
        "the stay, ${formatRupees(split.room)} a room for ${est.nights} "
            "${est.nights == 1 ? "night" : "nights"}, two to a room",
      if (split.car > 0)
        "the car's fuel and tolls, about ${formatRupees(split.car)} a car, "
            "${TripRates.carSeats} to a car",
    ];

    return [
      if (own.isNotEmpty) "Each person pays their own ${own.join(", ")}.",
      if (shared.isNotEmpty)
        "Shared between everyone who goes: ${shared.join("; ")}.",
    ].join(" ");
  }

  String get _shareText {
    final buffer = StringBuffer()
      ..writeln("Trip plan: $_routeFrom → $_routeTo")
      ..writeln(
        _open
            ? "$_whenLabel · open to all, up to $_travellers going"
            : "$_whenLabel · $_travellers "
                  "${_travellers == 1 ? "traveller" : "travellers"}",
      );

    final plan = _plan.text.trim();
    if (plan.isNotEmpty) buffer.writeln(plan);

    for (final day in _dayPlanLines) {
      buffer.writeln(day);
    }

    buffer.writeln();

    for (final line in _lines) {
      buffer.writeln("• ${line.label}: ${formatRupees(line.perPerson)}");
    }

    buffer
      ..writeln()
      ..write("Total: ${formatRupees(_perPerson)} per person");

    if (_open) {
      final alone = _split.perPersonFor(1);

      buffer.write(" if all $_travellers go");
      if ((alone - _perPerson).abs() >= 1) {
        buffer.write(" (${formatRupees(alone)} if it's just one)");
      }
    } else if (_travellers > 1) {
      buffer.write(
        " (${formatRupees(_perPerson * _travellers)} for all $_travellers)",
      );
    }

    buffer
      ..writeln()
      ..writeln()
      ..write("Plan yours free on Batasari - https://batasariapp.com");

    return buffer.toString();
  }

  void _openShare() {
    final cover = _guide?.coverImage;

    PlanShareSheet.show(
      context,
      data: PlanShareData(
        from: _routeFrom,
        to: _routeTo,
        when: _whenLabel,
        travellers: _travellers,
        open: _open,
        alone: _open ? _split.perPersonFor(1) : null,
        lines: _lines,
        perPerson: _perPerson,
        dayPlan: _dayPlanLines,
        coverAsset: cover != null && cover.startsWith("assets/") ? cover : null,
      ),
      text: _shareText,
    );
  }

  Future<void> _postTrip() async {
    if (!await VerifiedGate.ensureVerified(context) || !mounted) return;

    final split = _split;

    var notes = [
      _plan.text.trim(),
      _dayPlanLines.join("\n"),
      _costsNote(),
    ].where((s) => s.isNotEmpty).join("\n\n");

    if (notes.length > 900) notes = "${notes.substring(0, 897)}...";

    final posted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CreateCompanionTripScreen(
          category: "Weekend Trips",
          initialDestination: _routeTo,
          initialFromCity: _routeFrom,
          initialDates: _dates,
          initialNotes: notes,
          // What each pays for themselves and what's shared, so the post
          // works each person's figure out from how many have joined. It
          // used to post a train ticket times the group as a shared cost,
          // so a new post for four showed four tickets each.
          initialCostEach: split.each.round(),
          initialRoomCost: split.room.round(),
          initialCarCost: split.car.round(),
          initialSpots: _travellers > 1 ? _travellers - 1 : null,
        ),
      ),
    );

    if (posted == true && mounted) setState(() => _posted = true);
  }

  void _createTrip() {
    var name = "$_routeTo trip";
    if (name.length > 60) name = name.substring(0, 60);

    final budget = _lines.isEmpty
        ? ""
        : "Budget about ${formatRupees(_perPerson)} each "
              "(${_lines.map((l) => "${l.label.split(" · ").first.toLowerCase()} ${formatRupees(l.perPerson)}").join(", ")}).";

    var description = [
      _plan.text.trim(),
      _dayPlanLines.join("\n"),
      budget,
    ].where((s) => s.isNotEmpty).join("\n\n");

    if (description.length > 500) {
      description = "${description.substring(0, 497)}...";
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CreateGroupScreen(
          initialName: name,
          initialFromCity: _routeFrom,
          initialDestination: _routeTo,
          initialDates: _dates,
          initialDescription: description,
          startPrivate: true,
        ),
      ),
    );
  }
}
