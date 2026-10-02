import 'package:flutter/material.dart';

import '../../data/destination_data.dart';
import '../../models/destination_model.dart';
import '../../models/transport_model.dart';
import '../../services/affiliate_service.dart';
import '../../services/launch_service.dart';
import '../../services/share_service.dart';
import '../../services/transport_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/book_bus_sheet.dart';
import '../../widgets/place_search_field.dart';
import '../explore/create_companion_trip_screen.dart';
import '../groups/create_group_screen.dart';
import '../transport/transport_selection_screen.dart';

/// Plan a trip: where, when, how many - and what it will cost.
///
/// Laid out the way the owner sketched it, which is the way people
/// actually plan: pick how you'll get there, where you'll stay, how
/// you'll eat and what you'll do there, and see the total - only what
/// is ticked, per person and for the whole group. Then post it so
/// others can ask to join, or make it a private squad with friends.
///
/// It replaced "Compare trip costs", which showed two fixed totals
/// (cheapest and comfortable) that nobody could adjust to their own
/// trip, and which could only be found at the bottom of a destination
/// page.
///
/// Train and flight fares are live. Bus, driving, stays, food and local
/// travel are typical figures, labelled as estimates wherever they
/// appear - good for planning, not a quote.
class TripCompareScreen extends StatefulWidget {
  const TripCompareScreen({super.key, this.initialDestination});

  final String? initialDestination;

  @override
  State<TripCompareScreen> createState() => _TripCompareScreenState();
}

// ------------------------------------------------------------
// ESTIMATE RATES
// ------------------------------------------------------------
//
// Typical figures for Telangana and Andhra Pradesh in 2026, used only
// where there is no live price.

/// State bus, express to AC sleeper, rupees per km per person.
const double _busLowPerKm = 1.1;
const double _busHighPerKm = 2.0;

/// Fuel plus a share of tolls for a hatchback, rupees per km per car.
const double _carPerKm = 8.0;
const int _carSeats = 4;

/// Per room per night, two to a room.
const int _stayBudget = 1200;
const int _stayMid = 2500;
const int _stayComfort = 4500;

/// Per person per day.
const int _foodBudget = 500;
const int _foodComfort = 900;

/// Autos, cabs and local buses at the destination, per person per day.
const int _localPerDay = 250;

enum _Way { train, bus, car, flight }

class _TripCompareScreenState extends State<TripCompareScreen> {
  final _from = TextEditingController(text: "Hyderabad");
  late final TextEditingController _to = TextEditingController(
    text: widget.initialDestination ?? "",
  );

  /// "The plan" from the sketch: what they want to do there, in their
  /// own words. Goes into the trip post or squad description.
  final _plan = TextEditingController();

  late DateTimeRange _dates = _nextWeekend();
  int _travellers = 2;

  bool _comparing = false;
  bool _compared = false;

  List<TransportModel> _trains = const [];
  List<TransportModel> _flights = const [];

  /// Whether the fare service answered (even if with nothing), as
  /// opposed to being unreachable or not knowing the route.
  bool _trainChecked = true;
  bool _flightChecked = true;

  /// Whether a hotel booking partner is live, so "Find stays" is worth
  /// drawing. False until a programme approves Batasari - then the
  /// button appears with no app release (see affiliate_partners).
  bool _staysPartner = false;

  // What the traveller has picked. Only these count towards the total.
  _Way? _way;
  int? _stay;
  int? _food;
  bool _local = true;
  bool _tickets = true;

  /// The first result gets sensible picks (the cheapest way there, a
  /// budget stay, simple food); after that, their own choices stand.
  bool _picked = false;

  static const List<(String, int)> _stayTiers = [
    ("Budget", _stayBudget),
    ("Mid-range", _stayMid),
    ("Comfort", _stayComfort),
  ];

  static const List<(String, int)> _foodTiers = [
    ("Simple", _foodBudget),
    ("Comfortable", _foodComfort),
  ];

  @override
  void initState() {
    super.initState();

    AffiliateService.partners("hotel").then((found) {
      if (mounted) setState(() => _staysPartner = found.isNotEmpty);
    });
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    _plan.dispose();
    super.dispose();
  }

  static DateTimeRange _nextWeekend() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var saturday = today.add(
      Duration(days: (DateTime.saturday - today.weekday) % 7),
    );

