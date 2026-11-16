import 'package:flutter/material.dart';
import 'network_photo.dart';

import '../services/auth_service.dart';
import '../theme/look.dart';

/// The signed-in user's avatar, used everywhere their face should
/// appear (home header, home app bar, profile, edit profile).
///
/// Before this existed the same user rendered three different ways -
/// initials on the Home tab, a generic grey person icon on every other
/// tab, and the hardcoded name "Loki" on Profile. This is the single
/// place that decides what a user looks like.
///
/// Listens to [AuthService.avatarUrl], so changing the photo anywhere
/// updates every avatar on screen at once with no manual refresh.
/// Falls back to initials when there is no photo, and again if the
/// photo fails to load (offline, deleted file, CORS on web) - an avatar
/// should never be a broken-image box.
class UserAvatar extends StatelessWidget {
  final double radius;

  /// Shows a camera badge in the bottom-right and makes the whole
  /// avatar tappable. Used on the screens where changing the photo is
  /// the point.
  final VoidCallback? onEdit;

  /// Overrides the initials background. Profile tints it by travel
  /// level; elsewhere the app blue is right.
  final Color? backgroundColor;

  final Color? foregroundColor;

  const UserAvatar({
    super.key,
    this.radius = 20,
    this.onEdit,
    this.backgroundColor,
    this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    // Navy with a white initial, as in the look; a light circle with a
    // dark initial in dark.
    final l = context.look;
    final bg = backgroundColor ?? l.navy;
    final fg = foregroundColor ?? l.onNavy;

    final avatar = ValueListenableBuilder<String?>(
      valueListenable: AuthService.avatarUrl,
      builder: (context, url, _) {
        final hasPhoto = url != null && url.trim().isNotEmpty;

        return CircleAvatar(
          radius: radius,
          backgroundColor: bg,
          // foregroundImage (not backgroundImage) so that a failed load
          // falls through to the child initials instead of showing an
          // empty circle.
          foregroundImage: hasPhoto
              ? sizedNetworkImage(context, url, radius * 2)
              : null,
          onForegroundImageError: hasPhoto ? (_, _) {} : null,
          child: Text(
            AuthService.initials,
            style: LookText.heading(radius * 0.86, color: fg, height: 1),
          ),
        );
      },
    );

    if (onEdit == null) {
      return avatar;
    }

    return GestureDetector(
      onTap: onEdit,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,

          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: l.accent,
                shape: BoxShape.circle,
                border: Border.all(color: l.surface, width: 2),
              ),
              child: Icon(
                Icons.photo_camera,
                size: radius * 0.42,
                color: l.onAccent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
