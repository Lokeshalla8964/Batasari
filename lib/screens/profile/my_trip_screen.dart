import 'package:flutter/material.dart';

import '../../models/companion_trip_model.dart';
import '../../services/auth_service.dart';
import '../../services/companion_trip_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/companion_trip_card.dart';
import '../explore/companion_trip_detail_screen.dart';
import '../explore/create_companion_trip_screen.dart';
import '../../services/verified_gate.dart';

/// Your trips: the ones you posted and the ones you asked to join.
///
/// This screen used to show a hardcoded list - Goa, Manali, Ooty,
/// Mysore - with budgets and companion counts, to every user, as
/// though they were that user's trips. Now it shows only real rows:
/// trips you created, and trips you have a pending or accepted request
/// on. Each card shows the request's state itself.
class MyTripsScreen extends StatefulWidget {
  const MyTripsScreen({super.key});

  @override
  State<MyTripsScreen> createState() => _MyTripsScreenState();
}

class _MyTripsScreenState extends State<MyTripsScreen> {
  List<CompanionTrip>? _posted;
  List<CompanionTrip>? _joined;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final results = await Future.wait([
      CompanionTripService.mine(),
      CompanionTripService.joined(),
    ]);

    if (!mounted) return;

    setState(() {
      _posted = results[0];
      _joined = results[1];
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
        builder: (_) =>
            const CreateCompanionTripScreen(category: "Weekend Trips"),
      ),
    );

    if (mounted) _load();
  }

  static bool _isPast(CompanionTrip trip) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return (trip.returnDate ?? trip.tripDate).isBefore(today);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          title: const Text("My trips"),
          bottom: const TabBar(
            tabs: [
              Tab(text: "Upcoming"),
              Tab(text: "Past"),
            ],
          ),
        ),
        body: !AuthService.isSignedIn
            ? const Center(
                child: _Message(
                  icon: Icons.lock_outline,
                  title: "Sign in to see your trips",
                  body:
                      "Trips you post and trips you ask to join show up here.",
                ),
              )
            : (_posted == null || _joined == null)
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [_list(upcoming: true), _list(upcoming: false)],
              ),
      ),
    );
  }

  Widget _list({required bool upcoming}) {
    bool keep(CompanionTrip t) => _isPast(t) != upcoming;

    final posted = _posted!.where(keep).toList();
    final joined = _joined!.where(keep).toList();

    if (!upcoming) {
      // Most recent first when looking back.
      posted.sort((a, b) => b.tripDate.compareTo(a.tripDate));
      joined.sort((a, b) => b.tripDate.compareTo(a.tripDate));
    }

    if (posted.isEmpty && joined.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: [
            const SizedBox(height: 60),
            _Message(
              icon: Icons.luggage_outlined,
              title: upcoming ? "No trips coming up" : "No past trips yet",
              body: upcoming
                  ? "Post a trip so people heading the same way can join "
                        "you, or ask to join someone else's."
                  : "Trips you've been on will be kept here.",
              action: upcoming
                  ? ElevatedButton.icon(
                      onPressed: _post,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text("Post a trip"),
                    )
                  : null,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
        children: [
          if (posted.isNotEmpty) ...[
            const _Heading("You're organising"),
            ...posted.map(_card),
            const SizedBox(height: 16),
          ],
          if (joined.isNotEmpty) ...[
            const _Heading("You asked to join"),
            ...joined.map(_card),
          ],
        ],
      ),
    );
  }

  Widget _card(CompanionTrip trip) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: CompanionTripCard(trip: trip, onTap: () => _open(trip)),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w800,
          color: AppTheme.ink,
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: AppTheme.primary),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.muted, height: 1.45),
          ),
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ),
    );
  }
}
