import 'package:flutter/material.dart';

import '../models/passenger_model.dart';

/// One passenger row on the trip planner.
///
/// [needsUpdate] is true when the traveller's details were entered
/// for a different transport than the one now selected, which is
/// surfaced as an amber badge rather than silently discarding data.
class PassengerCard extends StatelessWidget {
  final Passenger passenger;
  final bool needsUpdate;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const PassengerCard({
    super.key,
    required this.passenger,
    required this.onEdit,
    required this.onDelete,
    this.needsUpdate = false,
  });

  @override
  Widget build(BuildContext context) {
    final name = passenger.fullName;

    final summary = passenger.modeSummary;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: needsUpdate ? Colors.amber.shade400 : Colors.grey.shade200,
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            child: Icon(
              passenger.mode == TransportMode.none
                  ? Icons.person
                  : passenger.mode.icon,
            ),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? "Passenger" : name,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),

                const SizedBox(height: 3),

                Text(
                  passenger.phone,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),

                // The mode-specific value, so it is visible that the
                // form actually branched on transport.
                if (summary != null && summary.isNotEmpty) ...[
                  const SizedBox(height: 3),

                  Text(
                    summary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ],

                if (needsUpdate) ...[
                  const SizedBox(height: 6),

                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade100,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      "Update needed",
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.amber.shade900,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          IconButton(
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 20),
          ),

          IconButton(
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline, size: 20),
          ),
        ],
      ),
    );
  }
}
