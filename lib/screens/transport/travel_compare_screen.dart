import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/transport_model.dart';
import '../../models/trip_estimate.dart' show formatRupees;
import '../../services/affiliate_service.dart';
import '../../services/bus_booking_service.dart';
import '../../services/launch_service.dart';
import '../../services/transport_service.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

enum TravelMode { train, flight, bus }

enum _Sort { cheapest, fastest, best, leavesFirst }

/// Skyscanner's search for one adult, one way, economy, on [date], in
/// its own link format: lower-case airport codes, the date as yymmdd.
/// Its robot check stops automated browsers, so the link was checked by
/// hand: on Lokesh's phone on 28 Oct 2026, HYD to BLR opened on 5 Nov,
/// one adult, economy, 97 flights.
String skyscannerSearchUrl(String from, String to, DateTime date) {
  String two(int n) => n.toString().padLeft(2, "0");

  return "https://www.skyscanner.co.in/transport/flights/"
      "${from.toLowerCase()}/${to.toLowerCase()}/"
      "${two(date.year % 100)}${two(date.month)}${two(date.day)}/"
      "?adultsv2=1&cabinclass=economy&rtn=0";
}

/// Every way to make one journey, side by side (Lokesh, 25 Oct 2026, from
/// a flight-search app's screen: "if four trains are there, show the
/// price of four of them; ten buses, the ten buses; flights like that").
///
/// - Train / Flight / Bus at the top, each with its lowest fare.
/// - Trains: every train found for the day, each class with its fare.
///   Live where Indian Railways was asked just now, otherwise from its
///   official fare chart - the card says which.
/// - Flights: every flight, each once with every site selling it, and
///   (once the flight-price service is set up) the cheapest fare for
///   each day around the trip.
/// - Buses: bus companies share seats and fares only with booking
///   sites, so it's the sites, with the route filled in - no made-up
///   prices.
///
/// Batasari sells nothing here: Book opens IRCTC, the airline's seller
/// or the bus site, and the traveller pays them directly.
class TravelCompareScreen extends StatefulWidget {
  const TravelCompareScreen({
    super.key,
    required this.fromCity,
    required this.destination,
    required this.departureDate,
    this.travellers = 1,
    this.initialMode = TravelMode.train,
  });

  final String fromCity;
  final String destination;
  final DateTime departureDate;
  final int travellers;
  final TravelMode initialMode;

  @override
  State<TravelCompareScreen> createState() => _TravelCompareScreenState();
}

class _TravelCompareScreenState extends State<TravelCompareScreen> {
  static const _irctc = "https://www.irctc.co.in/nget/train-search";

  final _service = TransportService();

  late TravelMode _mode = widget.initialMode;
  late DateTime _date = _day(widget.departureDate);

  FareLookup? _trains;
  FareLookup? _flights;
  bool _trainsLoading = true;
  bool _flightsLoading = true;

  Map<DateTime, double> _flightDays = const {};

  List<AffiliatePartner> _busSites = const [];
  bool _busLoading = true;

  _Sort _trainSort = _Sort.cheapest;
  _Sort _flightSort = _Sort.cheapest;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  int get _travellers => math.max(1, widget.travellers);

  String get _from => widget.fromCity.split(",").first.trim();
  String get _to => widget.destination.split(",").first.trim();

  @override
  void initState() {
    super.initState();
    _loadFares();
    _loadDays();
    _loadBusSites();
  }

  // ============================================================
  // LOADING
  // ============================================================

  Future<void> _loadFares() async {
    final day = _date;

    setState(() {
      _trainsLoading = true;
      _flightsLoading = true;
    });

    Future<FareLookup?> ask(String type) async {
      try {
        return await _service.getFares(
          fromCity: widget.fromCity,
          destination: widget.destination,
          departureDate: day,
          transportType: type,
          // Every train, priced or not: a tap prices the rest.
          all: type == "Train",
        );
      } catch (_) {
        return null;
      }
    }

    final trains = ask("Train").then((lookup) {
      if (!mounted || day != _date) return;
      setState(() {
        _trains = lookup;
        _trainsLoading = false;
      });
    });

    final flights = ask("Flight").then((lookup) {
      if (!mounted || day != _date) return;
      setState(() {
        _flights = lookup;
        _flightsLoading = false;
      });
    });

    await Future.wait([trains, flights]);
  }

  /// The seven days in the strip: from three days before the trip's
  /// date, never before today.
  List<DateTime> get _stripDays {
    final today = _day(DateTime.now());
    final wanted = _day(widget.departureDate).subtract(const Duration(days: 3));
    final start = wanted.isBefore(today) ? today : wanted;

    return [for (var i = 0; i < 7; i++) start.add(Duration(days: i))];
  }

  Future<void> _loadDays() async {
    final days = _stripDays;
    final months = {
      for (final d in days) DateTime(d.year, d.month),
    };

    final found = <DateTime, double>{};

    for (final month in months) {
      found.addAll(
        await _service.getFlightDays(
          fromCity: widget.fromCity,
          destination: widget.destination,
          month: month,
        ),
      );
    }

    if (!mounted) return;

    setState(() {
      _flightDays = {
        for (final d in days)
          if (found[d] != null) d: found[d]!,
      };
    });
  }

  Future<void> _loadBusSites() async {
    final sites = await AffiliateService.partners("bus");

    if (!mounted) return;

    setState(() {
      _busSites = sites;
      _busLoading = false;
    });
  }

  void _pickDay(DateTime day) {
    if (day == _date) return;

    setState(() {
      _date = day;
      _tapped.clear();
      _notOnTrain.clear();
    });
    _loadFares();
  }

