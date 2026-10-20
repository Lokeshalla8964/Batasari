import 'package:flutter/material.dart';

import '../services/launch_service.dart';
import '../theme/look.dart';

/// The free photos of places are other people's work, and their licences
/// ask for a credit. Instead of "Photo: Wikimedia Commons" written over
/// the page (Lokesh's list, item 17), a small ⓘ on the photo, which
/// opens that photo's page - who took it, and its licence. Lists of
/// places don't have one of their own any more; each photo does (Lokesh,
/// 21 Oct 2026).

/// The ⓘ for the corner of one photo. [page] is the photo's Wikimedia
/// page; without one, it explains where the photos come from.
class PhotoCreditBadge extends StatelessWidget {
  const PhotoCreditBadge({super.key, required this.page});

  final String? page;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: "Photo credit",
      child: Material(
        color: Colors.white.withValues(alpha: 0.88),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => page != null
              ? LaunchService.openLink(page)
              : showPhotoCredits(context),
          child: Padding(
            padding: EdgeInsets.all(5),
            child: Icon(Icons.info_outline, size: 17, color: context.look.ink),
          ),
        ),
      ),
    );
  }
}

Future<void> showPhotoCredits(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.fromLTRB(22, 0, 22, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "About these photos",
            style: LookText.heading(24, color: context.look.ink),
          ),
          SizedBox(height: 8),
          Text(
            "They come from Wikimedia Commons, shared under free licences "
            "by the people who took them. Open a place and tap the ⓘ on "
            "its photo to see who took it and its licence.",
            style: TextStyle(
              fontSize: 14.5,
              height: 1.5,
              color: context.look.ink,
            ),
          ),
        ],
      ),
    ),
  );
}
