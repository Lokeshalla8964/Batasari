import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../services/membership_service.dart';
import '../../services/payment_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/premium_renew_banner.dart' show premiumDate;
import '../../widgets/policy_links.dart';
import '../../services/premium_gate.dart';
import '../../services/notification_service.dart';

/// Buys Batasari Premium on its own - no trip attached. Reached from
/// the post-login upsell dialog and from the "Batasari Premium" entry
/// in the profile menu, so it's the one durable, always-available
/// place to pay for membership.
class PremiumCheckoutScreen extends StatefulWidget {
  const PremiumCheckoutScreen({super.key});

  @override
  State<PremiumCheckoutScreen> createState() => _PremiumCheckoutScreenState();
}

class _PremiumCheckoutScreenState extends State<PremiumCheckoutScreen> {
  final PaymentService _paymentService = PaymentService();

  Map<String, dynamic>? quote;

  /// Plans and prices come from the server - never hardcoded here, so
  /// the founding-member price switch takes effect without an app
  /// release.
  MembershipOffer? offer;

  String selectedPlanId = "1m";

  bool isLoadingPlans = true;

  bool isProcessing = false;

  /// The member's own dates, when they have Premium or just had it -
  /// so a renewal shows what it adds to.
  PremiumStatus? status;

  @override
  void initState() {
    super.initState();
    _loadPlans();
    _loadStatus();
  }

  Future<void> _loadStatus() async {
    final found = await MembershipService.myStatus();

    if (mounted) setState(() => status = found);
  }