  // ============================================================
  // A TRAIN'S OTHER CLASSES, ON A TAP
  // ============================================================

  /// Fares asked for on a tap, by train and class; classes a train
  /// turned out not to have; "train|class" being asked about now.
  final Map<String, Map<String, double>> _tapped = {};
  final Map<String, Set<String>> _notOnTrain = {};
  final Set<String> _asking = {};

  /// The train's classes as they stand: its own, with any fare a tap
  /// found, less the ones it hasn't got.
  List<ClassFare> _classesOf(TransportModel t) {
    final found = _tapped[t.id] ?? const {};
    final missing = _notOnTrain[t.id] ?? const {};

    return [
      for (final c in t.classFares)
        if (!missing.contains(c.code))
          found[c.code] == null
              ? c
              : ClassFare(code: c.code, fare: found[c.code], live: true),
    ];
  }

  double? _lowestOf(TransportModel t) {
    final fares = _classesOf(t).map((c) => c.fare).whereType<double>();

    return fares.isEmpty ? null : fares.reduce(math.min);
  }

  /// The one class tapped, priced - RailRadar's free plan allows about
  /// 100 lookups a month (Lokesh, 25 Oct 2026), so never a whole train's.
  /// When today's are used up, ixigo shows every fare.
  Future<void> _askFare(TransportModel t, String code) async {
    final number = t.trainNameAndNumber.number;
    final from = t.fromCode ?? _trains?.fromHub?.code;
    final to = t.toCode ?? _trains?.toHub?.code;

    if (number == null || from == null || to == null) {
      _openIrctc();
      return;
    }

    final key = "${t.id}|$code";

    setState(() => _asking.add(key));

    try {
      final answer = await _service.getTrainFares(
        trainNumber: number,
        fromCode: from,
        toCode: to,
        date: _date,
        classes: [code],
      );

      if (!mounted) return;

      setState(() {
        _tapped.putIfAbsent(t.id, () => {}).addAll({
          for (final f in answer.fares)
            if (f.fare != null) f.code: f.fare!,
        });
        _notOnTrain.putIfAbsent(t.id, () => {}).addAll(answer.missing);
      });

      if (answer.missing.contains(code)) {
        _say("${t.trainNameAndNumber.name} has no $code.");
      } else if (answer.fares.isEmpty) {
        _sayFaresElsewhere();
      }
    } catch (_) {
      if (mounted) _sayFaresElsewhere();
    } finally {
      if (mounted) setState(() => _asking.remove(key));
    }
  }

