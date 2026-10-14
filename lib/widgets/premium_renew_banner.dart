import 'package:flutter/material.dart';

import '../services/membership_service.dart';
import '../theme/look.dart';
import '../services/premium_link.dart';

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
    await PremiumLink.open(context);

    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;

    if (!PremiumLink.canBuyHere ||
        s == null ||
        !s.needsRenewal ||
        s.expiresAt == null) {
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

    final l = context.look;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: l.gold.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: l.gold.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.workspace_premium, color: l.gold),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(title, style: LookText.heading(20, color: l.ink)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              body,
              style: TextStyle(fontSize: 14, color: l.ink, height: 1.45),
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
