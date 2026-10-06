import 'package:flutter/material.dart';

import '../screens/premium/premium_checkout_screen.dart';
import '../services/membership_service.dart';
import 'glass/glass.dart';

const _months = [
  "Jan",
  "Feb",
  "Mar",
  "Apr",
  "May",
  "Jun",
  "Jul",
  "Aug",
  "Sep",
  "Oct",
  "Nov",
  "Dec",
];

String premiumDate(DateTime d) => "${d.day} ${_months[d.month - 1]}";

/// "Your Premium has ended - renew by 30 Sep", on Home.
///
/// Shown only near the end: the 2 days before Premium ends, and the 2
/// days after it (when it still works, so a member can renew without
/// losing anything). The rest of the month it takes no space at all.
class PremiumRenewBanner extends StatefulWidget {
  const PremiumRenewBanner({super.key});

  @override
  State<PremiumRenewBanner> createState() => _PremiumRenewBannerState();
}

class _PremiumRenewBannerState extends State<PremiumRenewBanner> {
  PremiumStatus? _status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final found = await MembershipService.myStatus();

    if (mounted) setState(() => _status = found);
  }

  Future<void> _renew() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PremiumCheckoutScreen()),
    );

    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;

    if (s == null || !s.needsRenewal || s.expiresAt == null) {
      return const SizedBox.shrink();
    }

    final title = s.inGrace
        ? "Your Premium ended on ${premiumDate(s.expiresAt!)}"
        : "Your Premium ends on ${premiumDate(s.expiresAt!)}";

    final body = s.inGrace
        ? "You still have it until ${premiumDate(s.graceUntil!)}. Renew "
              "by then to keep your extras - after that your account goes "
              "back to free."
        : "Renew now to keep your extras. Renewing adds to the time you "
              "have left, so you lose no days.";

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: GlassSurface(
        radius: 24,
        soft: true,
        padding: const EdgeInsets.all(16),
        fill: context.glass.goldWash,
        borderColor: context.glass.gold.withValues(alpha: 0.45),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.workspace_premium, color: context.glass.gold),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: GlassTheme.heading(17, color: context.glass.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              body,
              style: TextStyle(
                fontSize: 13,
                color: context.glass.ink,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            GlassButton(
              onPressed: _renew,
              expand: true,
              child: const Text("Renew Premium"),
            ),
          ],
        ),
      ),
    );
  }
}
