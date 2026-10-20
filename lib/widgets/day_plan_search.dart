import 'package:flutter/material.dart';

import '../models/companion_trip_model.dart';
import '../screens/explore/companion_trip_detail_screen.dart';
import '../services/companion_trip_service.dart';
import '../theme/look.dart';
import 'companion_trip_card.dart';

/// Explore's search finds public day plans by any of their stops (Lokesh,
/// 19 Oct 2026: search "zoo" or "Laad Bazaar" and the day shows up).
/// The coming plans are fetched once and filtered as the person types.
class DayPlanSearchResults extends StatefulWidget {
  const DayPlanSearchResults({super.key, required this.query});

  final String query;

  @override
  State<DayPlanSearchResults> createState() => _DayPlanSearchResultsState();
}

class _DayPlanSearchResultsState extends State<DayPlanSearchResults> {
  static Future<List<CompanionTrip>>? _plans;
  static DateTime? _plansAt;

  static Future<List<CompanionTrip>> _coming() {
    final fresh =
        _plansAt != null &&
        DateTime.now().difference(_plansAt!) < const Duration(minutes: 5);

    if (!fresh || _plans == null) {
      _plansAt = DateTime.now();
      _plans = CompanionTripService.browse(
        category: CompanionTrip.cityPlansCategory,
        limit: 80,
      );
    }

    return _plans!;
  }

  late Future<List<CompanionTrip>> _future = _coming();

  @override
  void didUpdateWidget(DayPlanSearchResults old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query) _future = _coming();
  }

  static bool _matches(CompanionTrip t, String q) {
    for (final s in t.stops) {
      if (s.activity.toLowerCase().contains(q) ||
          (s.placeName?.toLowerCase().contains(q) ?? false)) {
        return true;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.query.trim().toLowerCase();
    if (q.length < 2) return const SizedBox.shrink();

    return FutureBuilder<List<CompanionTrip>>(
      future: _future,
      builder: (context, snap) {
        final found = [
          for (final t in snap.data ?? const <CompanionTrip>[])
            if (t.hasStops && !t.isPrivate && _matches(t, q)) t,
        ];

        if (found.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 22),
            Text(
              "Day outs with a stop at \"${widget.query.trim()}\"",
              style: LookText.heading(21, color: context.look.ink),
            ),
            const SizedBox(height: 14),
            for (final t in found.take(8))
              CompanionTripCard(
                trip: t,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CompanionTripDetailScreen(tripId: t.id),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
