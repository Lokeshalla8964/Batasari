import 'package:flutter/material.dart';

import '../../services/premium_link.dart';
import '../../theme/look.dart';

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
      // Scrolls on a small phone: the list of what Premium includes grew
      // with private packages, Connect filters and trip boost.
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: context.look.gold.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.workspace_premium,
                color: context.look.gold,
                size: 28,
              ),
            ),

            const SizedBox(height: 16),

            Text(
              "Travel with more people",
              style: LookText.heading(26, color: context.look.ink),
            ),

            const SizedBox(height: 6),

            Text(
              "Batasari Premium",
              style: LookText.hint(color: context.look.gold),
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
              text: "Support within 4 hours - Laddu raises tickets for you",
            ),
            const _Benefit(text: "Verified tick in about a minute - checked automatically"),
            const _Benefit(text: "Premium badge in your squads"),
            const _Benefit(text: "2% off private packages from tour operators"),
            const _Benefit(text: "New private packages a day before everyone"),
            const _Benefit(text: "Find travellers by language and age in Connect"),
            const _Benefit(text: "Boost your trip to the top for a day, once a week"),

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
                  child: const Text("See Premium"),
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
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              Icons.check_circle,
              color: context.look.success,
              size: 19,
            ),
          ),

          const SizedBox(width: 10),

          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                height: 1.45,
                color: context.look.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
