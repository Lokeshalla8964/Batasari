import 'package:flutter/material.dart';

import '../models/companion_trip_model.dart';
import '../screens/explore/companion_trip_detail_screen.dart';
import '../screens/explore/create_companion_trip_screen.dart';
import '../services/companion_trip_service.dart';
import 'companion_trip_card.dart';
import '../services/verified_gate.dart';
import '../theme/look.dart';

/// "Who's going to Tirupati" - on every destination's page.
///
/// The way most people will actually find someone to travel with: not
/// by browsing a board of every trip in the state, but by looking at
/// the place they already want to go and seeing who is heading there.
/// Tap a trip, request to join, and when the organiser accepts you are
/// in a squad together with a chat and a cost split.
///
/// When nobody has posted a trip here yet, that is said plainly, with
/// the one button that fixes it: post the first.
class GoingThereSection extends StatefulWidget {
  const GoingThereSection({super.key, required this.destination});

  final String destination;

  @override
  State<GoingThereSection> createState() => _GoingThereSectionState();
}

class _GoingThereSectionState extends State<GoingThereSection> {
  List<CompanionTrip>? _trips;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final found = await CompanionTripService.browse(
      destination: widget.destination,
      limit: 20,
    );

    if (!mounted) return;

    final today = DateTime.now();
    final startOfToday = DateTime(today.year, today.month, today.day);

    setState(() {
      // Only trips still to come - a trip that left last week is not
      // one anybody can join.
      _trips = found.where((t) => !t.tripDate.isBefore(startOfToday)).toList();
    });
  }

  Future<void> _open(CompanionTrip trip) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CompanionTripDetailScreen(tripId: trip.id),
      ),
    );

    if (mounted) _load();
  }

  Future<void> _post() async {
    if (!await VerifiedGate.ensureVerified(context) || !mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CreateCompanionTripScreen(
          category: "Weekend Trips",
          initialDestination: widget.destination,
        ),
      ),
    );

    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final trips = _trips;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                "Who's going to ${widget.destination}",
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (trips != null && trips.isNotEmpty)
              TextButton(onPressed: _post, child: const Text("Post yours")),
          ],
        ),

        const SizedBox(height: 4),

        Text(
          "Ask to join someone's trip. Once they accept, you're in a squad "
          "together - chat, share the plan, split the cost.",
          style: TextStyle(
            fontSize: 12.5,
            color: context.look.soft,
            height: 1.4,
          ),
        ),

        const SizedBox(height: 12),

        if (trips == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (trips.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: context.look.wash,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Icon(Icons.hiking, color: context.look.navy, size: 32),
                const SizedBox(height: 8),
                Text(
                  "Nobody's posted a trip to ${widget.destination} yet.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: context.look.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "Post yours and let travellers heading the same way ask "
                  "to join.",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: context.look.soft),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _post,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text("Post a trip to ${widget.destination}"),
                ),
              ],
            ),
          )
        else
          ...trips
              .take(5)
              .map(
                (trip) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: CompanionTripCard(
                    trip: trip,
                    onTap: () => _open(trip),
                  ),
                ),
              ),
      ],
    );
  }
}
