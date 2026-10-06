import 'package:flutter/material.dart';
import '../theme/glass_theme.dart';

/// The warning before paying another traveller by UPI - shown every
/// time, wherever the app opens a UPI app with someone else's ID.
///
/// The owner's own words, tidied: make sure you trust the person, and
/// know that money lost to fraud or a scam can't be recovered by
/// Batasari. UPI moves money person to person; Batasari never holds it
/// and can't reverse it.
///
/// True when they chose to go ahead.
Future<bool> confirmUpiPayment(
  BuildContext context, {
  required String payeeName,
  required double amount,
}) async {
  final name = payeeName.trim().isEmpty ? "this person" : payeeName.trim();
  final rupees = "₹${amount.round()}";

  Widget point(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: context.glass.brand),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 13.5, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }

  final go = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: Icon(Icons.shield_outlined, color: context.glass.orange),
      title: const Text("Before you pay"),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            point(
              Icons.person_search_outlined,
              "Only pay someone you trust - ideally after you've talked "
              "or met since joining the trip.",
            ),
            point(
              Icons.payments_outlined,
              "This money goes straight to $name from your UPI app. It "
              "doesn't go through Batasari.",
            ),
            point(
              Icons.pin_outlined,
              "Pay only the amount you agreed. Never share your UPI PIN "
              "or an OTP with anyone.",
            ),
            Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.glass.orangeWash,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: context.glass.orange.withValues(alpha: 0.32),
                ),
              ),
              child: const Text(
                "If you lose money to fraud or a scam after paying, "
                "Batasari can't get it back and isn't responsible for it.",
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF9A3412),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text("Cancel"),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text("I trust them, pay $rupees"),
        ),
      ],
    ),
  );

  return go == true;
}
