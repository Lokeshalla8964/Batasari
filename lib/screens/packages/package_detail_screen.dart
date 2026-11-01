import 'package:flutter/material.dart';

import '../../models/trip_estimate.dart';
import '../../services/auth_service.dart';
import '../../services/package_service.dart';
import '../../services/payment_service.dart';
import '../../services/premium_gate.dart';
import '../premium/premium_upsell_dialog.dart';
import '../../theme/look.dart';
import '../../widgets/count_picker.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';
import '../../widgets/place_image.dart';
import '../../widgets/sign_in_required.dart';
import '../../widgets/verified_badge_chip.dart';
import 'package_booked_screen.dart';

/// One private package: what it is, who runs it, what it costs, and
/// booking it - how many people, which day, and paying in the app.
///
/// The operator's phone and email are not here (the server never sends
/// them before payment); the page says when they come.
class PackageDetailScreen extends StatefulWidget {
  const PackageDetailScreen({
    super.key,
    required this.package,
    this.today,
    this.member,
  });

  final TripPackage package;

  /// What "today" is - for tests. The real date otherwise.
  final DateTime? today;

  /// Whether the traveller is a Premium member - for tests. Read from
  /// PremiumGate otherwise (the server decides what is charged).
  final bool? member;

  @override
  State<PackageDetailScreen> createState() => _PackageDetailScreenState();
}

class _PackageDetailScreenState extends State<PackageDetailScreen> {
  int travellers = 1;
  DateTime? start;
  bool paying = false;

  /// Made on the first tap of Pay: the payment plugin isn't needed to
  /// look at a package.
  PaymentService? _payments;

  TripPackage get p => widget.package;
  DateTime get _now => widget.today ?? DateTime.now();
  bool get _member => widget.member ?? PremiumGate.isPremium;

  /// What a member saves on this booking; 0 for everyone else.
  int get _saving => _member ? p.memberSaving(travellers) : 0;

  @override
  void dispose() {
    _payments?.dispose();
    super.dispose();
  }

  static String isoDate(DateTime d) =>
      "${d.year.toString().padLeft(4, "0")}-${d.month.toString().padLeft(2, "0")}-${d.day.toString().padLeft(2, "0")}";

  String get _when {
    if (p.runsOnRequest) return "Any day you choose";

    final from = p.availableFrom;
    final to = p.availableTo;

    if (from != null && to != null) return "${packageDayLabel(from)} to ${packageDayLabel(to)}";
    if (from != null) return "From ${packageDayLabel(from)}";

    return "Until ${packageDayLabel(to!)}";
  }

  Future<void> _chooseDate() async {
    final first = p.firstStart(_now);
    final last = p.lastStart(_now);
    final current = start;

    final picked = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: last,
      initialDate: current != null && !current.isBefore(first) && !current.isAfter(last)
          ? current
          : first,
      helpText: "Which day do you start?",
    );

