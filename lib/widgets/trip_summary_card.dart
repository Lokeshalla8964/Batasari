import 'package:flutter/material.dart';

import '../models/trip_plan.dart';
import '../utils/formatters.dart';

/// Plain-language recap of the plan plus the budget split it implies.
class TripSummaryCard extends StatelessWidget {
  final TripPlan plan;

  const TripSummaryCard({super.key, required this.plan});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "🤖 Trip Summary",
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 15),

            _SummaryRow(
              icon: Icons.my_location,
              label: "From",
              value: plan.fromCity,
            ),
            _SummaryRow(
              icon: Icons.location_on,
              label: "To",
              value: plan.destination,
            ),
            _SummaryRow(
              icon: Icons.schedule,
              label: "Duration",
              value:
                  "${plan.durationDays} ${plan.durationDays == 1 ? "Day" : "Days"}"
                  "${plan.nights > 0 ? " / ${plan.nights} ${plan.nights == 1 ? "Night" : "Nights"}" : ""}",
            ),
            _SummaryRow(
              icon: Icons.luggage,
              label: "Trip Type",
              value: plan.tripType,
            ),
            _SummaryRow(
              icon: Icons.group,
              label: "Travellers",
              value: plan.travellersLabel,
            ),
            _SummaryRow(
              icon: Icons.hotel,
              label: "Stay",
              value: plan.stayPreference,
            ),
            _SummaryRow(
              icon: Icons.directions_bus,
              label: "Transport",
              value: plan.transportPreference,
            ),
            _SummaryRow(
              icon: Icons.restaurant,
              label: "Food",
              value: plan.foodPreference,
            ),
            _SummaryRow(
              icon: Icons.interests,
              label: "Interests",
              value: plan.interests.isEmpty
                  ? "No interests selected"
                  : plan.interests.join(", "),
            ),

            const Divider(height: 30),

            const Text(
              "💰 Budget Breakdown",
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 12),

            _BudgetRow(
              icon: Icons.directions_bus,
              label: "Transport",
              amount: plan.transportBudget,
            ),
            _BudgetRow(
              icon: Icons.hotel,
              label: "Stay",
              amount: plan.stayBudget,
            ),
            _BudgetRow(
              icon: Icons.restaurant,
              label: "Food",
              amount: plan.foodBudget,
            ),
            _BudgetRow(
              icon: Icons.local_activity,
              label: "Activities",
              amount: plan.activitiesBudget,
            ),

            const Divider(),

            _BudgetRow(
              icon: Icons.account_balance_wallet,
              label: "Total",
              amount: plan.budgetAmount,
              bold: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _SummaryRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 12),
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}

class _BudgetRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final int amount;
  final bool bold;

  const _BudgetRow({
    required this.icon,
    required this.label,
    required this.amount,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: style)),
          Text(formatRupees(amount), style: style),
        ],
      ),
    );
  }
}
