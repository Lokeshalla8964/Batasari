import 'package:flutter/material.dart';

import '../models/trip_plan_model.dart';
import '../theme/glass_theme.dart';

/// Shows how much of the traveller's budget a trip has used.
///
/// Renders nothing at all when no budget was set - an empty bar
/// claiming "0% of ₹0 used" is worse than saying nothing, and most
/// travellers skip the field.
///
/// The colour is the honest signal: green while there is room, amber
/// as it gets tight, red once the plan costs more than they said they
/// wanted to spend. Going over is never blocked - it is their money
/// and their trip - but it is never hidden either.
class BudgetBar extends StatelessWidget {
  final TripPlan trip;

  /// Shown above the bar. Defaults to a plain label.
  final String label;

  const BudgetBar({super.key, required this.trip, this.label = "Your budget"});

  @override
  Widget build(BuildContext context) {
    if (!trip.hasBudget) {
      return const SizedBox.shrink();
    }

    final used = trip.budgetUsedFraction;
    final over = trip.isOverBudget;

    final Color colour = over
        ? const Color(0xFFDC2626)
        : used > 0.85
        ? const Color(0xFFD97706)
        : const Color(0xFF16A34A);

    final remaining = trip.budgetRemaining ?? 0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: over ? colour.withValues(alpha: 0.4) : context.glass.line,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: context.glass.ink2,
                  ),
                ),
              ),

              Text(
                "₹${trip.estimatedTotal.round()} of ₹${trip.budget!.round()}",
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),

          const SizedBox(height: 9),

          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: used,
              minHeight: 8,
              backgroundColor: context.glass.line,
              valueColor: AlwaysStoppedAnimation<Color>(colour),
            ),
          ),

          const SizedBox(height: 8),

          Row(
            children: [
              Icon(
                over ? Icons.error_outline : Icons.check_circle_outline,
                size: 15,
                color: colour,
              ),

              const SizedBox(width: 6),

              Expanded(
                child: Text(
                  over
                      ? "₹${trip.overBudgetBy.round()} over your budget"
                      : "₹${remaining.round()} left to spend",
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: colour,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
