import 'package:flutter/material.dart';

import '../theme/glass_theme.dart';

/// A small "Verified" badge for someone else's card - a companion
/// trip post, a join request, anywhere a stranger's trust signal
/// needs to show compactly.
///
/// Not the same widget as the badge on Profile
/// (lib/screens/profile/profile_screen.dart): that one is about your
/// own account and has a two-state "Verified Traveler" / "Not
/// verified yet" chip with an explainer dialog attached. Showing "Not
/// verified" on every stranger's card would just be noise - this
/// renders nothing at all when [verified] is false.
class VerifiedBadgeChip extends StatelessWidget {
  final bool verified;
  final double iconSize;
  final double fontSize;

  const VerifiedBadgeChip({
    super.key,
    required this.verified,
    this.iconSize = 14,
    this.fontSize = 11,
  });

  @override
  Widget build(BuildContext context) {
    if (!verified) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      // The green tint, in light and dark.
      decoration: BoxDecoration(
        color: context.glass.successWash,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: context.glass.success.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.verified, color: context.glass.success, size: iconSize),
          const SizedBox(width: 4),
          Text(
            "Verified",
            style: TextStyle(
              color: context.glass.success,
              fontWeight: FontWeight.bold,
              fontSize: fontSize,
            ),
          ),
        ],
      ),
    );
  }
}
