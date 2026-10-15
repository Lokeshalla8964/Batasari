import 'package:flutter/material.dart';

import '../models/destination_model.dart';
import '../services/user_location.dart';
import '../theme/look.dart';
import '../theme/place_colours.dart';
import 'network_photo.dart';

/// One destination, used by Explore, search results and category
/// listings so all three stay visually identical.
///
/// [compact] renders the strip version: a rounded photo with the name
/// under it, on the page. The full card carries the place's deep colour
/// (Colour Editorial), its photo on top.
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

  /// The rough budget, on the photo.
  Widget _budget() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        destination.budgetFromYou.label,
        style: const TextStyle(
          fontFamily: LookText.text,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Color(0xFF0E1726),
        ),
      ),
    );
  }

  /// "2 Days · 80 km from you".
  Widget _meta(Color color) {
    return ValueListenableBuilder(
      valueListenable: UserLocation.position,
      builder: (context, _, _) {
        // Distance from the traveller, once their location is known: this
        // used to read the distance from Hyderabad to everyone.
        final fromYou = destination.fromYouLabel;

        return Text(
          [destination.duration, ?fromYou].join(" · "),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 13.5, color: color),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    if (compact) {
      return SizedBox(
        width: 240,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  NetworkPhoto(
                    url: destination.coverImage,
                    height: 150,
                    width: double.infinity,
                    radius: 20,
                    fallbackIcon: Icons.landscape,
                  ),
                  Positioned(bottom: 10, left: 10, child: _budget()),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                destination.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: LookText.heading(18.5, color: l.ink),
              ),
              const SizedBox(height: 3),
              _meta(l.soft),
            ],
          ),
        ),
      );
    }

    final colour = placeColour(destination.name);
    final soft = Colors.white.withValues(alpha: 0.86);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Material(
        color: colour,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  NetworkPhoto(
                    url: destination.coverImage,
                    height: 196,
                    width: double.infinity,
                    radius: 0,
                    fallbackIcon: Icons.landscape,
                  ),
                  Positioned(bottom: 12, left: 12, child: _budget()),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 15, 18, 17),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      destination.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: LookText.heading(24, color: Colors.white),
                    ),
                    const SizedBox(height: 4),
                    _meta(soft),
                    const SizedBox(height: 10),
                    Text(
                      destination.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.45,
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Text(
                          "${destination.nearbyPlaces.length} places to visit",
                          style: TextStyle(fontSize: 13.5, color: soft),
                        ),
                        const Spacer(),
                        const Text(
                          "View details",
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          size: 17,
                          color: Colors.white,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
