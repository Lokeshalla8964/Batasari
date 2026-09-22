import 'package:flutter/material.dart';

import '../models/destination_model.dart';
import 'network_photo.dart';
import '../theme/app_theme.dart';

/// One destination, used by Explore, search results and category
/// listings so all three stay visually identical.
///
/// [compact] renders a shorter card for horizontal strips.
class DestinationCard extends StatelessWidget {
  final Destination destination;
  final VoidCallback onTap;
  final bool compact;

  const DestinationCard({
    super.key,
    required this.destination,
    required this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: EdgeInsets.only(bottom: compact ? 0 : 16),
        width: compact ? 240 : null,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.grey.shade200),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ------------------------------------------------------
            // PHOTO + RATING
            // ------------------------------------------------------
            Stack(
              children: [
                NetworkPhoto(
                  url: destination.coverImage,
                  height: compact ? 130 : 190,
                  width: double.infinity,
                  radius: 0,
                  fallbackIcon: Icons.landscape,
                ),

                Positioned(
                  top: 10,
                  right: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star, size: 13, color: Colors.amber),

                        const SizedBox(width: 4),

                        Text(
                          destination.rating.toString(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                Positioned(
                  bottom: 10,
                  left: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      destination.budget,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.green.shade800,
                      ),
                    ),
                  ),
                ),
              ],
            ),

            // ------------------------------------------------------
            // DETAILS
            // ------------------------------------------------------
            Padding(
              padding: EdgeInsets.all(compact ? 11 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    destination.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: compact ? 15 : 18,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF172033),
                    ),
                  ),

                  const SizedBox(height: 6),

                  Row(
                    children: [
                      Icon(
                        Icons.schedule,
                        size: 13,
                        color: Colors.grey.shade600,
                      ),

                      const SizedBox(width: 4),

                      Text(
                        destination.duration,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Colors.grey.shade600,
                        ),
                      ),

                      const SizedBox(width: 12),

                      Icon(
                        Icons.location_on_outlined,
                        size: 13,
                        color: Colors.grey.shade600,
                      ),

                      const SizedBox(width: 4),

                      Flexible(
                        child: Text(
                          destination.distance,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ),
                    ],
                  ),

                  if (!compact) ...[
                    const SizedBox(height: 9),

                    Text(
                      destination.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.45,
                        color: Colors.grey.shade700,
                      ),
                    ),

                    const SizedBox(height: 11),

                    Row(
                      children: [
                        Icon(
                          Icons.place_outlined,
                          size: 14,
                          color: AppTheme.primary,
                        ),

                        const SizedBox(width: 5),

                        Text(
                          "${destination.nearbyPlaces.length} places to visit",
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.primary,
                          ),
                        ),

                        const Spacer(),

                        Text(
                          "View details",
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primary,
                          ),
                        ),

                        Icon(
                          Icons.chevron_right,
                          size: 17,
                          color: AppTheme.primary,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
