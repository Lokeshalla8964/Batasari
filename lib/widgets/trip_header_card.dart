import 'package:flutter/material.dart';

import '../models/trip_plan.dart';
import '../utils/formatters.dart';

/// Top-of-the-results banner: where you are going, when, and for how much.
class TripHeaderCard extends StatelessWidget {
  final TripPlan plan;

  const TripHeaderCard({super.key, required this.plan});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      elevation: 5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(
              Icons.travel_explore,
              size: 60,
              color: theme.colorScheme.primary,
            ),

            const SizedBox(height: 10),

            Text(
              plan.destination,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 6),

            Text(
              "from ${plan.fromCity}",
              style: TextStyle(color: theme.hintColor, fontSize: 16),
            ),

            const SizedBox(height: 14),

            Text(
              "${formatDate(plan.departureDate)}  –  ${formatDate(plan.returnDate)}",
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15),
            ),

            const SizedBox(height: 16),

            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                _HeaderChip(
                  icon: Icons.schedule,
                  label:
                      "${plan.durationDays} ${plan.durationDays == 1 ? "Day" : "Days"}",
                ),
                _HeaderChip(
                  icon: Icons.group,
                  label: "${plan.totalTravellers}",
                ),
                _HeaderChip(
                  icon: Icons.currency_rupee,
                  label: formatRupees(plan.budgetAmount).substring(1),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _HeaderChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: Icon(icon, size: 18),
      label: Text(label),
      visualDensity: VisualDensity.compact,
    );
  }
}
