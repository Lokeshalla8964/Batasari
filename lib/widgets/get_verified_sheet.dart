import 'package:flutter/material.dart';

import '../screens/profile/get_verified_screen.dart';
import '../services/verified_gate.dart';
import '../theme/look.dart';

/// "Get the Verified tick to connect": what someone sees when they try
/// to join, post or chat without the tick - and where the banners and
/// the chat bar lead. Four states: not verified yet, a selfie waiting
/// for the team, a selfie that wasn't approved, and a tick the team
/// paused.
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
        tint = context.look.gold;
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
        tint = context.look.danger;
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

      // A tick the team paused: the reason, and the way back. It used to
      // read as "Get the Verified tick", and the screen behind it said
      // "You're verified" - with no face check to take (10 Nov 2026).
      case VerifiedStep.paused:
        icon = Icons.pause_circle_outline;
        tint = context.look.gold;
        title = "Your Verified tick is paused";
        body =
            "${VerifiedGate.pausedWords(status.note)} Until then you can "
            "browse everything.";
        buttons = [
          ElevatedButton.icon(
            onPressed: () => _openVerification(context),
            icon: const Icon(Icons.photo_camera_front_outlined),
            label: const Text("Take a new face check"),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text("Not now"),
          ),
        ];

      case VerifiedStep.notVerified:
      case VerifiedStep.verified:
        icon = Icons.verified_outlined;
        tint = context.look.navy;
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
            // The sign in a soft circle of its colour, the title in the
            // serif.
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: tint.withValues(
                    alpha: context.look.isDark ? 0.16 : 0.09,
                  ),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 36, color: tint),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: LookText.heading(24, color: context.look.ink),
            ),
            if (body != null) ...[
              const SizedBox(height: 8),
              Text(
                body,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.5,
                  color: context.look.soft,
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
