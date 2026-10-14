import 'package:flutter/material.dart';

import '../models/destination_model.dart';
import '../models/guide_budget.dart';
import '../models/trip_estimate.dart';
import '../screens/planner/plan_trip_screen.dart';
import '../theme/app_theme.dart';

/// How the trip guide's Budget is worked out: one line per cost, the
/// total, and the optional extras that aren't in it (Lokesh's list, item
/// 18).
Future<void> showGuideBudget(BuildContext context, Destination destination) {
  final b = destination.budgetFromYou;

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
        child: _Breakdown(destination: destination, budget: b),
      ),
    ),
  );
}

class _Breakdown extends StatelessWidget {
  const _Breakdown({required this.destination, required this.budget});

  final Destination destination;
  final GuideBudget budget;

  String _range((int, int) r) => r.$1 == r.$2
      ? formatRupees(r.$1)
      : "${formatRupees(r.$1)} – ${formatRupees(r.$2).substring(1)}";

  @override
  Widget build(BuildContext context) {
    final b = budget;
    final dayWord = b.days == 1 ? "1 day" : "${b.days} days";
    final travel = b.travel;
    final km = b.roadKm;

    final who = travel == null
        ? "Per person, $dayWord, the costs there. Turn on your location "
              "to add getting there."
        : "Per person, $dayWord, from you"
              "${km != null && km >= 10 ? " ($km km)" : ""}";

    final rows = <(IconData, String, String)>[
      if (travel != null)
        travel.$2 == 0
            ? (Icons.directions_bus_outlined, "Close by: no bus needed", "₹0")
            : (
                Icons.directions_bus_outlined,
                "Bus there and back",
                _range(travel),
              ),
      (
        Icons.restaurant_outlined,
        b.days == 1 ? "Food for the day" : "Food for $dayWord",
        _range(b.food),
      ),
      (
        Icons.local_taxi_outlined,
        "Autos and local buses",
        formatRupees(b.local),
      ),
      if (b.nights > 0)
        (
          Icons.bed_outlined,
          b.nights == 1
              ? "A room for 1 night, shared by two"
              : "A room for ${b.nights} nights, shared by two",
          _range(b.stay),
        ),
      if (b.ticketed.isNotEmpty)
        (
          Icons.confirmation_number_outlined,
          b.ticketed.length == 1
              ? "${b.ticketed.first.name} ticket"
              : "Entry tickets (${b.ticketed.length} places)",
          formatRupees(b.tickets),
        ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          "Budget for ${destination.name}",
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppTheme.primary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          who,
          style: const TextStyle(
            fontSize: 13.5,
            height: 1.4,
            color: AppTheme.muted,
          ),
        ),
        const SizedBox(height: 14),
        for (final (icon, label, value) in rows)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppTheme.line)),
            ),
            child: Row(
              children: [
                Icon(icon, size: 20, color: AppTheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(label, style: const TextStyle(fontSize: 14.5)),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  "About",
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                b.label,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        if (b.extras.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            decoration: BoxDecoration(
              color: const Color(0xFFFDF0DC),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "OPTIONAL - NOT ADDED",
                  style: TextStyle(
                    fontSize: 11.5,
                    letterSpacing: 0.6,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF8A4F00),
                  ),
                ),
                const SizedBox(height: 4),
                for (final extra in b.extras)
                  Text(
                    "${extra.name} ${formatRupees(extra.price!)}",
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: Color(0xFF5B3A00),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        SizedBox(
          height: 48,
          child: OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      PlanTripScreen(initialDestination: destination.name),
                ),
              );
            },
            icon: const Icon(Icons.calculate_outlined, size: 19),
            label: const Text("Plan a trip - live train and flight fares"),
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          "A rough guide from typical prices, not a quote.",
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: AppTheme.muted),
        ),
      ],
    );
  }
}
