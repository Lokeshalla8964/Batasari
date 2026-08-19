import 'package:flutter/material.dart';

import '../models/trip_plan.dart';
import '../utils/formatters.dart';

/// Full-width call to action at the bottom of the results screen.
///
/// Booking is not wired to a backend yet, so confirming records the intent and
/// tells the user plainly that nothing has been charged.
class BookTripButton extends StatelessWidget {
  final TripPlan plan;

  const BookTripButton({super.key, required this.plan});

  Future<void> _confirm(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Confirm this trip?"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("${plan.fromCity} → ${plan.destination}"),
            const SizedBox(height: 8),
            Text(
              "${formatDate(plan.departureDate)} – ${formatDate(plan.returnDate)}",
            ),
            const SizedBox(height: 8),
            Text(
              "${plan.travellersLabel} • ${formatRupees(plan.budgetAmount)}",
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text("Cancel"),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text("Confirm"),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          "Trip to ${plan.destination} saved. Payments aren't live yet — "
          "nothing has been charged.",
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 55,
      child: ElevatedButton.icon(
        icon: const Icon(Icons.check_circle_outline),
        label: const Text("Book This Trip", style: TextStyle(fontSize: 18)),
        style: ElevatedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
        onPressed: () => _confirm(context),
      ),
    );
  }
}
