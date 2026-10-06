import 'package:flutter/material.dart';

import '../models/destination_model.dart';
import '../services/user_location.dart';
import 'network_photo.dart';
import 'glass/glass.dart';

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
    final g = context.glass;

    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 0 : 16),
      child: PressScale(
        child: GestureDetector(
          onTap: onTap,
          child: GlassSurface(
            radius: 28,
            soft: true,
            width: compact ? 240 : null,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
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

                      // The budget on white glass over the photo.
                      Positioned(
                        bottom: 10,
                        left: 10,
                        child: GlassPill(
                          blur: true,
                          fill: Colors.white.withValues(alpha: 0.62),
                          borderColor: Colors.white.withValues(alpha: 0.85),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          child: Text(
                            destination.budget,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0E7A4B),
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
                          style: GlassTheme.heading(
                            compact ? 17 : 19,
                            color: g.ink,
                          ),
                        ),

                        const SizedBox(height: 6),

                        // Distance from the traveller, once their location is
                        // known: this used to read the distance from Hyderabad
                        // to everyone.
                        ValueListenableBuilder(
                          valueListenable: UserLocation.position,
                          builder: (context, _, _) {
                            final fromYou = destination.fromYouLabel;

                            return Row(
                              children: [
                                Icon(
                                  Icons.schedule,
                                  size: 13,
                                  color: context.glass.ink2,
                                ),

                                const SizedBox(width: 4),

                                Text(
                                  destination.duration,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: context.glass.ink2,
                                  ),
                                ),

                                if (fromYou != null) ...[
                                  const SizedBox(width: 12),

                                  Icon(
                                    Icons.location_on_outlined,
                                    size: 13,
                                    color: context.glass.ink2,
                                  ),

                                  const SizedBox(width: 4),

                                  Flexible(
                                    child: Text(
                                      fromYou,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: context.glass.ink2,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            );
                          },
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
                              color: context.glass.ink2,
                            ),
                          ),

                          const SizedBox(height: 11),

                          Row(
                            children: [
                              Icon(
                                Icons.place_outlined,
                                size: 14,
                                color: g.sky,
                              ),

                              const SizedBox(width: 5),

                              Text(
                                "${destination.nearbyPlaces.length} places to visit",
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: g.sky,
                                ),
                              ),

                              const Spacer(),

                              Text(
                                "View details",
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: g.sky,
                                ),
                              ),

                              Icon(Icons.chevron_right, size: 17, color: g.sky),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
