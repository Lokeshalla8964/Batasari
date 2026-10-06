import 'package:flutter/material.dart';

import '../services/block_service.dart';
import '../services/support_service.dart';
import '../theme/glass_theme.dart';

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
          style: TextButton.styleFrom(foregroundColor: context.glass.danger),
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

/// Reports a person to the Batasari team: an urgent Safety ticket that
/// names exactly who it's about and where they were met, so staff don't
/// have to ask "which traveller?". [where] is a short note such as
/// "trip Tirupati -> Hyderabad" or "squad Goa weekend".
Future<void> reportPerson(
  BuildContext context, {
  required String userId,
  required String name,
  required String where,
}) async {
  final reason = TextEditingController();

  final send = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text("Report $name?"),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Our team gets this as an urgent safety report and looks at "
            "it within 30 minutes. They aren't told who reported them.",
          ),
          const SizedBox(height: 12),
          TextField(
            controller: reason,
            maxLength: 500,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              hintText: "What happened? e.g. asked for money in advance",
              isDense: true,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text("Cancel"),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text("Report"),
        ),
      ],
    ),
  );

  final text = reason.text.trim();
  reason.dispose();

  if (send != true || !context.mounted) return;

  final ticket = await SupportService.raise(
    subject: "Report: $name",
    body:
        "${text.isEmpty ? "No details given." : text}\n\n"
        "Reported person: $name ($userId)\n"
        "Where: $where",
    category: "Safety",
  );

  if (!context.mounted) return;

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        ticket != null
            ? "Reported. Our team will look at it - you can also block them."
            : "Couldn't send the report. Check your connection.",
      ),
    ),
  );
}
