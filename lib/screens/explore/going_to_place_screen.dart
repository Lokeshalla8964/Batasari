import 'package:flutter/material.dart';

import '../../data/place_coordinates.dart';
import '../../models/companion_trip_model.dart';
import '../../services/companion_trip_service.dart';
import '../../services/connect_service.dart';
import '../../services/verified_gate.dart';
import '../../widgets/companion_trip_card.dart';
import '../../widgets/connect_person_tile.dart';
import 'companion_trip_detail_screen.dart';
import 'create_companion_trip_screen.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

/// "Going to Charminar": who is going to a place (Lokesh's list, item
/// 17) - posted trips to ask to join, travellers heading there, and
/// locals. A sight inside a city counts the city too (Charminar's people
/// are often "going to Hyderabad").
///
/// Only what people chose to share: their trips, where they're going
/// next and their home city. Never anyone's live location.
class GoingToPlaceScreen extends StatefulWidget {
  const GoingToPlaceScreen({
    super.key,
    required this.place,
    this.lat,
    this.lng,
  });

  final String place;

  /// Where the place is, so a sight can be matched to its city.
  final double? lat;
  final double? lng;

  @override
  State<GoingToPlaceScreen> createState() => _GoingToPlaceScreenState();
}

class _GoingToPlaceScreenState extends State<GoingToPlaceScreen> {
  /// The city a sight is in (Charminar -> Hyderabad); null when the place
  /// is a town itself, or none is near.
  late final String? _town = _townOf();

  List<CompanionTrip>? _trips;
  List<ConnectPerson>? _going;
  List<ConnectPerson>? _locals;

  String? _townOf() {
    final lat = widget.lat;
    final lng = widget.lng;
    if (lat == null || lng == null) return null;

    final town = nearestKnownPlace(lat, lng, maxKm: 25, citiesOnly: true);
    if (town == null || placeKey(town) == placeKey(widget.place)) return null;
    return town;
  }

  List<String> get _names => [widget.place, ?_town];

  /// Where locals live: the sight's city, or the place itself.
  String get _city => _town ?? widget.place;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await Future.wait([_loadTrips(), _loadGoing(), _loadLocals()]);
  }

  Future<void> _loadTrips() async {
    Future<List<CompanionTrip>> tripsTo(String name) async {
      try {
        return await CompanionTripService.browse(destination: name, limit: 20);
      } catch (_) {
        // A failed lookup shows as none, never as a spinner forever.
        return const [];
      }
    }

    final lists = await Future.wait(_names.map(tripsTo));

    final today = DateUtils.dateOnly(DateTime.now());
    final seen = <String>{};
    final trips = [
      for (final list in lists)
        for (final trip in list)
          if (!trip.tripDate.isBefore(today) && seen.add(trip.id)) trip,
    ]..sort((a, b) => a.tripDate.compareTo(b.tripDate));

    if (mounted) setState(() => _trips = trips);
  }

  Future<void> _loadGoing() async {
    final seen = <String>{};
    final people = <ConnectPerson>[];

    for (final name in _names) {
      try {
        for (final person in await ConnectService.people(place: name)) {
          if (person.headingTo != null && seen.add(person.id)) {
            people.add(person);
          }
        }
      } catch (_) {}
    }

    if (mounted) setState(() => _going = people);
  }

  Future<void> _loadLocals() async {
    List<ConnectPerson> people;
    try {
      people = await ConnectService.locals(_city);
    } catch (_) {
      // An older server, or no connection: say nothing rather than guess.
      people = const [];
    }

    if (mounted) setState(() => _locals = people);
  }

  Future<void> _openTrip(CompanionTrip trip) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CompanionTripDetailScreen(tripId: trip.id),
      ),
    );
    if (mounted) _loadTrips();
  }

  Future<void> _post() async {
    if (!await VerifiedGate.ensureVerified(context) || !mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CreateCompanionTripScreen(
          category: "Weekend Trips",
          initialDestination: widget.place,
        ),
      ),
    );
    if (mounted) _loadTrips();
  }

  @override
  Widget build(BuildContext context) {
    final town = _town;

    return Scaffold(
      backgroundColor: context.look.canvas,
      appBar: const LookBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
          children: [
            LookPageTitle(
              "Going to ${widget.place}",
              hint: town == null
                  ? "Trips and travellers heading to ${widget.place}."
                  : "Trips and travellers heading to ${widget.place} or "
                        "$town.",
              padding: EdgeInsets.zero,
            ),

            _heading(Icons.luggage_outlined, "Trips there", first: true),
            ..._tripList(),

            _heading(Icons.near_me_outlined, "Travellers going there"),
            ..._people(
              _going,
              "Nobody has added it as where they're going next yet.",
            ),

            _heading(Icons.home_outlined, "Locals in $_city"),
            ..._people(_locals, "No travellers from $_city on Batasari yet."),

            const SizedBox(height: 24),
            Text(
              "Only what people chose to share: their trips, where they're "
              "going next and their home city. Never anyone's live "
              "location.",
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: context.look.soft,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A part of the page: its name in the serif under a hairline (none
  /// over the first). The icon stays in the call for its meaning.
  Widget _heading(IconData icon, String text, {bool first = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: LookSection(
        title: text,
        rule: !first,
        size: 22,
        padding: EdgeInsets.only(top: first ? 26 : 22),
      ),
    );
  }

  Widget _waiting() => const Padding(
    padding: EdgeInsets.symmetric(vertical: 18),
    child: Center(child: CircularProgressIndicator()),
  );

  List<Widget> _tripList() {
    final trips = _trips;

    if (trips == null) return [_waiting()];

    if (trips.isEmpty) {
      return [
        LookCard(
          padding: EdgeInsets.zero,
          child: LookEmpty(
            icon: Icons.hiking,
            title: "Nobody's going yet - be the first.",
            hint:
                "Post a trip and let travellers heading the same way ask to "
                "join.",
            action: ElevatedButton.icon(
              onPressed: _post,
              icon: const Icon(Icons.add, size: 18),
              label: const Text("Post a trip"),
            ),
          ),
        ),
      ];
    }

    return [
      for (final trip in trips.take(10))
        CompanionTripCard(trip: trip, onTap: () => _openTrip(trip)),
    ];
  }

  List<Widget> _people(List<ConnectPerson>? people, String none) {
    if (people == null) return [_waiting()];

    if (people.isEmpty) {
      return [Text(none, style: LookText.hint(color: context.look.soft))];
    }

    return [
      for (final person in people.take(20)) ConnectPersonTile(person: person),
    ];
  }
}