  void _sayFaresElsewhere() {
    final ixigo = _trainSites.where((s) => s.slug == "ixigo").firstOrNull;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text("Today's free fare checks are used up. ixigo shows every fare."),
        behavior: SnackBarBehavior.floating,
        action: ixigo == null
            ? null
            : SnackBarAction(label: "Open ixigo", onPressed: () => _open(ixigo.url, "ixigo")),
      ),
    );
  }

  /// Train sites that open on the trip's stations - and its date, where
  /// they take one - each link checked by hand on 25 Oct 2026, on a
  /// phone and a computer. IRCTC books, but takes no route in its link.
  List<({String slug, String name, String line, String url})> get _trainSites {
    final codes = RegExp(r"^[A-Z]{1,6}$");
    final from = _trains?.fromHub?.code;
    final to = _trains?.toHub?.code;
    String two(int n) => n.toString().padLeft(2, "0");
    final dmy = "${two(_date.day)}-${two(_date.month)}-${_date.year}";
    final compact = "${two(_date.day)}${two(_date.month)}${_date.year}";
    final route = from != null && to != null && codes.hasMatch(from) && codes.hasMatch(to);

    return [
      if (route) ...[
        (
          slug: "ixigo",
          name: "ixigo",
          line: "Every train with seats and fares · opens your stations and date",
          url: "https://www.ixigo.com/search/result/train/$from/$to/$compact//1/0/0/0/ALL",
        ),
        (
          slug: "confirmtkt",
          name: "ConfirmTkt",
          line: "Seats, and the chance a waitlist confirms · opens your stations and date",
          url: "https://www.confirmtkt.com/rbooking-d/trains/from/$from/to/$to/$dmy",
        ),
        (
          slug: "railyatri",
          name: "RailYatri",
          line: "Trains, fares and live running status · opens your stations and date",
          url: "https://www.railyatri.in/booking/trains-between-stations?from_code=$from&to_code=$to&journey_date=$dmy",
        ),
        (
          slug: "erail",
          name: "erail",
          line: "Every train's timetable · opens your stations",
          url: "https://erail.in/trains-between-stations/$from/$to",
        ),
      ],
      (
        slug: "irctc",
        name: "IRCTC",
        line: "Indian Railways' own booking site · enter the route there",
        url: _irctc,
      ),
    ];
  }

  /// Flight sites that open on the trip's airports and date, checked by
  /// hand on 25 Oct 2026 on a phone and a computer. The free flight data
  /// misses airlines on Indian routes, so every list ends with them.
  /// Skyscanner (Lokesh, 28 Oct 2026: "add the sky scanner also for
  /// bookings") sends you on to the airline or booking site you pick.
  List<({String slug, String name, String line, String url})> get _flightSites {
    final codes = RegExp(r"^[A-Z]{3}$");
    final from = _flights?.fromHub?.code;
    final to = _flights?.toHub?.code;
    String two(int n) => n.toString().padLeft(2, "0");
    final iso = "${_date.year}-${two(_date.month)}-${two(_date.day)}";
    final compact = "${two(_date.day)}${two(_date.month)}${_date.year}";
    final airports = from != null && to != null && codes.hasMatch(from) && codes.hasMatch(to);
    final where = airports ? "$from to $to" : "$_from to $_to";

    return [
      (
        slug: "google",
        name: "Google Flights",
        line: "Every airline's flights and fares · opens your route and date",
        url: "https://www.google.com/travel/flights?q=${Uri.encodeComponent("Flights from $where on $iso one way")}",
      ),
      if (airports)
        (
          slug: "ixigo",
          name: "ixigo",
          line: "Flights from every airline, with Indian booking sites · opens your route and date",
          url: "https://www.ixigo.com/search/result/flight?from=$from&to=$to&date=$compact&adults=1&children=0&infants=0&class=e&source=Search%20Form",
        ),
      if (airports)
        (
          slug: "skyscanner",
          name: "Skyscanner",
          line: "Airlines and booking sites side by side · opens your route and date",
          url: skyscannerSearchUrl(from, to, _date),
        ),
    ];
  }

  List<Widget> _flightSiteTiles() {
    const colours = {
      "google": Color(0xFF1A73E8),
      "ixigo": Color(0xFFEC5B24),
      "skyscanner": Color(0xFF0062E3),
    };

    return [
      for (final site in _flightSites)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _SiteTile(
            initials: site.slug == "google" ? "G" : _initials(site.name),
            colour: colours[site.slug] ?? context.look.navy,
            name: site.name,
            line: site.line,
            onTap: () => _open(site.url, site.name),
          ),
        ),
    ];
  }

  static const _trainColours = {
    "ixigo": Color(0xFFEC5B24),
    "confirmtkt": Color(0xFF1E6FD9),
    "railyatri": Color(0xFFE5452B),
    "erail": Color(0xFF2E7D32),
    "irctc": Color(0xFF213D77),
  };

  List<Widget> _trainSiteTiles() {
    final l = context.look;

    return [
      for (final site in _trainSites)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _SiteTile(
            initials: site.slug == "irctc" ? "IR" : _initials(site.name),
            colour: _trainColours[site.slug] ?? l.navy,
            name: site.name,
            line: site.line,
            onTap: () => _open(site.url, site.name),
          ),
        ),
    ];
  }

  void _say(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
  }

  // ============================================================
  // FARES, SORTED
  // ============================================================

  /// A train's lowest known fare for sorting; one not priced yet last.
  double _trainFare(TransportModel t) => _lowestOf(t) ?? double.infinity;

  List<TransportModel> get _trainList => _trains?.options ?? const [];
  List<TransportModel> get _flightList => _flights?.options ?? const [];

  double? get _lowestTrain {
    final fares = _trainList.map(_lowestOf).whereType<double>();

    return fares.isEmpty ? null : fares.reduce(math.min);
  }

  double? get _lowestFlight => _flightList.isEmpty
      ? null
      : _flightList.map((f) => f.price).reduce(math.min);

  /// Price and time together, lower is better: each against the best of
  /// the day, so a flight at the cheapest fare and the shortest time
  /// scores 2.
  double _score(TransportModel f, double cheapest, int quickest) {
    final minutes = f.minutes;

    return f.price / cheapest + (minutes == null ? 2 : minutes / quickest);
  }

  List<TransportModel> _sorted(
    List<TransportModel> list,
    _Sort sort, {
    required double Function(TransportModel) fare,
  }) {
    final out = [...list];
    int byFare(TransportModel a, TransportModel b) => fare(a).compareTo(fare(b));

    switch (sort) {
      case _Sort.cheapest:
        out.sort(byFare);
      case _Sort.fastest:
        out.sort((a, b) {
          final x = a.minutes ?? 1 << 30;
          final y = b.minutes ?? 1 << 30;

          return x != y ? x.compareTo(y) : byFare(a, b);
        });
      case _Sort.leavesFirst:
        out.sort((a, b) => (a.leavesAt ?? 1 << 30).compareTo(b.leavesAt ?? 1 << 30));
      case _Sort.best:
        final cheapest = out.map(fare).reduce(math.min);
        final quickest = out
            .map((t) => t.minutes)
            .whereType<int>()
            .fold<int>(1 << 30, math.min);

        if (cheapest <= 0 || quickest == 1 << 30) {
          out.sort(byFare);
        } else {
          out.sort(
            (a, b) => _score(a, cheapest, quickest).compareTo(_score(b, cheapest, quickest)),
          );
        }
    }

    return out;
  }

  /// "CHEAPEST" / "FASTEST" for trains; "BEST VALUE" / "FASTEST" for
  /// flights - each on one card only, and only when there's a choice.
  Map<TransportModel, String> _badges(
    List<TransportModel> list, {
    required bool flights,
  }) {
    if (list.length < 2) return const {};

    final fare = flights ? (TransportModel t) => t.price : _trainFare;
    final cheapest = list.map(fare).reduce(math.min);

    // Nothing priced yet: no "cheapest" to mark.
    if (cheapest == double.infinity) return const {};
    final timed = list.where((t) => t.minutes != null).toList();
    final quickest = timed.isEmpty
        ? null
        : timed.reduce((a, b) => a.minutes! <= b.minutes! ? a : b);

    final TransportModel first;

    if (flights && quickest != null) {
      first = list.reduce(
        (a, b) => _score(a, cheapest, quickest.minutes!) <= _score(b, cheapest, quickest.minutes!) ? a : b,
      );
    } else {
      first = list.reduce((a, b) => fare(a) <= fare(b) ? a : b);
    }

    return {
      first: flights ? "BEST VALUE" : "CHEAPEST",
      if (quickest != null && !identical(quickest, first)) quickest: "FASTEST",
    };
  }

  // ============================================================
  // ACTIONS
  // ============================================================

  Future<void> _open(String? url, String what) async {
    final ok = await LaunchService.openBooking(url);

    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Could not open $what."),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _openIrctc() => _open(_irctc, "IRCTC");

  Future<void> _openBusSite(AffiliatePartner site) async {
    final opened = await AffiliateService.open(
      slug: site.slug,
      fromCity: widget.fromCity,
      destination: widget.destination,
      date: _date,
    );

    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Could not open ${site.name}."),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showSellers(TransportModel flight) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) {
        final l = sheet.look;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  "Sites selling ${flight.flightNumber ?? flight.operatorName}",
                  style: LookText.heading(21, color: l.ink),
                ),
                const SizedBox(height: 4),
                Text(
                  "Cheapest first. You book and pay on their site.",
                  style: TextStyle(fontSize: 13, color: l.soft),
                ),
                const SizedBox(height: 12),
                for (final s in flight.sellers)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      s.name,
                      style: TextStyle(fontWeight: FontWeight.w600, color: l.ink),
                    ),
                    subtitle: Text(
                      "${formatRupees(s.price)} per person",
                      style: TextStyle(color: l.soft),
                    ),
                    trailing: Icon(Icons.open_in_new, size: 18, color: l.navy),
                    onTap: s.url == null
                        ? null
                        : () {
                            Navigator.pop(sheet);
                            _open(s.url, s.name);
                          },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Scaffold(
      backgroundColor: l.canvas,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
          children: [
            _header(),
            const SizedBox(height: 14),
            _modeTabs(),
            const SizedBox(height: 14),
            ...switch (_mode) {
              TravelMode.train => _trainTab(),
              TravelMode.flight => _flightTab(),
              TravelMode.bus => _busTab(),
            },
          ],
        ),
      ),
    );
  }

  Widget _header() {
    final l = context.look;
    final who = _travellers == 1 ? "1 traveller" : "$_travellers travellers";

    return Row(
      children: [
        const LookBackButton(),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: _from),
                    TextSpan(
                      text: "  →  ",
                      style: TextStyle(color: l.accent),
                    ),
                    TextSpan(text: _to),
                  ],
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: LookText.heading(20, color: l.ink),
              ),
              const SizedBox(height: 2),
              Text(
                "${_dayName(_date)} · $who",
                style: TextStyle(fontSize: 12.5, color: l.soft),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // Changing the places, date or travellers happens in the plan.
        SizedBox(
          width: 52,
          child: TextButton(
            onPressed: () => Navigator.maybePop(context),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              foregroundColor: l.navy,
            ),
            child: const Text(
              "Edit",
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
          ),
        ),
      ],
    );
  }

  static const _weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
  static const _months = [
    "Jan", "Feb", "Mar", "Apr", "May", "Jun",
    "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
  ];

  static String _dayName(DateTime d) =>
      "${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}";

  // ============================================================
  // TRAIN / FLIGHT / BUS
  // ============================================================

  Widget _modeTabs() {
    final train = _lowestTrain;
    final flight = _lowestFlight;
    final cheaper = train != null && flight != null
        ? (train <= flight ? TravelMode.train : TravelMode.flight)
        : null;
    final sites = _busSites.length + (_abhiBusUrl == null ? 0 : 1);

    String line(TravelMode m) => switch (m) {
      TravelMode.train =>
        _trainsLoading
            ? "Checking…"
            : train != null
            ? "from ${formatRupees(train)}"
            : _trainList.isNotEmpty
            ? "${_trainList.length} train${_trainList.length == 1 ? "" : "s"}"
            : "Train sites",
      TravelMode.flight =>
        _flightsLoading
            ? "Checking…"
            : flight != null
            ? "from ${formatRupees(flight)}"
            : "Search flights",
      TravelMode.bus =>
        _busLoading
            ? "Booking sites"
            : "$sites booking site${sites == 1 ? "" : "s"}",
    };

    return Row(
      children: [
        for (final m in TravelMode.values) ...[
          if (m != TravelMode.train) const SizedBox(width: 8),
          Expanded(
            child: _ModeTab(
              mode: m,
              line: line(m),
              selected: _mode == m,
              cheapest: cheaper == m,
              onTap: () => setState(() => _mode = m),
            ),
          ),
        ],
      ],
    );
  }

  Widget _sortChips(List<(_Sort, String)> sorts, _Sort current, ValueChanged<_Sort> pick) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (sort, label) in sorts) ...[
            _Chip(
              label: label,
              selected: sort == current,
              onTap: () => setState(() => pick(sort)),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // Trains
  // ------------------------------------------------------------

  List<Widget> _trainTab() {
    if (_trainsLoading) return [_Loading(text: "Checking trains for ${_dayName(_date)}…")];

    final list = _sorted(_trainList, _trainSort, fare: _trainFare);

    if (list.isEmpty) {
      final l = context.look;

      return [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: l.card(radius: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Every train, on these sites", style: LookText.heading(20, color: l.ink)),
              const SizedBox(height: 6),
              Text(
                _trains?.status == "none"
                    ? "No direct train between these stations on ${_dayName(_date)}. These sites show other days and connecting trains."
                    : "They show every train between your stations, its seats and fares. Book on IRCTC or any of them.",
                style: TextStyle(fontSize: 13.5, height: 1.45, color: l.soft),
              ),
            ],
          ),
        ),
        const _GroupLabel("TRAIN SITES"),
        ..._trainSiteTiles(),
      ];
    }

    final badges = _badges(list, flights: false);
    final anyChart = list.any((t) => _classesOf(t).any((c) => c.fare != null && !c.live));
    final anyToTap = list.any((t) => _classesOf(t).any((c) => c.fare == null));
    final from = _trains?.fromHub?.name;
    final to = _trains?.toHub?.name;

    return [
      _sortChips(
        const [
          (_Sort.cheapest, "Cheapest"),
          (_Sort.fastest, "Fastest"),
          (_Sort.leavesFirst, "Leaves first"),
        ],
        _trainSort,
        (s) => _trainSort = s,
      ),
      const SizedBox(height: 12),
      for (final t in list)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _TrainCard(
            train: t,
            classes: _classesOf(t),
            badge: badges[t],
            fromStation: t.boardingPoints.isNotEmpty ? t.boardingPoints.first.name : from,
            toStation: t.droppingPoints.isNotEmpty ? t.droppingPoints.first.name : to,
            asking: {
              for (final c in _classesOf(t))
                if (_asking.contains("${t.id}|${c.code}")) c.code,
            },
            onTapFare: (code) => _askFare(t, code),
            onBook: _openIrctc,
          ),
        ),
      _Note(
        icon: Icons.info_outline,
        text: [
          if (anyChart)
            "⚡ Live fares come from Indian Railways; the others from its official fare chart, and trains whose price rises with demand show \"from\"."
          else if (list.any((t) => _classesOf(t).any((c) => c.fare != null)))
            "⚡ Live fares come from Indian Railways for ${_dayName(_date)}.",
          if (anyToTap) "Tap a class to see its fare.",
          "Seats and booking: IRCTC or the sites below.",
        ].join(" "),
      ),
      const _GroupLabel("EVERY TRAIN AND FARE ON"),
      ..._trainSiteTiles(),
    ];
  }

  // ------------------------------------------------------------
  // Flights
  // ------------------------------------------------------------

  Widget? _dayStrip() {
    if (_flightDays.isEmpty) return null;

    final days = _stripDays;
    final lowest = _flightDays.values.reduce(math.min);

    return SizedBox(
      height: 66,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: days.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final d = days[i];
          final price = _flightDays[d];

          return _DayTile(
            label: "${_weekdays[d.weekday - 1]} ${d.day}",
            price: price == null ? "–" : formatRupees(price),
            lowest: price != null && price == lowest,
            selected: d == _date,
            onTap: () => _pickDay(d),
          );
        },
      ),
    );
  }

  List<Widget> _flightTab() {
    final strip = _dayStrip();
    final top = [if (strip != null) ...[strip, const SizedBox(height: 12)]];

    if (_flightsLoading) {
      return [...top, _Loading(text: "Checking flights for ${_dayName(_date)}…")];
    }

    final list = _sorted(_flightList, _flightSort, fare: (f) => f.price);

    if (list.isEmpty) {
      return [
        ...top,
        _Message(
          icon: Icons.flight_outlined,
          title: _flights?.status == "none" ? "No flights on this route" : "Every flight, on these sites",
          text: _flights?.status == "none"
              ? "No airport near enough at one end, or no flights found for ${_dayName(_date)}. These sites can show other days."
              : "We couldn't check flights right now. These sites show every airline's flights and fares.",
        ),
        const _GroupLabel("FLIGHT SITES"),
        ..._flightSiteTiles(),
      ];
    }

    final badges = _badges(list, flights: true);
    final recently = list.any((f) => f.foundRecently);

    return [
      ...top,
      _sortChips(
        const [
          (_Sort.cheapest, "Cheapest"),
          (_Sort.fastest, "Fastest"),
          (_Sort.best, "Best"),
        ],
        _flightSort,
        (s) => _flightSort = s,
      ),
      const SizedBox(height: 12),
      for (final f in list)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _FlightCard(
            flight: f,
            badge: badges[f],
            travellers: _travellers,
            fromCode: _flights?.fromHub?.code,
            toCode: _flights?.toHub?.code,
            onBook: () => _open(f.providerBookingUrl, f.seller ?? "the booking page"),
            onSellers: f.sellers.length > 1 ? () => _showSellers(f) : null,
          ),
        ),
      _Note(
        icon: Icons.info_outline,
        text: recently
            ? "Prices people found in the last 2 days. The final price is on the seller's site - you book and pay them directly."
            : "Prices checked for ${_dayName(_date)}. The final price is on the seller's site - you book and pay them directly.",
      ),
      const _GroupLabel("EVERY FLIGHT ON"),
      ..._flightSiteTiles(),
    ];
  }

  // ------------------------------------------------------------
  // Buses
  // ------------------------------------------------------------

  String? get _abhiBusUrl => BusBookingService.buildBookingUrl(
    fromCity: widget.fromCity,
    destination: widget.destination,
    departureDate: _date,
  );

  static const _stateBuses = {"tgsrtc", "apsrtc", "ksrtc", "msrtc", "tnstc", "setc", "gsrtc", "rsrtc", "upsrtc", "hrtc", "osrtc"};
  static const _allBuses = {"redbus", "abhibus"};

  /// Sites whose link carries the date as well as the route.
  static const _datedBuses = {"abhibus"};

  static const _busLines = {
    "redbus": "Private and state buses, with seat maps and reviews",
    "abhibus": "Private buses and APSRTC, TGSRTC",
    "nuego": "Electric AC coaches",
    "flixbus": "Intercity coaches",
    "tgsrtc": "Telangana state buses",
    "apsrtc": "Andhra Pradesh state buses",
  };

  static const _busColours = {
    "redbus": Color(0xFFD63941),
    "abhibus": Color(0xFFE3632A),
    "nuego": Color(0xFF1F9D8B),
    "flixbus": Color(0xFF73D700),
    "tgsrtc": Color(0xFF1F7A55),
    "apsrtc": Color(0xFF17458F),
  };

  List<Widget> _busTab() {
    final l = context.look;

    if (_busLoading) return [const _Loading(text: "Finding bus booking sites…")];

    final abhi = _abhiBusUrl;
    final all = _busSites.where((s) => _allBuses.contains(s.slug)).toList();
    final state = _busSites.where((s) => _stateBuses.contains(s.slug)).toList();
    final companies = _busSites
        .where((s) => !_allBuses.contains(s.slug) && !_stateBuses.contains(s.slug))
        .toList();

    Widget site(String slug, String name, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _SiteTile(
        initials: _initials(name),
        colour: _busColours[slug] ?? l.navy,
        name: name,
        line: [
          if (_busLines[slug] != null) _busLines[slug]!,
          _stateBuses.contains(slug)
              ? "enter the route on their site"
              : _datedBuses.contains(slug)
              ? "opens your route and date"
              : "opens your route",
        ].join(" · "),
        onTap: onTap,
      ),
    );

    if (abhi == null && _busSites.isEmpty) {
      return [
        const _Message(
          icon: Icons.directions_bus_outlined,
          title: "Bus sites",
          text: "No bus booking sites are available right now. Check your connection and try again.",
        ),
      ];
    }

    return [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: l.card(radius: 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Every bus, on their sites", style: LookText.heading(20, color: l.ink)),
            const SizedBox(height: 6),
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: "Bus companies share their seats and fares only with booking sites, so we don't guess them. Pick one - it opens on ",
                  ),
                  TextSpan(
                    text: "$_from → $_to",
                    style: TextStyle(fontWeight: FontWeight.w600, color: l.ink),
                  ),
                  TextSpan(text: ". Look for ${_dayName(_date)}."),
                ],
              ),
              style: TextStyle(fontSize: 13.5, height: 1.45, color: l.soft),
            ),
          ],
        ),
      ),
      if (abhi != null || all.isNotEmpty) ...[
        const _GroupLabel("ALL BUSES"),
        if (abhi != null) site("abhibus", "AbhiBus", () => _open(abhi, "AbhiBus")),
        for (final s in all) site(s.slug, s.name, () => _openBusSite(s)),
      ],
      if (companies.isNotEmpty) ...[
        const _GroupLabel("BUS COMPANIES"),
        for (final s in companies) site(s.slug, s.name, () => _openBusSite(s)),
      ],
      if (state.isNotEmpty) ...[
        const _GroupLabel("STATE BUSES"),
        for (final s in state) site(s.slug, s.name, () => _openBusSite(s)),
      ],
      const _Note(
        icon: Icons.info_outline,
        text: "No made-up prices: the bus, the seat and the fare you see are the real ones, on their site. Batasari may earn a small commission at no extra cost to you.",
      ),
    ];
  }

  static String _initials(String name) {
    final letters = name.replaceAll(RegExp(r"[^A-Za-z]"), "");

    if (letters.length <= 2) return letters.toUpperCase();

    // "redBus" -> "rB", "AbhiBus" -> "AB", "TGSRTC" -> "TG".
    final capitals = letters.substring(1).replaceAll(RegExp(r"[^A-Z]"), "");

    return capitals.isEmpty ? letters.substring(0, 2) : "${letters[0]}${capitals[0]}";
  }
}