    if (picked != null && mounted) setState(() => start = picked);
  }

  Future<void> _pay() async {
    final day = start;

    if (day == null) {
      await _chooseDate();
      return;
    }

    if (!AuthService.isSignedIn) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const SignInRequired(
            title: "Book a package",
            reason: "Sign in to book this trip",
          ),
        ),
      );
      return;
    }

    setState(() => paying = true);

    final payments = _payments ??= PaymentService();

    await payments.startPackagePayment(
      context: context,
      packageId: p.id,
      travellers: travellers,
      travelDate: isoDate(day),
      title: p.title,
      name: AuthService.displayName,
      email: AuthService.email ?? "",
      phone: AuthService.user?.phone ?? "",
      onVerified: (_, reference) => _paid(day, reference),
      onFailed: (_) {
        if (mounted) setState(() => paying = false);
      },
    );
  }

  /// Paid and confirmed by the server: the contact details are the
  /// traveller's now. The booking is filed as the payment is confirmed,
  /// so this rarely needs a second ask.
  Future<void> _paid(DateTime day, String? reference) async {
    PackageContact? contact;

    for (var attempt = 0; attempt < 3 && contact == null; attempt++) {
      if (attempt > 0) await Future.delayed(const Duration(seconds: 2));
      contact = await PackageService.contact(p.id);
    }

    if (!mounted) return;

    await Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => PackageBookedScreen(
          package: p,
          travellers: travellers,
          paid: p.totalFor(travellers) - _saving,
          start: day,
          contact: contact,
          reference: reference,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Scaffold(
      backgroundColor: l.canvas,
      extendBodyBehindAppBar: true,
      appBar: const LookBar(transparent: true),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          PlaceImage(place: p.destination, height: 270),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CapsLabel("Private package"),
                const SizedBox(height: 6),
                Text(p.title, style: LookText.heading(28, color: l.ink, height: 1.15)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        "by ${p.operatorName}",
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: l.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const VerifiedBadgeChip(verified: true),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  "A tour operator Batasari has checked"
                  "${p.operatorCity == null ? "" : ", based in ${p.operatorCity}"}.",
                  style: TextStyle(fontSize: 13, color: l.soft),
                ),
                if (p.summary != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    p.summary!,
                    style: TextStyle(fontSize: 15.5, height: 1.45, color: l.ink),
                  ),
                ],
                const SizedBox(height: 18),
                LookCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      LookFact(
                        icon: Icons.schedule,
                        label: "How long",
                        value: p.lengthLabel,
                      ),
                      if (p.fromCity != null) ...[
                        const SizedBox(height: 16),
                        LookFact(
                          icon: Icons.trip_origin,
                          label: "Starts from",
                          value: p.fromCity!,
                        ),
                      ],
                      const SizedBox(height: 16),
                      LookFact(icon: Icons.event, label: "When", value: _when),
                      const SizedBox(height: 16),
                      LookFact(
                        icon: Icons.payments_outlined,
                        label: "Price",
                        value: "${formatRupees(p.price)} per person",
                        note: "The whole package, paid in the app.",
                      ),
                    ],
                  ),
                ),
                if (p.description != null) ...[
                  const SizedBox(height: 24),
                  Text("The plan", style: LookText.heading(21, color: l.ink)),
                  const SizedBox(height: 8),
                  Text(
                    p.description!,
                    style: TextStyle(fontSize: 14.5, height: 1.55, color: l.ink),
                  ),
                ],
                if (p.inclusions.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text("Included", style: LookText.heading(21, color: l.ink)),
                  const SizedBox(height: 8),
                  ...p.inclusions.map((i) => _line(Icons.check_circle_outline, l.success, i)),
                ],
                if (p.exclusions.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text("Not included", style: LookText.heading(21, color: l.ink)),
                  const SizedBox(height: 8),
                  ...p.exclusions.map((i) => _line(Icons.remove_circle_outline, l.soft, i)),
                ],
                const SizedBox(height: 24),
                _note(
                  icon: Icons.event_busy_outlined,
                  title: "If you cancel",
                  body: p.cancellationPolicy ??
                      "Ask the operator about cancelling before you book.",
                ),
                const SizedBox(height: 12),
                _note(
                  icon: Icons.lock_outline,
                  title: "Contact details after you pay",
                  body: "The operator's phone number and email appear as soon "
                      "as your payment is confirmed. They get your name, phone "
                      "number and email too, to plan the trip with you.",
                ),
                const SizedBox(height: 24),
                Text("Book this trip", style: LookText.heading(21, color: l.ink)),
                const SizedBox(height: 12),
                LookCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CountPicker(
                        label: "Travellers",
                        value: travellers,
                        min: 1,
                        max: p.maxPerBooking,
                        onChanged: (n) => setState(() => travellers = n),
                        helperText: p.maxTravellers == null
                            ? null
                            : "Up to ${p.maxTravellers} on one booking.",
                      ),
                      const SizedBox(height: 16),
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: _chooseDate,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: LookFact(
                            icon: Icons.calendar_month_outlined,
                            label: "Start date",
                            value: start == null ? "Choose a day" : packageDayLabel(start!),
                            note: start == null ? "From tomorrow onwards." : "Tap to change.",
                          ),
                        ),
                      ),
                      _premiumLine(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: _payBar(),
    );
  }

  Widget _line(IconData icon, Color colour, String text) {
    final l = context.look;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: colour),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 14.5, height: 1.4, color: l.ink)),
          ),
        ],
      ),
    );
  }

  Widget _note({required IconData icon, required String title, required String body}) {
    final l = context.look;

    return LookCard(
      color: l.wash,
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 21, color: l.navy),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: l.ink),
                ),
                const SizedBox(height: 4),
                Text(body, style: TextStyle(fontSize: 13.5, height: 1.5, color: l.soft)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Under the booking card: what Premium takes off, for a member, or
  /// that members pay less, for everyone else (the dialog explains
  /// Premium; the app itself doesn't sell it - see PremiumLink).
  Widget _premiumLine() {
    final l = context.look;
    final percent = p.memberDiscountPercent;

    if (percent <= 0) return const SizedBox.shrink();

    final shown = percent == percent.roundToDouble()
        ? percent.toStringAsFixed(0)
        : percent.toStringAsFixed(1);

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: _member ? null : () => PremiumUpsellDialog.show(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(Icons.workspace_premium, size: 20, color: l.gold),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _member
                    ? "Premium: you save ${formatRupees(_saving)} ($shown% off)"
                    : "Premium members pay $shown% less on this package",
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _member ? l.success : l.ink,
                ),
              ),
            ),
            if (!_member) Icon(Icons.chevron_right, size: 20, color: l.soft),
          ],
        ),
      ),
    );
  }

  Widget _payBar() {
    final l = context.look;
    final total = p.totalFor(travellers) - _saving;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: l.surface,
        border: Border(top: BorderSide(color: l.rule)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatRupees(total),
                      maxLines: 1,
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: l.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "for $travellers ${travellers == 1 ? "traveller" : "travellers"}",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: l.soft),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                onPressed: paying ? null : _pay,
                child: paying
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(start == null ? "Choose a date" : "Pay ${formatRupees(total)}"),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
