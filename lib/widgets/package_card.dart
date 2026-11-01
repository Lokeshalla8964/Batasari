import 'package:flutter/material.dart';

import '../models/trip_estimate.dart';
import '../services/package_service.dart';
import '../theme/look.dart';
import 'look_widgets.dart';
import 'place_image.dart';
import 'verified_badge_chip.dart';

/// A private package in a list: the place's photo, what it is, who runs
/// it and the price per person. No contact details - those come after
/// payment.
class PackageCard extends StatelessWidget {
  const PackageCard({super.key, required this.package, this.onTap});

  final TripPackage package;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final p = package;

    return LookCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PlaceImage(
            place: p.destination,
            width: 92,
            height: 104,
            radius: 16,
            credit: false,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // A new package Premium members see a day early.
                if (p.isMembersFirst(DateTime.now())) ...[
                  Row(
                    children: [
                      Icon(Icons.workspace_premium, size: 15, color: l.gold),
                      const SizedBox(width: 4),
                      Text(
                        "Members first",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: l.gold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  p.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: LookText.heading(17.5, color: l.ink, height: 1.2),
                ),
                const SizedBox(height: 4),
                Text(
                  "${p.destination} · ${p.lengthLabel}",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: l.soft),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        "by ${p.operatorName}",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: l.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const VerifiedBadgeChip(verified: true, iconSize: 13, fontSize: 11.5),
                  ],
                ),
                const SizedBox(height: 8),
                // Prices in the sans: the serif has no rupee sign.
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: formatRupees(p.price),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: l.ink,
                        ),
                      ),
                      TextSpan(
                        text: " per person",
                        style: TextStyle(fontSize: 12.5, color: l.soft),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