// ==============================================================
// PIECES
// ==============================================================

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.mode,
    required this.line,
    required this.selected,
    required this.cheapest,
    required this.onTap,
  });

  final TravelMode mode;
  final String line;
  final bool selected;
  final bool cheapest;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final label = switch (mode) {
      TravelMode.train => "Train",
      TravelMode.flight => "Flight",
      TravelMode.bus => "Bus",
    };
    final icon = switch (mode) {
      TravelMode.train => Icons.train,
      TravelMode.flight => Icons.flight,
      TravelMode.bus => Icons.directions_bus,
    };
    final fg = selected ? l.onNavy : l.ink;
    final soft = selected ? l.onNavy.withValues(alpha: 0.82) : l.soft;
    final green = selected
        ? const Color(0xFF9BE3C1)
        : l.success;

    return Semantics(
      button: true,
      selected: selected,
      label: "$label, $line",
      excludeSemantics: true,
      child: Material(
        color: selected ? l.navy : l.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 9),
            child: Column(
              children: [
                Icon(icon, size: 20, color: soft),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: fg),
                ),
                const SizedBox(height: 1),
                Text(
                  line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: cheapest ? green : soft,
                    fontWeight: cheapest ? FontWeight.w600 : FontWeight.w400,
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

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? l.wash : l.surface,
        shape: StadiumBorder(
          side: selected ? BorderSide(color: l.navy, width: 1.5) : BorderSide.none,
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? l.navy : l.soft,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile({
    required this.label,
    required this.price,
    required this.lowest,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String price;
  final bool lowest;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Semantics(
      button: true,
      selected: selected,
      label: "$label, $price${lowest ? ", lowest" : ""}",
      excludeSemantics: true,
      child: Material(
        color: l.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: selected ? BorderSide(color: l.navy, width: 2) : BorderSide.none,
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: 66,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // One line each: a long day or a big fare shortens rather
                // than push the box taller than its strip.
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: l.soft),
                ),
                const SizedBox(height: 1),
                Text(
                  price,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: lowest ? l.success : l.ink,
                  ),
                ),
                if (lowest)
                  Text(
                    "LOWEST",
                    style: LookText.caps(color: l.success, size: 8.5),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A card's tint and label: green for the best price, blue for the
/// quickest.
class _Badge extends StatelessWidget {
  const _Badge(this.text);

  final String text;

  bool get isFast => text == "FASTEST";

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final colour = isFast ? l.navy : l.success;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(isFast ? Icons.bolt : Icons.star_rounded, size: 15, color: colour),
          const SizedBox(width: 4),
          Text(text, style: LookText.caps(color: colour, size: 11)),
        ],
      ),
    );
  }

  static BoxDecoration cardFor(BuildContext context, String? badge) {
    final l = context.look;

    if (badge == null) return l.card(radius: 22);

    final tint = badge == "FASTEST"
        ? l.navy.withValues(alpha: l.isDark ? 0.18 : 0.06)
        : l.success.withValues(alpha: l.isDark ? 0.20 : 0.09);

    return l.card(radius: 22).copyWith(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0, 0.42],
        colors: [Color.alphaBlend(tint, l.surface), l.surface],
      ),
    );
  }
}

