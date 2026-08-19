import 'package:flutter/material.dart';

import '../models/itinerary_day.dart';
import '../utils/formatters.dart';

/// One day of the itinerary, collapsed to its title until tapped.
class ItineraryCard extends StatelessWidget {
  final ItineraryDay day;

  /// The first day of a trip starts expanded.
  final bool initiallyExpanded;

  const ItineraryCard({
    super.key,
    required this.day,
    this.initiallyExpanded = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      elevation: 3,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        shape: const Border(),
        collapsedShape: const Border(),
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.primary,
          foregroundColor: theme.colorScheme.onPrimary,
          child: Text("${day.dayNumber}"),
        ),
        title: Text(
          day.title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(formatDate(day.date)),
        childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        children: [
          for (final activity in day.activities)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(activity)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
