import 'package:flutter/material.dart';

import '../services/block_service.dart';
import '../theme/app_theme.dart';

/// Asks "Block [name]?" and blocks them. True when they were blocked.
///
/// Used from a trip's organiser, a join request, and a squad member -
/// wherever someone might need to stop another person reaching them.
Future<bool> confirmAndBlock(
  BuildContext context, {
  required String userId,
  required String name,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text("Block $name?"),
      content: const Text(
        "You won't see each other's trips, posts or messages, and they "
        "can't ask to join your trips or message you. They aren't told. "
        "You can unblock them in Profile → Privacy & Security.",
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text("Cancel"),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
          child: const Text("Block"),
        ),
      ],
    ),
  );

  if (ok != true || !context.mounted) return false;

  final done = await BlockService.block(userId);

  if (!context.mounted) return done;

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        done ? "$name is blocked." : "Couldn't block them. Please try again.",
      ),
    ),
  );

  return done;
}