class _TimesRow extends StatelessWidget {
  const _TimesRow({
    required this.leaves,
    required this.from,
    required this.arrives,
    required this.to,
    required this.length,
    required this.under,
  });

  final String leaves;
  final String? from;
  final String arrives;
  final String? to;
  final String length;
  final Widget? under;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final time = TextStyle(fontSize: 19, fontWeight: FontWeight.w600, color: l.ink);
    final place = TextStyle(fontSize: 11.5, color: l.soft);

    // The ends shrink before anything overflows: a long station name
    // ("Hazrat Nizamuddin") ends in "…", and big text sizes scale down.
    // Arrival keeps to the right edge.
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Flexible(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(leaves, style: time),
              ),
              if (from != null)
                Text(from!, style: place, maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
        Expanded(
          flex: 3,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              children: [
                Text(length, style: place, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(child: Divider(color: l.rule, height: 1, thickness: 1.5)),
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(color: l.faint, shape: BoxShape.circle),
                    ),
                    Expanded(child: Divider(color: l.rule, height: 1, thickness: 1.5)),
                  ],
                ),
                const SizedBox(height: 4),
                ?under,
              ],
            ),
          ),
        ),
        Flexible(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(arrives, style: time),
              ),
              if (to != null)
                Text(
                  to!,
                  style: place,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BookButton extends StatelessWidget {
  const _BookButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: l.navy,
        foregroundColor: l.onNavy,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: const StadiumBorder(),
      ),
      iconAlignment: IconAlignment.end,
      icon: const Icon(Icons.open_in_new, size: 16),
      label: const Text("Book", style: TextStyle(fontWeight: FontWeight.w600)),
    );
  }
}

