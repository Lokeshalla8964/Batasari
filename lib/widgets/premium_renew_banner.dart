import 'package:flutter/material.dart';

import '../screens/premium/premium_checkout_screen.dart';
import '../services/membership_service.dart';
import '../theme/app_theme.dart';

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
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.gold.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.gold.withValues(alpha: 0.4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.workspace_premium, color: AppTheme.gold),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              body,
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.ink,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _renew,
                child: const Text("Renew Premium"),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
