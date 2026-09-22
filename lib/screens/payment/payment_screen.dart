import 'package:flutter/foundation.dart' show kIsWeb;
import '../../services/auth_gate.dart';
import '../../services/auth_service.dart';
import 'package:flutter/material.dart';

import '../../models/trip_plan_model.dart';
import '../../services/payment_service.dart';
import '../planner/booking_confirmation_screen.dart';
import '../../theme/app_theme.dart';

class PaymentScreen extends StatefulWidget {
  final TripPlan trip;

  const PaymentScreen({super.key, required this.trip});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  String? selectedPayment = "UPI";

  bool isProcessing = false;

  /// Loaded from the signed-in account so Razorpay receives the real
  /// payer. Every payment used to be sent as "Batasari Traveller" /
  /// traveller@batasari.app, which meant receipts went nowhere and the
  /// Razorpay dashboard could not tell one customer from another.
  String? profilePhone;

  /// The fee-inclusive breakdown from the backend - base fare, service
  /// fee, total. Null while loading or if the preview call failed;
  /// either way the amount card falls back to the trip's raw estimate
  /// until a real quote arrives. This is a PREVIEW only - the amount
  /// actually charged always comes from create-order at Pay time.
  Map<String, dynamic>? quote;

  /// Bundles a Batasari Premium purchase onto this trip's payment.
  bool addMembership = false;