class _TrainCard extends StatelessWidget {
  const _TrainCard({
    required this.train,
    required this.classes,
    required this.badge,
    required this.fromStation,
    required this.toStation,
    required this.asking,
    required this.onTapFare,
    required this.onBook,
  });

  final TransportModel train;

  /// Its classes as they stand - with fares a tap found.
  final List<ClassFare> classes;
  final String? badge;
  final String? fromStation;
  final String? toStation;

  /// Classes whose fares are being asked for.
  final Set<String> asking;
  final ValueChanged<String> onTapFare;
  final VoidCallback onBook;

  static const _days = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"];

  String? get _runs {
    final days = train.runDays.where(_days.contains).toSet();

    if (days.isEmpty) return null;
    if (days.length == 7) return "Runs daily";

    return [
      for (final d in _days)
        if (days.contains(d)) "${d[0].toUpperCase()}${d.substring(1)}",
    ].join(" · ");
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final who = train.trainNameAndNumber;
    final fares = classes.map((c) => c.fare).whereType<double>();
    final cheapest = fares.isEmpty ? null : fares.reduce(math.min);
    final runs = _runs;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: _Badge.cardFor(context, badge),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (badge != null) _Badge(badge!),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: who.name),
                if (who.number != null)
                  TextSpan(
                    text: "  ${who.number}",
                    style: TextStyle(fontSize: 12, color: l.faint, fontWeight: FontWeight.w500),
                  ),
              ],
            ),
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: l.ink),
          ),
          if (runs != null)
            Text(runs, style: TextStyle(fontSize: 11.5, color: l.soft)),
          const SizedBox(height: 10),
          _TimesRow(
            leaves: train.departure,
            from: fromStation,
            arrives: train.arrival,
            to: toStation,
            length: train.duration,
            under: train.trainType == null
                ? null
                : Text(train.trainType!, style: TextStyle(fontSize: 11.5, color: l.soft)),
          ),
          if (classes.isNotEmpty) ...[
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, box) {
                final width = (box.maxWidth - 3 * 6) / 4;

                return Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final c in classes)
                      SizedBox(
                        width: width,
                        child: _ClassChip(
                          fare: c,
                          highlight: badge == "CHEAPEST" && c.fare != null && c.fare == cheapest,
                          asking: asking.contains(c.code),
                          onTap: c.fare == null && !asking.contains(c.code)
                              ? () => onTapFare(c.code)
                              : null,
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  "Seats and booking on IRCTC",
                  style: TextStyle(fontSize: 12.5, color: l.soft),
                ),
              ),
              _BookButton(onPressed: onBook),
            ],
          ),
        ],
      ),
    );
  }
}