  Widget _statusBanner(PremiumStatus s) {
    final ended = s.inGrace;

    // Most of the month: a plain "you're Premium" line. Only in the
    // last 2 days, and the 2 after, does it turn into a reminder.
    if (!s.needsRenewal) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.gold.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.gold.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            const Icon(Icons.workspace_premium, color: AppTheme.gold),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                "You're a Premium member until ${premiumDate(s.expiresAt!)}. "
                "Buying again adds to that.",
                style: const TextStyle(
                  fontSize: 13.5,
                  color: AppTheme.ink,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ended
            ? AppTheme.gold.withValues(alpha: 0.10)
            : AppTheme.primaryWash,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        ended
            ? "Your Premium ended on ${premiumDate(s.expiresAt!)}. You "
                  "keep it until ${premiumDate(s.graceUntil!)} - renew by "
                  "then or your account goes back to free."
            : "Your Premium ends on ${premiumDate(s.expiresAt!)}. "
                  "Renewing now adds to that - you lose no days.",
        style: const TextStyle(fontSize: 13, color: AppTheme.ink, height: 1.4),
      ),
    );
  }

  @override
  void dispose() {
    _paymentService.dispose();
    super.dispose();
  }

  Future<void> _loadPlans() async {
    final result = await MembershipService.fetchOffer();

    if (!mounted) {
      return;
    }

    setState(() {
      offer = result;
      isLoadingPlans = false;

      // While the founding price runs, open on one month - the Rs 9
      // it is advertised at. After that, on the plan that saves money.
      if (result != null && result.plans.isNotEmpty) {
        final pick = result.plans.firstWhere(
          (p) => result.isIntro ? p.id == "1m" : p.hasDiscount,
          orElse: () => result.plans.first,
        );

        selectedPlanId = pick.id;
      }
    });
  }

  MembershipPlan? get selectedPlan {
    final plans = offer?.plans;

    if (plans == null || plans.isEmpty) {
      return null;
    }

    return plans.firstWhere(
      (p) => p.id == selectedPlanId,
      orElse: () => plans.first,
    );
  }

  String _formatMoney(num amount) => "₹${amount.round()}";

  Future<void> _pay() async {
    setState(() => isProcessing = true);

    await _paymentService.startPayment(
      context: context,
      baseAmount: 0,
      standalone: true,
      addMembership: true,
      planId: selectedPlanId,
      description: "Batasari Premium - ${selectedPlan?.label ?? "membership"}",
      name: AuthService.displayName,
      email: AuthService.email ?? "",
      phone: "",
      onQuote: (base, fee, membership, total) {
        if (!mounted) return;

        setState(() {
          quote = {
            "base": base,
            "fee": fee,
            "membership": membership,
            "total": total,
          };
        });
      },
      // A membership purchase has no trip to reference, so the
      // booking id is ignored here - the grant itself is what the
      // backend recorded, in subscriptions.
      onVerified: (paymentId, _) {
        if (!mounted) return;

        setState(() => isProcessing = false);

        // Every cached "is this person Premium?" answer is now stale.
        PremiumGate.refresh();
        NotificationService.refreshTier();

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Welcome to Batasari Premium.")),
        );

        Navigator.pop(context);
      },
      onFailed: (_) {
        if (!mounted) return;

        setState(() => isProcessing = false);
      },
    );
  }

  /// The founding-member banner. Only shown while intro pricing is
  /// actually running - the server ends it by counting real members.
  /// No count of spots is shown.
  Widget _introBanner(MembershipOffer o) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.gold.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.gold.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.star, color: AppTheme.gold, size: 20),

          const SizedBox(width: 10),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Founding member price",
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.ink,
                  ),
                ),

                const SizedBox(height: 3),

                Text(
                  "${_formatMoney(o.monthlyPrice)}/month for early members. "
                  "It goes up to ${_formatMoney(o.standardPrice)}/month "
                  "after that.",
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: Colors.grey.shade700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _planCard(MembershipPlan plan) {
    final selected = plan.id == selectedPlanId;

    return GestureDetector(
      onTap: () => setState(() => selectedPlanId = plan.id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primary.withValues(alpha: 0.05)
              : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppTheme.primary : Colors.grey.shade300,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: selected ? AppTheme.primary : Colors.grey,
              size: 22,
            ),

            const SizedBox(width: 12),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        plan.label,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ink,
                        ),
                      ),

                      if (plan.hasDiscount) ...[
                        const SizedBox(width: 8),

                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            "SAVE ${plan.discountPercent}%",
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.green,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),

                  const SizedBox(height: 3),

                  Text(
                    "${_formatMoney(plan.perMonth)}/month"
                    "${plan.hasDiscount ? " · save ${_formatMoney(plan.savings)}" : ""}",
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),

            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (plan.hasDiscount)
                  Text(
                    _formatMoney(plan.undiscounted),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.grey.shade500,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),

                Text(
                  _formatMoney(plan.price),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.ink,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plan = selectedPlan;
    final price = plan?.price;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text("Batasari Premium")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: const Color(0xFF111827),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.workspace_premium,
                    color: AppTheme.gold,
                    size: 34,
                  ),

                  const SizedBox(height: 10),

                  const Text(
                    "Batasari Premium",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),

                  const SizedBox(height: 6),

                  Text(
                    plan == null
                        ? "..."
                        : "${_formatMoney(plan.perMonth)} / month",
                    style: const TextStyle(
                      color: AppTheme.gold,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                    ),
                  ),

                  if (plan != null && plan.months > 1) ...[
                    const SizedBox(height: 4),

                    Text(
                      "${_formatMoney(plan.price)} billed once for "
                      "${plan.label}",
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.65),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 20),

            // ------------------------------------------------
            // PLAN PICKER
            // ------------------------------------------------
            if (isLoadingPlans)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 30),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (offer == null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.orange.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.wifi_off, color: Colors.orange, size: 20),

                    const SizedBox(width: 10),

                    Expanded(
                      child: Text(
                        "Could not load membership prices. Check your "
                        "connection and try again.",
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              if (status != null &&
                  status!.isPremium &&
                  status!.expiresAt != null)
                _statusBanner(status!),

              if (offer!.isIntro) _introBanner(offer!),

              const Text(
                "Choose a plan",
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                ),
              ),

              const SizedBox(height: 10),

              ...offer!.plans.map(_planCard),

              const SizedBox(height: 14),
            ],

            // Only what the app actually does, each enforced where it
            // can't be skipped. This list used to lead with a lower
            // booking fee on tickets Batasari does not sell, promise
            // push notifications the app has no way to send, and
            // offer to remove a request limit nothing enforced.
            const _BenefitRow(
              icon: Icons.chat_bubble_outline,
              title: "Message any traveller",
              subtitle:
                  "Ask an organiser about the trip before you commit. "
                  "Replying to messages is always free.",
            ),
            const _BenefitRow(
              icon: Icons.all_inclusive,
              title: "Unlimited join requests",
              subtitle: "Free accounts can have 5 waiting for an answer.",
            ),
            const _BenefitRow(
              icon: Icons.groups_outlined,
              title: "Squads of up to 100",
              subtitle: "Free squads top out at 15 people.",
            ),
            const _BenefitRow(
              icon: Icons.headset_mic_outlined,
              title: "Priority support",
              subtitle:
                  "Answered within 4 hours instead of 24 - and when Dari "
                  "can't solve something, it raises the ticket for you.",
            ),
            const _BenefitRow(
              icon: Icons.workspace_premium_outlined,
              title: "Premium badge",
              subtitle: "Shown next to your name in every squad.",
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                "Squad chat, splitting costs, trip recaps and every safety "
                "feature stay free for everyone.",
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade600,
                  height: 1.4,
                ),
              ),
            ),

            const SizedBox(height: 10),

            const Center(child: PolicyLinks(pages: ["terms", "refund"])),

            const SizedBox(height: 26),

            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: isProcessing ? null : _pay,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.grey.shade400,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                child: isProcessing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        price == null
                            ? "Get Premium"
                            : status?.isPremium == true
                            ? "Extend Premium · ${_formatMoney(price)}"
                            : "Pay ${_formatMoney(price)}",
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BenefitRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _BenefitRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: AppTheme.primary, size: 20),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.ink,
                  ),
                ),

                const SizedBox(height: 3),

                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