    if (saturday == today) saturday = today.add(const Duration(days: 7));

    return DateTimeRange(
      start: saturday,
      end: saturday.add(const Duration(days: 1)),
    );
  }

  int get _days => _dates.end.difference(_dates.start).inDays + 1;
  int get _nights => _days - 1;
  int get _rooms => (_travellers / 2).ceil();

  /// The destination's guide, when there is one.
  Destination? get _guide {
    final to = _to.text.trim().toLowerCase();

    for (final d in destinations) {
      if (d.name.toLowerCase() == to) return d;
    }

    return null;
  }

  /// Road distance from Hyderabad, from the destination list - which
  /// records exactly that for every destination. Null when the trip
  /// does not start in Hyderabad or goes somewhere not on the list,
  /// and then the road estimates are simply not shown.
  int? get _roadKm {
    final from = _from.text.trim().toLowerCase();

    if (!from.contains("hyderabad") && !from.contains("secunderabad")) {
      return null;
    }

    return _guide?.distanceKm;
  }

  Future<void> _pickDates() async {
    final now = DateTime.now();

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
      initialDateRange: _dates,
    );

    if (picked != null) {
      setState(() {
        _dates = picked;
        _compared = false;
      });
    }
  }

  Future<void> _compare() async {
    if (_to.text.trim().isEmpty || _from.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Where from, and where to?")),
      );
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() => _comparing = true);

    final service = TransportService();

    Future<({List<TransportModel> options, String? status})> fares(
      String type,
    ) => service
        .getFares(
          fromCity: _from.text.trim(),
          destination: _to.text.trim(),
          departureDate: _dates.start,
          transportType: type,
        )
        .catchError(
          (_) => (options: <TransportModel>[], status: "unavailable"),
        );

    final results = await Future.wait([fares("Train"), fares("Flight")]);

    if (!mounted) return;

    setState(() {
      // Live fares only. A demo fare in a plan would be worse than
      // none - it would be the one number presented as real.
      _trains = results[0].options
          .where((t) => t.isLive && t.price > 0)
          .toList();
      _flights = results[1].options
          .where((t) => t.isLive && t.price > 0)
          .toList();
      _trainChecked = results[0].status != "unavailable";
      _flightChecked = results[1].status != "unavailable";
      _comparing = false;
      _compared = true;
      _applyPicks();
    });
  }

  void _applyPicks() {
    // A way that no longer has a price (new dates, new place) can't
    // stay picked.
    if (_way != null && _wayPP(_way!) == null) _way = null;

    if (!_picked) {
      _way = _cheapestWay;
      _stay = 0;
      _food = 0;
      _picked = true;
    }
  }

  double? _cheapest(List<TransportModel> options) {
    if (options.isEmpty) return null;

    return options.map((o) => o.price).reduce((a, b) => a < b ? a : b);
  }

  String _money(num value) {
    final v = value.round();
    final s = v.toString();

    if (s.length <= 3) return "₹$s";

    // Indian grouping: 1,23,456.
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final groups = <String>[];

    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }

    if (rest.isNotEmpty) groups.insert(0, rest);

    return "₹${groups.join(",")},$last3";
  }

  // Per person figures ------------------------------------------------

  /// Return journey, per person. Live fares are one way.
  double? get _trainPP {
    final c = _cheapest(_trains);
    return c == null ? null : c * 2;
  }

  double? get _flightPP {
    final c = _cheapest(_flights);
    return c == null ? null : c * 2;
  }

  (double, double)? get _busPP {
    final km = _roadKm;
    if (km == null) return null;
    return (km * _busLowPerKm * 2, km * _busHighPerKm * 2);
  }

  double? get _carPP {
    final km = _roadKm;
    if (km == null) return null;

    final cars = (_travellers / _carSeats).ceil();

    return km * 2 * _carPerKm * cars / _travellers;
  }

  /// What a way counts for in the total. A bus is a range, so the
  /// middle of it - "about" in the row says so.
  double? _wayPP(_Way way) => switch (way) {
    _Way.train => _trainPP,
    _Way.flight => _flightPP,
    _Way.car => _carPP,
    _Way.bus => _busPP == null ? null : (_busPP!.$1 + _busPP!.$2) / 2,
  };

  String _wayName(_Way way) => switch (way) {
    _Way.train => "Train",
    _Way.flight => "Flight",
    _Way.car => "Self-drive car",
    _Way.bus => "Bus",
  };

  _Way? get _cheapestWay {
    _Way? best;
    double? bestValue;

    for (final way in _Way.values) {
      final value = _wayPP(way);

      if (value != null && (bestValue == null || value < bestValue)) {
        best = way;
        bestValue = value;
      }
    }

    return best;
  }

  double _stayPP(int perRoomNight) =>
      _nights <= 0 ? 0 : perRoomNight * _rooms * _nights / _travellers;

  double _foodPP(int perDay) => perDay * _days.toDouble();

  double get _localPP => (_localPerDay * _days).toDouble();

  /// Entry tickets for the places in the destination's guide, per
  /// person. Null when there's no guide for the place.
  int? get _ticketsPP =>
      _guide?.nearbyPlaces.fold<int>(0, (sum, p) => sum + p.costFor(1));

  /// Which places the ticket money is for, by name when there are few.
  String _ticketsNote(Destination guide) {
    final paid = guide.nearbyPlaces
        .where((p) => p.costFor(1) > 0)
        .map((p) => p.name)
        .toList();

    final names = paid.length <= 2
        ? paid.join(" and ")
        : "${paid.length} places in ${guide.name}";

    return paid.length < guide.nearbyPlaces.length
        ? "$names · the other places are free"
        : names;
  }

  /// Everything ticked, as (what, per person) - the plan's receipt.
  List<(String, double)> get _lines {
    final way = _way;
    final wayValue = way == null ? null : _wayPP(way);
    final tickets = _ticketsPP ?? 0;

    return [
      if (way != null && wayValue != null)
        ("${_wayName(way)} · there and back", wayValue),
      if (_stay != null && _nights > 0)
        ("Stay · ${_stayTiers[_stay!].$1}", _stayPP(_stayTiers[_stay!].$2)),
      if (_food != null)
        ("Food · ${_foodTiers[_food!].$1}", _foodPP(_foodTiers[_food!].$2)),
      if (_local) ("Local travel", _localPP),
      if (_tickets && tickets > 0) ("Entry tickets", tickets.toDouble()),
    ];
  }

  double get _perPerson => _lines.fold(0, (sum, line) => sum + line.$2);

  // Build -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final showResults = _compared && !_comparing;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text("Plan a trip"),
        actions: [
          if (showResults)
            IconButton(
              tooltip: "Share this plan",
              onPressed: _share,
              icon: const Icon(Icons.share_outlined),
            ),
        ],
      ),
      bottomNavigationBar: showResults ? _totalBar() : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          _inputs(),
          if (_comparing)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Column(
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text(
                    "Working it out - checking live train and flight fares…",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.muted),
                  ),
                ],
              ),
            )
          else if (_compared)
            ..._results(),
        ],
      ),
    );
  }

  Widget _inputs() {
    String d(DateTime x) => "${x.day}/${x.month}";

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PlaceSearchField(
            controller: _from,
            onChanged: (_) => setState(() => _compared = false),
            onSelected: (_) => setState(() => _compared = false),
            decoration: const InputDecoration(
              labelText: "From",
              prefixIcon: Icon(Icons.trip_origin, size: 20),
            ),
          ),

          const SizedBox(height: 16),

          // Any place in India. Road estimates need a trip from
          // Hyderabad to a place with a guide; train and flight fares
          // are looked up for anywhere.
          PlaceSearchField(
            controller: _to,
            onChanged: (_) {
              if (_compared) setState(() => _compared = false);
            },
            onSelected: (_) => setState(() => _compared = false),
            decoration: const InputDecoration(
              labelText: "Where to",
              prefixIcon: Icon(Icons.place_outlined, size: 20),
            ),
          ),

          const SizedBox(height: 16),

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

          const SizedBox(height: 8),

          InkWell(
            onTap: _pickDates,
            borderRadius: BorderRadius.circular(8),
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: "Dates",
                prefixIcon: Icon(Icons.calendar_month, size: 20),
              ),
              child: Text(
                "${d(_dates.start)} – ${d(_dates.end)} · $_days "
                "${_days == 1 ? "day" : "days"}",
              ),
            ),
          ),

          const SizedBox(height: 16),

          Row(
            children: [
              const Icon(Icons.people_outline, size: 20, color: AppTheme.muted),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  "Travellers",
                  style: TextStyle(fontSize: 15, color: AppTheme.ink),
                ),
              ),
              IconButton.outlined(
                onPressed: _travellers > 1
                    ? () => setState(() => _travellers--)
                    : null,
                icon: const Icon(Icons.remove, size: 18),
              ),
              SizedBox(
                width: 44,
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
                onPressed: _travellers < 20
                    ? () => setState(() => _travellers++)
                    : null,
                icon: const Icon(Icons.add, size: 18),
              ),
            ],
          ),

          const Padding(
            padding: EdgeInsets.only(left: 32, top: 2),
            child: Text(
              "Just you, friends or a group - costs are worked out per "
              "person.",
              style: TextStyle(fontSize: 12, color: AppTheme.muted),
            ),
          ),

          const SizedBox(height: 20),

          SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              onPressed: _comparing ? null : _compare,
              icon: const Icon(Icons.calculate_outlined),
              label: Text(
                _compared ? "Work it out again" : "Work out the cost",
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _results() {
    final bus = _busPP;
    final tickets = _ticketsPP;
    final guide = _guide;

    return [
      const SizedBox(height: 28),

      _heading("Getting there", "Pick one · per person, there and back"),

      _wayRow(
        way: _Way.train,
        icon: Icons.train_outlined,
        value: _trainPP == null ? null : _money(_trainPP!),
        // "None" only when the fare service actually answered. When it
        // couldn't be reached, saying "no trains" would be a guess
        // presented as a fact.
        note: _trains.isNotEmpty
            ? "Cheapest of ${_trains.length} · ${_cheapestDuration(_trains)}"
            : _trainChecked
            ? "No direct trains on this date · tap to search IRCTC"
            : "No live train fares found for this date · tap to check on IRCTC",
        live: true,
        detailsLabel: _trains.isEmpty ? null : "See trains",
        onDetails: _trains.isEmpty
            ? () => LaunchService.openBooking(
                "https://www.irctc.co.in/nget/train-search",
              )
            : () => _openLive("Train"),
      ),
      _wayRow(
        way: _Way.bus,
        icon: Icons.directions_bus_outlined,
        value: bus == null ? null : "about ${_money(_wayPP(_Way.bus)!)}",
        note: bus == null
            ? "No estimate for this route yet · tap to compare bus sites"
            : "${_money(bus.$1)} – ${_money(bus.$2)} · express to AC sleeper",
        live: false,
        detailsLabel: bus == null ? null : "Compare bus sites",
        onDetails: () => BookBusSheet.show(
          context,
          fromCity: _from.text.trim(),
          destination: _to.text.trim(),
          departureDate: _dates.start,
        ),
      ),
      _wayRow(
        way: _Way.car,
        icon: Icons.directions_car_outlined,
        value: _carPP == null ? null : _money(_carPP!),
        note: _carPP == null
            ? "No estimate for this route yet"
            : "Fuel and tolls, split ${_travellers < _carSeats ? _travellers : _carSeats} to a car",
        live: false,
      ),
      _wayRow(
        way: _Way.flight,
        icon: Icons.flight_outlined,
        value: _flightPP == null ? null : _money(_flightPP!),
        note: _flights.isNotEmpty
            ? "Cheapest of ${_flights.length} · ${_cheapestDuration(_flights)}"
            : _flightChecked
            ? "No flights on this route · tap to search Google Flights"
            : "Couldn't check live flight fares right now · tap to search Google Flights",
        live: true,
        detailsLabel: _flights.isEmpty ? null : "See flights",
        onDetails: _flights.isEmpty
            ? () => LaunchService.openBooking(
                "https://www.google.com/travel/flights?q="
                "${Uri.encodeComponent("Flights from ${_from.text.trim()} to ${_to.text.trim()}")}",
              )
            : () => _openLive("Flight"),
      ),

      const SizedBox(height: 28),

      _heading(
        "Stay",
        _nights <= 0
            ? "Day trip - no stay needed"
            : "Pick one · per person · $_nights ${_nights == 1 ? "night" : "nights"} · $_rooms ${_rooms == 1 ? "room" : "rooms"}",
      ),
      if (_nights > 0)
        _tierChoices(
          tiers: _stayTiers,
          selected: _stay,
          valueOf: _stayPP,
          noneLabel: "No stay",
          onPick: (i) => setState(() => _stay = i),
        ),

      if (_nights > 0 && _staysPartner) ...[
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: () async {
            final hotels = await AffiliateService.partners("hotel");

            if (hotels.isEmpty) return;

            await AffiliateService.open(
              slug: hotels.first.slug,
              fromCity: _from.text.trim(),
              destination: _to.text.trim(),
              date: _dates.start,
              dateEnd: _dates.end,
              travellers: _travellers,
            );
          },
          icon: const Icon(Icons.open_in_new, size: 18),
          label: const Text("Find real stays and prices"),
        ),
        const SizedBox(height: 6),
        const Text(
          "Opens a partner site - booking happens there. We may earn a "
          "commission at no extra cost to you.",
          style: TextStyle(fontSize: 11.5, color: AppTheme.muted, height: 1.4),
        ),
      ],

      const SizedBox(height: 28),

      _heading(
        "Food",
        "Pick one · per person · $_days ${_days == 1 ? "day" : "days"}",
      ),
      _tierChoices(
        tiers: _foodTiers,
        selected: _food,
        valueOf: _foodPP,
        noneLabel: "Skip",
        onPick: (i) => setState(() => _food = i),
      ),

      const SizedBox(height: 28),

      _heading("Tours & local travel", "Tick what to count · per person"),
      _tickRow(
        icon: Icons.local_taxi_outlined,
        title: "Local travel",
        note:
            "Autos, cabs and local buses · about ${_money(_localPerDay)} a day",
        value: _localPP,
        selected: _local,
        onChanged: (v) => setState(() => _local = v),
      ),
      if (guide != null && tickets != null && tickets > 0)
        _tickRow(
          icon: Icons.confirmation_number_outlined,
          title: "Entry tickets",
          note: _ticketsNote(guide),
          value: tickets.toDouble(),
          selected: _tickets,
          onChanged: (v) => setState(() => _tickets = v),
        )
      else if (guide != null && tickets == 0)
        _infoLine("Entry to the main places in ${guide.name} is free."),

      const SizedBox(height: 28),

      _budgetCard(),

      const SizedBox(height: 16),

      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.primaryWash,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          "Train and flight fares are live. Bus, driving, stays, food and "
          "local travel are typical figures for planning - real prices "
          "vary.${guide == null ? " Entry tickets aren't included for this place." : ""}",
          style: const TextStyle(
            fontSize: 12,
            color: AppTheme.ink,
            height: 1.5,
          ),
        ),
      ),

      const SizedBox(height: 28),

      SizedBox(
        height: 52,
        child: ElevatedButton.icon(
          onPressed: _postTrip,
          icon: const Icon(Icons.campaign_outlined),
          label: const Text("Post trip"),
        ),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(8, 6, 8, 0),
        child: Text(
          "Other travellers heading there can ask to join and split the "
          "cost.",
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: AppTheme.muted),
        ),
      ),

      const SizedBox(height: 18),

      SizedBox(
        height: 52,
        child: OutlinedButton.icon(
          onPressed: _createTrip,
          icon: const Icon(Icons.groups_outlined),
          label: const Text("Create trip with friends"),
        ),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(8, 6, 8, 0),
        child: Text(
          "A private squad: plan together in a group chat and split "
          "costs.",
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: AppTheme.muted),
        ),
      ),
    ];
  }

  String _cheapestDuration(List<TransportModel> options) {
    final cheapest = options.reduce((a, b) => a.price <= b.price ? a : b);

    return cheapest.duration.isEmpty ? "one way" : cheapest.duration;
  }

  void _openLive(String type) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TransportSelectionScreen(
          fromCity: _from.text.trim(),
          destination: _to.text.trim(),
          departureDate: _dates.start,
          returnDate: _dates.end,
          transportType: type,
          passengerCount: _travellers,
        ),
      ),
    );
  }

  // Actions -----------------------------------------------------------

  /// What each person pays for themselves - food, local travel,
  /// tickets - for the trip post, whose own figures are the shared
  /// travel and stay.
  String _ownCostsNote() {
    final tickets = _ticketsPP ?? 0;

    final own = [
      if (_food != null) "food about ${_money(_foodPP(_foodTiers[_food!].$2))}",
      if (_local) "local travel about ${_money(_localPP)}",
      if (_tickets && tickets > 0) "entry tickets ${_money(tickets)}",
    ];

    return own.isEmpty
        ? ""
        : "Each person also pays their own ${own.join(", ")}.";
  }

  void _postTrip() {
    final way = _way;
    final travel = way == null ? 0.0 : (_wayPP(way) ?? 0);
    final stay = (_stay == null || _nights <= 0)
        ? 0.0
        : _stayPP(_stayTiers[_stay!].$2);

    final notes = [
      _plan.text.trim(),
      _ownCostsNote(),
    ].where((s) => s.isNotEmpty).join("\n\n");

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CreateCompanionTripScreen(
          category: "Weekend Trips",
          initialDestination: _to.text.trim(),
          initialFromCity: _from.text.trim(),
          initialDates: _dates,
          initialNotes: notes,
          // The post's costs are for the whole group, split between
          // everyone who goes.
          initialTransportCost: (travel * _travellers).round(),
          initialHotelCost: (stay * _travellers).round(),
          initialSpots: _travellers > 1 ? _travellers - 1 : null,
        ),
      ),
    );
  }

  void _createTrip() {
    final to = _to.text.trim();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CreateGroupScreen(
          initialName: "$to trip",
          initialFromCity: _from.text.trim(),
          initialDestination: to,
          initialDates: _dates,
          initialDescription: _squadDescription(),
          startPrivate: true,
        ),
      ),
    );
  }

  String _squadDescription() {
    final plan = _plan.text.trim();
    final parts = _lines
        .map((l) => "${l.$1.split(" · ").last.toLowerCase()} ${_money(l.$2)}")
        .join(", ");

    final budget = _lines.isEmpty
        ? ""
        : "Budget about ${_money(_perPerson)} each ($parts).";

    final text = [plan, budget].where((s) => s.isNotEmpty).join("\n\n");

    return text.length > 500 ? "${text.substring(0, 497)}..." : text;
  }

  Future<void> _share() async {
    const months = [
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

    String day(DateTime d) => "${d.day} ${months[d.month - 1]}";

    final plan = _plan.text.trim();
    final lines = _lines.map((l) => "• ${l.$1}: ${_money(l.$2)}").join("\n");

    final buffer = StringBuffer()
      ..writeln("Trip plan: ${_from.text.trim()} → ${_to.text.trim()}")
      ..writeln(
        "${day(_dates.start)} – ${day(_dates.end)} · $_travellers "
        "${_travellers == 1 ? "traveller" : "travellers"}",
      );

    if (plan.isNotEmpty) buffer.writeln(plan);

    buffer
      ..writeln()
      ..writeln(lines)
      ..writeln()
      ..write("Total: ${_money(_perPerson)} per person");

    if (_travellers > 1) {
      buffer.write(
        " (${_money(_perPerson * _travellers)} for all $_travellers)",
      );
    }

    buffer
      ..writeln()
      ..writeln()
      ..write("Planned on Batasari - https://batasariapp.com");

    final ok = await ShareService.shareText(buffer.toString());

    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't open sharing on this device.")),
      );
    }
  }

  // Pieces ------------------------------------------------------------

  Widget _heading(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
          ),
        ],
      ),
    );
  }

  /// One way to get there. Tapping a priced row picks it (tap again to
  /// leave travel out); a row with no price opens where to look.
  Widget _wayRow({
    required _Way way,
    required IconData icon,
    required String? value,
    required String note,
    required bool live,
    String? detailsLabel,
    VoidCallback? onDetails,
  }) {
    final available = _wayPP(way) != null;
    final selected = available && _way == way;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: selected ? AppTheme.primaryWash : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: available
              ? () => setState(() => _way = selected ? null : way)
              : onDetails,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? AppTheme.primary : AppTheme.line,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: selected
                      ? AppTheme.primary
                      : AppTheme.primaryWash,
                  child: Icon(
                    icon,
                    color: selected ? Colors.white : AppTheme.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            _wayName(way),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink,
                            ),
                          ),
                          // No badge on an empty row: there's no fare to
                          // call live or an estimate.
                          if (value != null) _badge(live),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        value ?? "—",
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: value == null ? AppTheme.muted : AppTheme.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        note,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.muted,
                          height: 1.4,
                        ),
                      ),
                      if (detailsLabel != null && onDetails != null)
                        TextButton(
                          onPressed: onDetails,
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text("$detailsLabel ›"),
                        )
                      else
                        const SizedBox(height: 6),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: available
                      ? Icon(
                          selected
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          color: selected ? AppTheme.primary : AppTheme.muted,
                        )
                      : const Icon(Icons.chevron_right, color: AppTheme.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _badge(bool live) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: live ? const Color(0xFFE6F6EE) : const Color(0xFFF1F2F5),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        live ? "LIVE" : "ESTIMATE",
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          color: live ? AppTheme.success : AppTheme.muted,
        ),
      ),
    );
  }

  /// Budget / mid / comfort style choices, plus a "none" for leaving
  /// it out (staying with friends, eating at a relative's).
  Widget _tierChoices({
    required List<(String, int)> tiers,
    required int? selected,
    required double Function(int) valueOf,
    required String noneLabel,
    required ValueChanged<int?> onPick,
  }) {
    return Row(
      children: [
        for (var i = 0; i < tiers.length; i++) ...[
          Expanded(
            child: _tierTile(
              label: tiers[i].$1,
              value: _money(valueOf(tiers[i].$2)),
              selected: selected == i,
              onTap: () => onPick(i),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: _tierTile(
            label: noneLabel,
            value: "₹0",
            selected: selected == null,
            onTap: () => onPick(null),
          ),
        ),
      ],
    );
  }

  Widget _tierTile({
    required String label,
    required String value,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? AppTheme.primaryWash : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppTheme.primary : AppTheme.line,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: selected ? AppTheme.primary : AppTheme.ink,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: selected ? AppTheme.primary : AppTheme.muted,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tickRow({
    required IconData icon,
    required String title,
    required String note,
    required double value,
    required bool selected,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: selected ? AppTheme.primaryWash : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: () => onChanged(!selected),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.fromLTRB(6, 10, 16, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? AppTheme.primary : AppTheme.line,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Row(
              children: [
                Checkbox(
                  value: selected,
                  onChanged: (v) => onChanged(v ?? false),
                ),
                Icon(icon, size: 20, color: AppTheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        note,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.muted,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _money(value),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoLine(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, left: 4),
      child: Row(
        children: [
          const Icon(
            Icons.check_circle_outline,
            size: 18,
            color: AppTheme.success,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
            ),
          ),
        ],
      ),
    );
  }

  /// The plan's receipt: each ticked item per person, then the totals.
  Widget _budgetCard() {
    final lines = _lines;
    final perPerson = _perPerson;

    TextStyle row({bool bold = false}) => TextStyle(
      fontSize: bold ? 15 : 13.5,
      fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
      color: AppTheme.ink,
    );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            "Your trip budget",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            "Only what you've picked or ticked · per person",
            style: TextStyle(fontSize: 12, color: AppTheme.muted),
          ),
          const SizedBox(height: 14),
          if (lines.isEmpty)
            const Text(
              "Pick how you'll travel, stay and eat above to see the total.",
              style: TextStyle(fontSize: 13, color: AppTheme.muted),
            )
          else ...[
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: Text(line.$1, style: row())),
                    Text(_money(line.$2), style: row()),
                  ],
                ),
              ),
            const Divider(height: 22),
            Row(
              children: [
                Expanded(child: Text("Per person", style: row(bold: true))),
                Text(_money(perPerson), style: row(bold: true)),
              ],
            ),
            if (_travellers > 1) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text("For all $_travellers", style: row(bold: true)),
                  ),
                  Text(_money(perPerson * _travellers), style: row(bold: true)),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  /// "Total cost" from the sketch - always in view while choosing, so
  /// every tap shows what it does to the total.
  Widget _totalBar() {
    final perPerson = _perPerson;

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.primary,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "TOTAL COST",
                      style: TextStyle(
                        fontSize: 10.5,
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w800,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "${_money(perPerson)} per person",
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                _travellers > 1
                    ? "${_money(perPerson * _travellers)}\nfor all $_travellers"
                    : "just you",
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
