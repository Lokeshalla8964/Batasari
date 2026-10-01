import 'package:flutter/material.dart';

import '../../data/destination_data.dart';
import '../../models/transport_model.dart';
import '../../services/affiliate_service.dart';
import '../../services/transport_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/book_bus_sheet.dart';
import '../explore/create_companion_trip_screen.dart';
import '../groups/create_group_screen.dart';
import '../transport/transport_selection_screen.dart';
import '../../widgets/place_search_field.dart';
import '../../services/launch_service.dart';

/// Every way to do a trip, side by side, per person.
///
/// This replaced a planner that was a booking wizard in disguise: pick
/// one specific bus (there are none now - bus data is not live), pick
/// one hotel from a list of made-up hotels, type in every passenger's
/// name and age, then read back the sum of what you picked. It never
/// compared anything, and the only numbers it could show were the ones
/// you had already chosen.
///
/// This answers the question people actually have before a trip: what
/// will it roughly cost each of us, and what are the options? Train and
/// flight fares are live. Bus, driving, stays and food are typical
/// figures, labelled as estimates wherever they appear - good for
/// comparing ideas, not for quoting a price.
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
// where there is no live price. Each is a range's ends rather than one
// number, so a comparison shows a spread instead of false precision.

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

class _TripCompareScreenState extends State<TripCompareScreen> {
  final _from = TextEditingController(text: "Hyderabad");
  late final TextEditingController _to = TextEditingController(
    text: widget.initialDestination ?? "",
  );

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

