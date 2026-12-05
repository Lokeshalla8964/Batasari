import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../services/membership_service.dart';
import '../../services/payment_service.dart';
import '../../widgets/premium_renew_banner.dart' show premiumDate;
import '../../widgets/policy_links.dart';
import '../../services/premium_gate.dart';
import '../../services/notification_service.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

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
          color: context.look.gold.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: context.look.gold.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            Icon(Icons.workspace_premium, color: context.look.gold),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                "You're a Premium member until ${premiumDate(s.expiresAt!)}. "
                "Buying again adds to that.",
                style: TextStyle(
                  fontSize: 13.5,
                  color: context.look.ink,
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
            ? context.look.gold.withValues(alpha: 0.10)
            : context.look.wash,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        ended
            ? "Your Premium ended on ${premiumDate(s.expiresAt!)}. You "
                  "keep it until ${premiumDate(s.graceUntil!)} - renew by "
                  "then or your account goes back to free."
            : "Your Premium ends on ${premiumDate(s.expiresAt!)}. "
                  "Renewing now adds to that - you lose no days.",
        style: TextStyle(fontSize: 13, color: context.look.ink, height: 1.4),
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
        color: context.look.gold.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.look.gold.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.star, color: context.look.gold, size: 20),

          const SizedBox(width: 10),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Founding member price",
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: context.look.ink,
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
                    color: context.look.soft,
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
          color: selected ? context.look.wash : context.look.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? context.look.navy : context.look.rule,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: selected ? context.look.navy : context.look.soft,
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
                        style: LookText.heading(19, color: context.look.ink),
                      ),

                      if (plan.hasDiscount) ...[
                        const SizedBox(width: 8),

                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: context.look.success.withValues(
                              alpha: context.look.isDark ? 0.16 : 0.10,
                            ),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            "SAVE ${plan.discountPercent}%",
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              color: context.look.success,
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
                    style: TextStyle(fontSize: 13, color: context.look.soft),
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
                      color: context.look.soft,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),

                Text(
                  _formatMoney(plan.price),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: context.look.ink,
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
      appBar: const LookBar(),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(22, 26, 22, 26),
              decoration: BoxDecoration(
                color: context.look.brand,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.workspace_premium,
                    color: context.look.gold,
                    size: 34,
                  ),

                  const SizedBox(height: 10),

                  Text(
                    "Batasari Premium",
                    style: LookText.heading(30, color: Colors.white),
                  ),

                  const SizedBox(height: 8),

                  Text(
                    plan == null
                        ? "..."
                        : "${_formatMoney(plan.perMonth)} / month",
                    style: TextStyle(
                      color: context.look.gold,
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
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
                  color: context.look.gold.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: context.look.gold.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.wifi_off, color: context.look.gold, size: 20),

                    const SizedBox(width: 10),

                    Expanded(
                      child: Text(
                        "Could not load membership prices. Check your "
                        "connection and try again.",
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: context.look.soft,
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

              const LookSection(
                title: "Choose a plan",
                size: 22,
                padding: EdgeInsets.only(top: 4, bottom: 14),
              ),

              ...offer!.plans.map(_planCard),
            ],

            const LookSection(
              title: "What you get",
              size: 22,
              padding: EdgeInsets.only(top: 14, bottom: 16),
            ),

            // Only what the app actually does, each enforced where it
            // can't be skipped. This list used to lead with a lower
            // booking fee on tickets Batasari does not sell, promise
            // push notifications the app has no way to send, and
            // offer to remove a request limit nothing enforced.
            // Private messages left this list on 9 Oct 2026: they're
            // free for everyone now, between connected travellers.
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
                  "Answered within 4 hours instead of 24 - and when Laddu "
                  "can't solve something, it raises the ticket for you.",
            ),
            const _BenefitRow(
              icon: Icons.verified_outlined,
              title: "Verified tick in about a minute",
              subtitle:
                  "Your face check is done automatically - the same full "
                  "check, without waiting for a person.",
            ),
            const _BenefitRow(
              icon: Icons.workspace_premium_outlined,
              title: "Premium badge",
              subtitle: "Shown next to your name in every squad.",
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                "Private messages with your connections, squad chat, "
                "splitting costs, trip recaps and every safety feature stay "
                "free for everyone.",
                style: TextStyle(
                  fontSize: 13,
                  color: context.look.soft,
                  height: 1.45,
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
                child: isProcessing
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: context.look.soft,
                        ),
                      )
                    : Text(
                        price == null
                            ? "Get Premium"
                            : status?.isPremium == true
                            ? "Extend Premium · ${_formatMoney(price)}"
                            : "Pay ${_formatMoney(price)}",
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
              color: context.look.wash,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: context.look.navy, size: 20),
          ),

          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: context.look.ink,
                  ),
                ),

                const SizedBox(height: 3),

                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: context.look.soft,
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