class _ClassChip extends StatelessWidget {
  const _ClassChip({
    required this.fare,
    required this.highlight,
    this.asking = false,
    this.onTap,
  });

  final ClassFare fare;
  final bool highlight;

  /// Its fare is being asked for.
  final bool asking;

  /// Asks for the fare; only for a class not priced yet.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final price = fare.fare;
    final note = price == null
        ? (asking ? "asking…" : "tap for fare")
        : fare.live
        ? "⚡ Live"
        : fare.from
        ? "from"
        : "fare chart";

    return Semantics(
      button: onTap != null,
      label: price == null
          ? "${fare.code}, fare not asked yet, tap to see it"
          : "${fare.code}, ${formatRupees(price)}, $note",
      excludeSemantics: true,
      child: Material(
        color: highlight ? l.success.withValues(alpha: l.isDark ? 0.18 : 0.07) : l.raised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: highlight ? BorderSide(color: l.success, width: 1.5) : BorderSide.none,
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 7, 4, 6),
            // Each line scales down rather than overflow a narrow chip.
            child: Column(
              children: [
                for (final (text, style) in [
                  (fare.code, TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: l.soft)),
                  (
                    price == null ? "₹ ?" : formatRupees(price),
                    TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: price == null ? l.navy : l.ink,
                    ),
                  ),
                  (
                    note,
                    TextStyle(
                      fontSize: 11,
                      color: price == null ? l.navy : fare.live ? l.success : l.faint,
                      fontWeight: fare.live || price == null ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ])
                  FittedBox(fit: BoxFit.scaleDown, child: Text(text, style: style)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FlightCard extends StatelessWidget {
  const _FlightCard({
    required this.flight,
    required this.badge,
    required this.travellers,
    required this.fromCode,
    required this.toCode,
    required this.onBook,
    required this.onSellers,
  });

  final TransportModel flight;
  final String? badge;
  final int travellers;
  final String? fromCode;
  final String? toCode;
  final VoidCallback onBook;
  final VoidCallback? onSellers;

  static const _colours = {
    "6E": Color(0xFF1C2D8F),
    "IX": Color(0xFFD9541E),
    "AI": Color(0xFFB3122E),
    "QP": Color(0xFFE8602C),
    "SG": Color(0xFFD7262F),
    "UK": Color(0xFF5B2C6F),
    "S5": Color(0xFF1F7A55),
  };

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final code = (flight.airlineCode ?? "").toUpperCase();
    final airline = flight.airline ?? flight.provider;
    final stops = flight.stops ?? 0;
    final more = flight.sellers.length - 1;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: _Badge.cardFor(context, badge),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (badge != null) _Badge(badge!),
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _colours[code] ?? l.navy,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  code.isEmpty ? "✈" : code,
                  style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      airline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: l.ink),
                    ),
                    if (flight.flightNumber != null)
                      Text(flight.flightNumber!, style: TextStyle(fontSize: 11.5, color: l.soft)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatRupees(flight.price),
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: l.ink),
                  ),
                  Text(
                    travellers > 1
                        ? "${formatRupees(flight.price * travellers)} for $travellers"
                        : "per person",
                    style: TextStyle(fontSize: 11, color: l.soft),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          _TimesRow(
            leaves: flight.departure,
            from: fromCode,
            arrives: flight.arrivalNextDay ? "${flight.arrival} +1" : flight.arrival,
            to: toCode,
            length: flight.duration,
            under: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: (stops == 0 ? l.success : l.accent).withValues(alpha: l.isDark ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                stops == 0
                    ? "Non-stop"
                    : "$stops stop${stops > 1 ? "s" : ""}${flight.stopCities == null ? "" : " · ${flight.stopCities}"}",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: stops == 0 ? l.success : l.accent,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      "via ${flight.seller ?? flight.provider}",
                      style: TextStyle(fontSize: 12, color: l.soft),
                    ),
                    if (more > 0 && onSellers != null)
                      InkWell(
                        onTap: onSellers,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            " · $more more",
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: l.navy),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              _BookButton(onPressed: onBook),
            ],
          ),
        ],
      ),
    );
  }
}

class _SiteTile extends StatelessWidget {
  const _SiteTile({
    required this.initials,
    required this.colour,
    required this.name,
    required this.line,
    required this.onTap,
  });

  final String initials;
  final Color colour;
  final String name;
  final String line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Material(
      color: l.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: colour, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  initials,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: l.ink)),
                    const SizedBox(height: 1),
                    Text(line, style: TextStyle(fontSize: 12, height: 1.35, color: l.soft)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text("Open", style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: l.navy)),
              const SizedBox(width: 4),
              Icon(Icons.open_in_new, size: 15, color: l.navy),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
      child: CapsLabel(text, color: context.look.soft),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: l.success),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 12, height: 1.45, color: l.soft)),
          ),
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
      decoration: l.card(radius: 22),
      child: Column(
        children: [
          SizedBox.square(
            dimension: 26,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: l.navy),
          ),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: l.soft)),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: l.card(radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: l.navy),
          const SizedBox(height: 8),
          Text(title, style: LookText.heading(20, color: l.ink)),
          const SizedBox(height: 6),
          Text(text, style: TextStyle(fontSize: 13.5, height: 1.45, color: l.soft)),
        ],
      ),
    );
  }
}