  /// The live membership price, fetched once purely to label the
  /// checkbox before it's ever checked - independent of `quote`,
  /// which only carries a non-zero `membership` value once the box
  /// is actually checked.
  num? membershipPrice;

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _loadQuote();
    _loadMembershipPrice();
  }

  Future<void> _loadMembershipPrice() async {
    final result = await _paymentService.fetchQuote(
      standalone: true,
      addMembership: true,
    );

    if (!mounted || result == null) {
      return;
    }

    setState(() => membershipPrice = result["membership"] as num?);
  }

  Future<void> _loadProfile() async {
    final row = await AuthService.profile();

    if (!mounted || row == null) {
      return;
    }

    final phone = row["phone"]?.toString();

    if (phone != null && phone.trim().isNotEmpty) {
      setState(() => profilePhone = phone.trim());
    }
  }

  Future<void> _loadQuote() async {
    final result = await _paymentService.fetchQuote(
      baseAmount: widget.trip.estimatedTotal,
      addMembership: addMembership,
    );

    if (!mounted || result == null) {
      return;
    }

    setState(() => quote = result);
  }

  void _toggleMembership(bool? value) {
    setState(() => addMembership = value ?? false);

    _loadQuote();
  }

  final PaymentService _paymentService = PaymentService();

  @override
  void dispose() {
    // Razorpay holds native event listeners that leak without this.
    _paymentService.dispose();
    super.dispose();
  }

  // ============================================================
  // FORMAT MONEY
  // ============================================================

  String formatMoney(double amount) {
    return "₹${amount.round()}";
  }

  // ============================================================
  // PAYMENT
  // ============================================================

  Future<void> processPayment() async {
    if (selectedPayment == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please select a payment method."),
          behavior: SnackBarBehavior.floating,
        ),
      );

      return;
    }

    // razorpay_flutter declares only android and ios - there is no
    // web implementation, so opening checkout here throws
    // MissingPluginException. Say so, rather than pretending.
    if (kIsWeb) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Payments are only available in the Android or iOS app. "
            "Card details cannot be taken in the browser.",
          ),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 5),
        ),
      );

      return;
    }

    // Browsing this far needs no account - fares, seats and the fare
    // breakdown are all open. This step is where one starts to mean
    // something: the booking has to belong to somebody, and bookings
    // rows are keyed by user_id.
    if (!await AuthGate.require(context, action: "pay for this trip")) {
      return;
    }

    if (!mounted) {
      return;
    }

    setState(() {
      isProcessing = true;
    });

    // Real Razorpay checkout. Confirmation only happens after the
    // backend verifies the signature - this used to be a 2 second
    // delay that confirmed every booking for free.
    await _paymentService.startPayment(
      context: context,
      baseAmount: widget.trip.estimatedTotal,
      addMembership: addMembership,
      // Recorded on the booking so support can read back what was
      // bought without asking the customer to describe their own trip.
      fromCity: widget.trip.fromCity,
      destination: widget.trip.destination,
      tripDate: widget.trip.departureDate.toIso8601String().substring(0, 10),
      travellers: widget.trip.travelers,
      name: AuthService.displayName,
      // Razorpay prefills its checkout from these and puts them on the
      // receipt, so a placeholder here is a real problem, not cosmetic.
      email: AuthService.email ?? "",
      phone: profilePhone ?? "",
      // Reconciles the preview with the authoritative numbers the
      // backend just priced, right before checkout opens.
      onQuote: (base, fee, membership, total) {
        if (!mounted) return;

        setState(() {
          quote = {
            ...?quote,
            "base": base,
            "fee": fee,
            "membership": membership,
            "total": total,
          };
        });
      },
      onVerified: (paymentId, bookingReference) {
        if (!mounted) return;

        setState(() {
          isProcessing = false;
        });

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            // The reference comes from the backend, which wrote the
            // booking row after verifying the signature. Null means
            // the payment succeeded but no row was written - the
            // confirmation still shows, because it did succeed.
            builder: (_) => BookingConfirmationScreen(
              trip: widget.trip,
              bookingReference: bookingReference,
            ),
          ),
        );
      },
      onFailed: (_) {
        if (!mounted) return;

        setState(() {
          isProcessing = false;
        });
      },
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),

      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,

        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF172033)),
          onPressed: () {
            Navigator.pop(context);
          },
        ),

        title: const Text(
          "Payment",
          style: TextStyle(
            color: Color(0xFF172033),
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),

        centerTitle: true,
      ),

      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),

        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),

            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),

              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  // ==================================================
                  // HEADER
                  // ==================================================
                  const Text(
                    "Secure payment",
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF172033),
                    ),
                  ),

                  const SizedBox(height: 7),

                  Text(
                    "Review your trip amount and choose a payment method.",
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade600,
                      height: 1.4,
                    ),
                  ),

                  const SizedBox(height: 24),

                  // ==================================================
                  // TRIP SUMMARY
                  // ==================================================
                  _buildTripSummary(trip),

                  const SizedBox(height: 20),

                  // ==================================================
                  // AMOUNT
                  // ==================================================
                  _buildAmountCard(trip),

                  const SizedBox(height: 14),

                  _buildMembershipCheckbox(),

                  const SizedBox(height: 25),

                  // ==================================================
                  // PAYMENT METHODS
                  // ==================================================
                  const Text(
                    "Choose payment method",
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF172033),
                    ),
                  ),

                  const SizedBox(height: 14),

                  _buildPaymentMethods(),

                  const SizedBox(height: 20),

                  // ==================================================
                  // SECURITY
                  // ==================================================
                  _buildSecurityCard(),

                  const SizedBox(height: 26),

                  // ==================================================
                  // PAY BUTTON
                  // ==================================================
                  SizedBox(
                    width: double.infinity,
                    height: 56,

                    child: ElevatedButton(
                      onPressed: isProcessing ? null : processPayment,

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
                          ? const Row(
                              mainAxisAlignment: MainAxisAlignment.center,

                              children: [
                                SizedBox(
                                  width: 20,
                                  height: 20,

                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                ),

                                SizedBox(width: 10),

                                Text(
                                  "Processing payment...",
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,

                              children: [
                                const Icon(Icons.lock_outline, size: 19),

                                const SizedBox(width: 9),

                                Text(
                                  "Pay ${formatMoney(quote != null ? (quote!["total"] as num).toDouble() : trip.estimatedTotal)}",
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),

                                const SizedBox(width: 8),

                                const Icon(Icons.arrow_forward, size: 20),
                              ],
                            ),
                    ),
                  ),

                  const SizedBox(height: 13),

                  Center(
                    child: Text(
                      "Payments are processed securely through Razorpay.",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // TRIP SUMMARY
  // ============================================================

  Widget _buildTripSummary(TripPlan trip) {
    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(20),

      decoration: BoxDecoration(
        color: Colors.white,

        borderRadius: BorderRadius.circular(20),

        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          const Text(
            "Trip summary",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: Color(0xFF172033),
            ),
          ),

          const SizedBox(height: 16),

          _summaryRow(Icons.my_location, "From", trip.fromCity),

          const SizedBox(height: 12),

          _summaryRow(Icons.location_on, "Destination", trip.destination),

          const SizedBox(height: 12),

          _summaryRow(
            Icons.people_outline,
            "Travelers",
            trip.travelers.toString(),
          ),

          const SizedBox(height: 12),

          _summaryRow(
            Icons.calendar_month_outlined,
            "Travel dates",
            "${_formatDate(trip.departureDate)} → "
                "${_formatDate(trip.returnDate)}",
          ),
        ],
      ),
    );
  }

  // ============================================================
  // AMOUNT CARD
  // ============================================================

  Widget _buildAmountCard(TripPlan trip) {
    final currentQuote = quote;

    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(22),

      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFEEF4FF), Colors.white],
        ),

        borderRadius: BorderRadius.circular(20),

        border: Border.all(color: const Color(0xFFDDE6FA)),
      ),

      child: currentQuote == null
          ? Column(
              children: [
                const Text(
                  "Estimated total",
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF64748B),
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  formatMoney(trip.estimatedTotal),
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF172033),
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  "Final provider prices may vary.",
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ],
            )
          : Column(
              children: [
                _amountRow("Trip fare", currentQuote["base"] as num),

                const SizedBox(height: 6),

                _amountRow(
                  "Service fee (${currentQuote["feePercent"]}%)",
                  currentQuote["fee"] as num,
                ),

                // Only present when ticking the box actually lowered
                // the rate, so it never claims a saving of zero.
                if (_feeSaving(currentQuote) != null) ...[
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      "Premium saves ${formatMoney(_feeSaving(currentQuote)!)} "
                      "on this booking's fee",
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF15803D),
                      ),
                    ),
                  ),
                ],

                if ((currentQuote["membership"] as num? ?? 0) > 0) ...[
                  const SizedBox(height: 6),
                  _amountRow(
                    currentQuote["membershipLabel"]?.toString() ??
                        "Batasari Premium",
                    currentQuote["membership"] as num,
                  ),
                ],

                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1, color: Color(0xFFDDE6FA)),
                ),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      "Total",
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF172033),
                      ),
                    ),

                    Text(
                      formatMoney((currentQuote["total"] as num).toDouble()),
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF172033),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _buildMembershipCheckbox() {
    final priceText = membershipPrice == null
        ? "..."
        : formatMoney(membershipPrice!.toDouble());

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: CheckboxListTile(
        value: addMembership,
        onChanged: _toggleMembership,
        controlAffinity: ListTileControlAffinity.leading,
        activeColor: AppTheme.primary,
        title: const Text(
          "Add Batasari Premium",
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          "$priceText this month - 10% booking fee instead of 12%, "
          "faster support, instant notifications.",
          style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
        ),
      ),
    );
  }

  /// How much ticking Premium took off this booking's service fee, or
  /// null when there is no comparison to draw.
  ///
  /// The server sends what the fee would have been at the non-member
  /// rate; the two percentages stay in pricing.js so the app never
  /// hardcodes a rate it could get wrong.
  double? _feeSaving(Map<String, dynamic> quote) {
    final standard = quote["feeWithoutMembership"] as num?;
    final charged = quote["fee"] as num?;

    if (standard == null || charged == null) {
      return null;
    }

    final saving = standard - charged;

    return saving > 0 ? saving.toDouble() : null;
  }

  Widget _amountRow(String label, num amount) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
        ),

        Text(
          formatMoney(amount.toDouble()),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: Color(0xFF172033),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // PAYMENT METHODS
  // ============================================================

  Widget _buildPaymentMethods() {
    return Container(
      width: double.infinity,

      decoration: BoxDecoration(
        color: Colors.white,

        borderRadius: BorderRadius.circular(20),

        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),

      // RadioGroup owns the selection for every _paymentOption
      // below; Radio.groupValue/onChanged were deprecated after
      // Flutter 3.32.
      child: RadioGroup<String>(
        groupValue: selectedPayment,

        onChanged: (newValue) {
          setState(() {
            selectedPayment = newValue;
          });
        },

        child: Column(
          children: [
            _paymentOption(
              value: "UPI",
              title: "UPI",
              subtitle: "Pay using any UPI app",
              icon: Icons.qr_code_2,
            ),

            _divider(),

            _paymentOption(
              value: "Google Pay",
              title: "Google Pay",
              subtitle: "Fast and secure payment",
              icon: Icons.account_balance_wallet_outlined,
            ),

            _divider(),

            _paymentOption(
              value: "PhonePe",
              title: "PhonePe",
              subtitle: "Pay through PhonePe",
              icon: Icons.phone_android_outlined,
            ),

            _divider(),

            _paymentOption(
              value: "Paytm",
              title: "Paytm",
              subtitle: "Pay through Paytm",
              icon: Icons.account_balance_wallet,
            ),

            _divider(),

            _paymentOption(
              value: "Credit Card",
              title: "Credit Card",
              subtitle: "Visa, Mastercard and more",
              icon: Icons.credit_card,
            ),

            _divider(),

            _paymentOption(
              value: "Debit Card",
              title: "Debit Card",
              subtitle: "Use your debit card",
              icon: Icons.credit_card_outlined,
            ),

            _divider(),

            _paymentOption(
              value: "Net Banking",
              title: "Net Banking",
              subtitle: "Pay through your bank",
              icon: Icons.account_balance,
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // PAYMENT OPTION
  // ============================================================

  Widget _paymentOption({
    required String value,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final selected = selectedPayment == value;

    return InkWell(
      onTap: () {
        setState(() {
          selectedPayment = value;
        });
      },

      borderRadius: BorderRadius.circular(18),

      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),

        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,

              decoration: BoxDecoration(
                color: selected
                    ? const Color(0xFFEFF6FF)
                    : const Color(0xFFF8FAFC),

                borderRadius: BorderRadius.circular(12),
              ),

              child: Icon(
                icon,
                color: selected
                    ? AppTheme.primary
                    : const Color(0xFF64748B),
              ),
            ),

            const SizedBox(width: 13),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF172033),
                    ),
                  ),

                  const SizedBox(height: 3),

                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),

            Radio<String>(value: value),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // SECURITY CARD
  // ============================================================

  Widget _buildSecurityCard() {
    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(17),

      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),

        borderRadius: BorderRadius.circular(16),

        border: Border.all(color: const Color(0xFFBBF7D0)),
      ),

      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          const Icon(Icons.lock_outline, color: Color(0xFF16A34A), size: 22),

          const SizedBox(width: 11),

          Expanded(
            child: Text(
              "Your payment details are handled securely. "
              "Batasari does not automatically book anything "
              "until you complete the payment step.",
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: Colors.grey.shade700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SUMMARY ROW
  // ============================================================

  Widget _summaryRow(IconData icon, String title, String value) {
    return Row(
      children: [
        Icon(icon, size: 19, color: const Color(0xFF64748B)),

        const SizedBox(width: 10),

        Text(
          title,
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey.shade600,
            fontWeight: FontWeight.w600,
          ),
        ),

        const SizedBox(width: 8),

        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: Color(0xFF172033),
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // DIVIDER
  // ============================================================

  Widget _divider() {
    return const Divider(height: 1, color: Color(0xFFF0F2F5));
  }

  // ============================================================
  // DATE FORMAT
  // ============================================================

  String _formatDate(DateTime date) {
    const months = [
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

    return "${date.day} ${months[date.month - 1]} ${date.year}";
  }
}
