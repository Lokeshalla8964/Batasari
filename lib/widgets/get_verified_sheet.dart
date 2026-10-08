import 'package:flutter/material.dart';

import '../screens/profile/get_verified_screen.dart';
import '../services/verified_gate.dart';
import '../theme/app_theme.dart';

/// "Get the Verified tick to connect": what someone sees when they try
/// to join, post or chat without the tick - and where the banners and
/// the chat bar lead. Three states: not verified yet, a selfie waiting
/// for the team, and a selfie that wasn't approved.
class GetVerifiedSheet extends StatelessWidget {
  const GetVerifiedSheet({super.key, required this.status});

  final VerifiedStatus status;

  static Future<void> show(BuildContext context, VerifiedStatus status) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => GetVerifiedSheet(status: status),
    );
  }

  /// The selfie step. The sheet closes first, so coming back lands on
  /// the screen the person was on; GetVerifiedScreen looks at the tick
  /// again when it closes.
  static Future<void> _openVerification(BuildContext context) async {
    final navigator = Navigator.of(context, rootNavigator: true);

    navigator.pop();

    await navigator.push(
      MaterialPageRoute(
        builder: (_) => const GetVerifiedScreen(alreadyVerified: false),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final IconData icon;
    final Color tint;
    final String title;
    final String? body;
    final List<Widget> buttons;

    switch (status.step) {
      case VerifiedStep.waiting:
        icon = Icons.hourglass_top;
        tint = AppTheme.gold;
        title = "We're checking your selfie";
        body =
            "You'll get a notification when it's approved, usually within "
            "a few hours. Until then you can browse everything.";
        buttons = [
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text("OK"),
          ),
        ];

      case VerifiedStep.rejected:
        icon = Icons.error_outline;
        tint = AppTheme.danger;
        title = "Your selfie wasn't approved";
        final note = status.note?.trim() ?? "";
        body = note.isEmpty ? null : note;
        buttons = [
          ElevatedButton.icon(
            onPressed: () => _openVerification(context),
            icon: const Icon(Icons.photo_camera_front_outlined),
            label: const Text("Try again"),
          ),
        ];

      case VerifiedStep.notVerified:
      case VerifiedStep.verified:
        icon = Icons.verified_outlined;
        tint = AppTheme.primary;
        title = "Get the Verified tick to connect";
        body =
            "To keep everyone safe, only verified travellers can join trips, "
            "post trips and chat. It takes a minute: fit your face in the "
            "circle and blink. Our team checks the photo, usually within a "
            "few hours.";
        buttons = [
          ElevatedButton.icon(
            onPressed: () => _openVerification(context),
            icon: const Icon(Icons.verified),
            label: const Text("Get the Verified tick"),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text("Not now"),
          ),
        ];
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(icon, size: 44, color: tint),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppTheme.ink,
              ),
            ),
            if (body != null) ...[
              const SizedBox(height: 8),
              Text(
                body,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: AppTheme.muted,
                ),
              ),
            ],
            const SizedBox(height: 20),
            ...buttons,
          ],
        ),
      ),
    );
  }
}
