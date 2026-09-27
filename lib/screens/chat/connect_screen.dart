import 'package:flutter/material.dart';

import '../../models/companion_trip_model.dart';
import '../../services/companion_trip_service.dart';
import '../../services/premium_gate.dart';
import '../../widgets/companion_trip_card.dart';
import '../explore/companion_trip_detail_screen.dart';
import '../../widgets/scam_alert.dart';

/// Every open companion trip, across all four categories.
///
/// This screen used to be a traveller directory backed by nothing -
/// `travelers` was an empty list with a comment saying the filters were
/// "ready for real rows". Those rows exist: companion trips are real,
/// stored in Supabase, and were only reachable three taps deep inside a
/// category. Connecting travellers is the point of the app, so it now
/// lives at the top level and the category tabs are a filtered view of
/// the same data.
///
/// The gender filter that used to be here is deliberately gone. It
/// filtered on self-declared, unverified data, which in an app that
/// reveals phone numbers reads as a safety feature without being one.
/// The verified badge on each card is the trust signal that is actually
/// backed by something.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  /// Null while the first load is in flight, so the empty state does
  /// not flash before any rows arrive.
  List<CompanionTrip>? trips;

  String? fromCity;
  String? destination;

  bool isPremium = false;

  static const String _anywhere = "Anywhere";

  final List<String> cities = const [
    _anywhere,
    "Hyderabad",
    "Bangalore",
    "Chennai",
    "Mumbai",
    "Delhi",
    "Khammam",
  ];

  final List<String> destinations = const [
    _anywhere,
    "Ananthagiri Hills",
    "Araku Valley",
    "Tirupati",
    "Warangal",
    "Srisailam",
    "Nagarjuna Sagar",
    "Gandikota",
    "Bhadrachalam",
    "Bhongir",
    "Medak",
    "Kuntala",
  ];

  /// Which "open to" group is being shown. Null means all of them.
  ///
  /// This filters trips by what the poster said their trip is for - it
  /// does not filter people, and makes no claim about who anybody is.
  /// The gender filter that used to live on this screen was removed
  /// because it did exactly that over unverified profile data; the
  /// note at the top of this file has the reasoning.
  String? whoCanJoin;

  static const List<({String value, String label})> _openToOptions = [
    (value: "anyone", label: "Open to all"),
    (value: "women_only", label: "Women only"),
    (value: "men_only", label: "Men only"),
  ];

  @override
  void initState() {
    super.initState();
    _load();
    _loadPremium();

    // Once, the first time Connect is opened on this device.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScamAlert.forConnect(context);
    });
  }

  Future<void> _loadPremium() async {
    await PremiumGate.refresh();

    if (!mounted) return;

    setState(() => isPremium = PremiumGate.isPremium);
  }

  /// Filters are optional on purpose. The old screen refused to search
  /// without both a city and a destination, which is backwards for a
  /// board whose whole job is discovery - you cannot filter your way to
  /// something you have not seen yet.
  Future<void> _load() async {
    setState(() => trips = null);

    final result = await CompanionTripService.browse(
      city: fromCity == _anywhere ? null : fromCity,
      destination: destination == _anywhere ? null : destination,
      whoCanJoin: whoCanJoin,
    );

    if (!mounted) return;

    setState(() => trips = result);
  }

  Future<void> _openTrip(CompanionTrip trip) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CompanionTripDetailScreen(tripId: trip.id),
      ),
    );

    // Spots may have filled, or a request may have been accepted,
    // while that screen was open.
    if (mounted) _load();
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
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
          children: [
            _hero(),

            const SizedBox(height: 18),

            _filters(),

            const SizedBox(height: 10),

            _openToFilter(),

            const SizedBox(height: 18),

            if (trips == null)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (trips!.isEmpty)
              _empty()
            else ...[
              Text(
                "${trips!.length} open "
                "${trips!.length == 1 ? "trip" : "trips"}",
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),

              const SizedBox(height: 12),

              ...trips!.map(
                (trip) =>
                    CompanionTripCard(trip: trip, onTap: () => _openTrip(trip)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _hero() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF132A4C), Color(0xFF25406B)],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.groups_outlined,
                  color: Color(0xFFDB8A3A),
                  size: 22,
                ),
              ),

              const SizedBox(width: 12),

              const Expanded(
                child: Text(
                  "Find travel companions",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),

              if (isPremium)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDB8A3A),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    "PREMIUM",
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 10),

          Text(
            "Travelling the same route as someone else? Share the "
            "journey and split the cost.",
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              fontSize: 13,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _filters() {
    return Row(
      children: [
        Expanded(
          child: _dropdown(
            label: "From",
            value: fromCity ?? _anywhere,
            items: cities,
            onChanged: (value) {
              setState(() => fromCity = value);
              _load();
            },
          ),
        ),

        const SizedBox(width: 10),

        Expanded(
          child: _dropdown(
            label: "Going to",
            value: destination ?? _anywhere,
            items: destinations,
            onChanged: (value) {
              setState(() => destination = value);
              _load();
            },
          ),
        ),
      ],
    );
  }

  /// Chips for who a trip is open to.
  ///
  /// Chips rather than a third dropdown: there are only three and they
  /// are the answer to a question someone is already asking ("is there
  /// anything I can join?"), so they should be readable at a glance
  /// rather than hidden behind a tap.
  Widget _openToFilter() {
    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _openToChip(label: "Any", value: null),
          ..._openToOptions.map(
            (o) => _openToChip(label: o.label, value: o.value),
          ),
        ],
      ),
    );
  }

  Widget _openToChip({required String label, required String? value}) {
    final selected = whoCanJoin == value;

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 12.5)),
        selected: selected,
        onSelected: (_) {
          // Tapping the selected chip clears it, so there is always a
          // way back to everything without hunting for an "Any" they
          // may have scrolled past.
          setState(() => whoCanJoin = selected ? null : value);
          _load();
        },
        backgroundColor: Colors.white,
        side: BorderSide(color: Colors.grey.shade300),
        showCheckmark: false,
      ),
    );
  }

  Widget _dropdown({
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
      ),
      items: items
          .map(
            (item) => DropdownMenuItem<String>(
              value: item,
              child: Text(item, style: const TextStyle(fontSize: 13)),
            ),
          )
          .toList(),
      onChanged: (value) {
        if (value == null) return;
        onChanged(value);
      },
    );
  }

  Widget _empty() {
    final filtered =
        (fromCity != null && fromCity != _anywhere) ||
        (destination != null && destination != _anywhere);

    return Padding(
      padding: const EdgeInsets.only(top: 30),
      child: Column(
        children: [
          Icon(Icons.groups_outlined, size: 52, color: Colors.grey.shade400),

          const SizedBox(height: 14),

          Text(
            filtered ? "No trips on this route yet" : "No open trips yet",
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),

          const SizedBox(height: 8),

          Text(
            filtered
                ? "Try Anywhere, or post your own trip from Explore and "
                      "let people come to you."
                : "Post a trip from any category in Explore, then share "
                      "it - the first few travellers usually come from "
                      "people you already know.",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.5,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }
}