  /// Road distance from Hyderabad, from the destination list - which
  /// records exactly that for every destination. Null when the trip
  /// does not start in Hyderabad or goes somewhere not on the list,
  /// and then the road estimates are simply not shown.
  int? get _roadKm {
    final from = _from.text.trim().toLowerCase();

    if (!from.contains("hyderabad") && !from.contains("secunderabad")) {
      return null;
    }

    final to = _to.text.trim().toLowerCase();

    for (final d in destinations) {
      if (d.name.toLowerCase() == to) return d.distanceKm;
    }

    return null;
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
      // Live fares only. A demo fare in a comparison would be worse
      // than none - it would be the one number presented as real.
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
    });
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

  double _stayPP(int perRoomNight) =>
      _nights <= 0 ? 0 : perRoomNight * _rooms * _nights / _travellers;

  double _foodPP(int perDay) => perDay * _days.toDouble();

  /// The cheapest way there and back that the comparison actually has.
  (String, double)? get _cheapestTravel {
    final options = <(String, double)>[
      if (_trainPP != null) ("train", _trainPP!),
      if (_busPP != null) ("bus", _busPP!.$1),
      if (_carPP != null) ("shared car", _carPP!),
      if (_flightPP != null) ("flight", _flightPP!),
    ];

    if (options.isEmpty) return null;

    options.sort((a, b) => a.$2.compareTo(b.$2));

    return options.first;
  }

  /// The comfortable way: flying if there is a flight, else the upper
  /// end of the bus range or the train.
  (String, double)? get _comfortTravel {
    if (_flightPP != null) return ("flight", _flightPP!);
    if (_busPP != null) return ("AC bus", _busPP!.$2);
    if (_trainPP != null) return ("train", _trainPP!);
    if (_carPP != null) return ("shared car", _carPP!);
    return null;
  }

  // Build -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text("Compare trip costs")),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 48),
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
                    "Checking live train and flight fares…",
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
              labelText: "To",
              prefixIcon: Icon(Icons.place_outlined, size: 20),
            ),
          ),

          const SizedBox(height: 16),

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

          const SizedBox(height: 20),

          SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              onPressed: _comparing ? null : _compare,
              icon: const Icon(Icons.compare_arrows),
              label: Text(_compared ? "Compare again" : "Compare"),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _results() {
    final cheap = _cheapestTravel;
    final comfy = _comfortTravel;

    final cheapTotal = cheap == null
        ? null
        : cheap.$2 + _stayPP(_stayBudget) + _foodPP(_foodBudget);
    final comfyTotal = comfy == null
        ? null
        : comfy.$2 + _stayPP(_stayComfort) + _foodPP(_foodComfort);

    return [
      const SizedBox(height: 28),

      if (cheapTotal != null && comfyTotal != null) ...[
        _summaryCard(
          label: "Cheapest",
          perPerson: cheapTotal,
          detail: "${cheap!.$1} · budget stay",
          dark: true,
        ),
        const SizedBox(height: 12),
        _summaryCard(
          label: "Comfortable",
          perPerson: comfyTotal,
          detail: "${comfy!.$1} · comfort stay",
          dark: false,
        ),
        const SizedBox(height: 32),
      ],

      _heading("Getting there", "Per person, there and back"),
      _travelRow(
        icon: Icons.train_outlined,
        name: "Train",
        value: _trainPP == null ? null : _money(_trainPP!),
        // "None" only when the fare service actually answered. When it
        // couldn't be reached, saying "no trains" would be a guess
        // presented as a fact.
        note: _trains.isNotEmpty
            ? "Cheapest of ${_trains.length} · ${_cheapestDuration(_trains)}"
            : _trainChecked
            ? "No direct trains on this date · tap to search IRCTC"
            : "Couldn't check live train fares right now · tap to search IRCTC",
        live: _trains.isNotEmpty,
        onTap: _trains.isEmpty
            ? () => LaunchService.openBooking(
                "https://www.irctc.co.in/nget/train-search",
              )
            : () => _openLive("Train"),
      ),
      _travelRow(
        icon: Icons.directions_bus_outlined,
        name: "Bus",
        value: _busPP == null
            ? null
            : "${_money(_busPP!.$1)} – ${_money(_busPP!.$2)}",
        note: _busPP == null
            ? "No estimate for this route yet · tap to compare bus sites"
            : "Express to AC sleeper · tap to compare sites",
        live: false,
        onTap: () => BookBusSheet.show(
          context,
          fromCity: _from.text.trim(),
          destination: _to.text.trim(),
          departureDate: _dates.start,
        ),
      ),
      _travelRow(
        icon: Icons.directions_car_outlined,
        name: "Self-drive car",
        value: _carPP == null ? null : _money(_carPP!),
        note: _carPP == null
            ? "No estimate for this route yet"
            : "Fuel and tolls, split ${_travellers < _carSeats ? _travellers : _carSeats} to a car",
        live: false,
      ),
      _travelRow(
        icon: Icons.flight_outlined,
        name: "Flight",
        value: _flightPP == null ? null : _money(_flightPP!),
        note: _flights.isNotEmpty
            ? "Cheapest of ${_flights.length} · ${_cheapestDuration(_flights)}"
            : _flightChecked
            ? "No flights on this route · tap to search Google Flights"
            : "Couldn't check live flight fares right now · tap to search Google Flights",
        live: _flights.isNotEmpty,
        onTap: _flights.isEmpty
            ? () => LaunchService.openBooking(
                "https://www.google.com/travel/flights?q="
                "${Uri.encodeComponent("Flights from ${_from.text.trim()} to ${_to.text.trim()} on ${_dates.start.toIso8601String().split("T").first}")}",
              )
            : () => _openLive("Flight"),
      ),

      const SizedBox(height: 32),

      _heading(
        "Staying",
        _nights <= 0
            ? "Day trip - no stay needed"
            : "Per person · $_nights ${_nights == 1 ? "night" : "nights"} · $_rooms ${_rooms == 1 ? "room" : "rooms"}",
      ),
      if (_nights > 0)
        Row(
          children: [
            _tier("Budget", _stayPP(_stayBudget)),
            const SizedBox(width: 10),
            _tier("Mid-range", _stayPP(_stayMid)),
            const SizedBox(width: 10),
            _tier("Comfort", _stayPP(_stayComfort)),
          ],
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

      const SizedBox(height: 32),

      _heading("Food", "Per person · $_days ${_days == 1 ? "day" : "days"}"),
      Row(
        children: [
          _tier("Simple", _foodPP(_foodBudget)),
          const SizedBox(width: 10),
          _tier("Comfortable", _foodPP(_foodComfort)),
        ],
      ),

      const SizedBox(height: 24),

      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.primaryWash,
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Text(
          "Train and flight fares are live. Bus, driving, stays and food "
          "are typical figures for comparing ideas - real prices vary. "
          "Local transport and entry fees aren't included.",
          style: TextStyle(fontSize: 12, color: AppTheme.ink, height: 1.5),
        ),
      ),

      const SizedBox(height: 28),

      SizedBox(
        height: 52,
        child: ElevatedButton.icon(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => CreateCompanionTripScreen(
                category: "Weekend Trips",
                initialDestination: _to.text.trim(),
              ),
            ),
          ),
          icon: const Icon(Icons.group_add_outlined),
          label: const Text("Find people to split it with"),
        ),
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 52,
        child: OutlinedButton.icon(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const CreateGroupScreen()),
          ),
          icon: const Icon(Icons.groups_outlined),
          label: const Text("Going with friends? Start a squad"),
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
          passengers: const [],
        ),
      ),
    );
  }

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

  Widget _summaryCard({
    required String label,
    required double perPerson,
    required String detail,
    required bool dark,
  }) {
    final fg = dark ? Colors.white : AppTheme.ink;
    final sub = dark ? Colors.white70 : AppTheme.muted;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: dark ? AppTheme.primary : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: dark ? null : Border.all(color: AppTheme.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w800,
              color: sub,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 6,
            children: [
              Text(
                _money(perPerson),
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: fg,
                  height: 1.1,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  "per person",
                  style: TextStyle(fontSize: 13, color: sub),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            "${_money(perPerson * _travellers)} for all $_travellers · $detail",
            style: TextStyle(fontSize: 13, color: sub, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _travelRow({
    required IconData icon,
    required String name,
    required String? value,
    required String note,
    required bool live,
    VoidCallback? onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.line),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: AppTheme.primaryWash,
                  child: Icon(icon, color: AppTheme.primary, size: 20),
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
                            name,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink,
                            ),
                          ),
                          // No badge on an empty row: there's no fare to
                          // call live or an estimate.
                          if (value != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: live
                                    ? const Color(0xFFE6F6EE)
                                    : const Color(0xFFF1F2F5),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                live ? "LIVE" : "ESTIMATE",
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: live
                                      ? AppTheme.success
                                      : AppTheme.muted,
                                ),
                              ),
                            ),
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
                    ],
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 8),
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: Icon(Icons.chevron_right, color: AppTheme.muted),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tier(String label, double value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.line),
        ),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _money(value),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: AppTheme.muted),
            ),
          ],
        ),
      ),
    );
  }
}
