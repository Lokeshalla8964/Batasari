import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../services/premium_link.dart';

/// Shown once, ever, right after a user's first login - see
/// HomeScreen's justLoggedIn handling and PremiumUpsellService for
/// the "only once" bookkeeping. This widget itself has no opinion on
/// whether it should be shown; the caller decides that.
class PremiumUpsellDialog extends StatelessWidget {
  const PremiumUpsellDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const PremiumUpsellDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppTheme.gold.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.workspace_premium,
                color: AppTheme.gold,
                size: 28,
              ),
            ),

            const SizedBox(height: 16),

            const Text(
              "Travel with more people",
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppTheme.ink,
              ),
            ),

            const SizedBox(height: 6),

            Text(
              "Batasari Premium",
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.grey.shade600,
              ),
            ),

            const SizedBox(height: 18),

            // Every line here is something the app actually does. The
            // list used to open with a lower booking fee on tickets
            // Batasari no longer sells, and promised push notifications
            // from an app that has none. Private messages left it on 9 Oct
            // 2026: free for everyone now, between connected travellers.
            const _Benefit(text: "Unlimited join requests (free: 5 at a time)"),
            const _Benefit(text: "Squads of up to 100 people (free: 15)"),
            const _Benefit(
              text: "Support within 4 hours - Dari raises tickets for you",
            ),
            const _Benefit(text: "Premium badge in your squads"),

            const SizedBox(height: 22),

            // The app doesn't sell Premium (see PremiumLink).
            if (!PremiumLink.canBuyHere)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                  child: const Text("OK"),
                ),
              )
            else ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);

                    PremiumLink.open(context);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    "See Premium",
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),

              const SizedBox(height: 6),

              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text("Maybe later"),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Benefit extends StatelessWidget {
  final String text;

  const _Benefit({required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check_circle, color: AppTheme.success, size: 18),

          const SizedBox(width: 8),

          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: AppTheme.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
