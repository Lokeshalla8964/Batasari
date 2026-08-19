import 'package:flutter/material.dart';

import '../../models/trip_plan_model.dart';
import '../planner/booking_confirmation_screen.dart';

class PaymentScreen extends StatefulWidget {
  final TripPlan trip;

  const PaymentScreen({super.key, required this.trip});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  String? selectedPayment = "UPI";

  bool isProcessing = false;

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

    setState(() {
      isProcessing = true;
    });

    // ----------------------------------------------------------
    // DEMO PAYMENT
    // ----------------------------------------------------------
    //
    // This is currently a prototype/demo payment flow.
    // Later we can connect Razorpay, Stripe or another
    // supported payment gateway.
    //
    // ----------------------------------------------------------

    await Future.delayed(const Duration(seconds: 2));

    if (!mounted) {
      return;
    }

    setState(() {
      isProcessing = false;
    });

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => BookingConfirmationScreen(trip: widget.trip),
      ),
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
                        backgroundColor: const Color(0xFF2563EB),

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
                                  "Pay ${formatMoney(trip.estimatedTotal)}",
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
                      "This is currently a demo payment flow.",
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

      child: Column(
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
      ),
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
                    ? const Color(0xFF2563EB)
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

            Radio<String>(
              value: value,
              groupValue: selectedPayment,
              onChanged: (newValue) {
                setState(() {
                  selectedPayment = newValue;
                });
              },
            ),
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
              "TripConnect does not automatically book anything "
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
