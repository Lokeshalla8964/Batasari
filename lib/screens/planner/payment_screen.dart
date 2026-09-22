import 'package:flutter/material.dart';

import '../../models/trip_plan_model.dart';
import '../planner/booking_confirmation_screen.dart';
import '../../theme/app_theme.dart';

class PaymentScreen extends StatefulWidget {
  final TripPlan trip;

  const PaymentScreen({super.key, required this.trip});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  String selectedPayment = "UPI";
  bool isProcessing = false;

  String formatAmount(double amount) {
    return amount.round().toString();
  }

  Future<void> processPayment() async {
    setState(() {
      isProcessing = true;
    });

    // Demo payment processing.
    // Later this can be replaced with Razorpay/Stripe/etc.
    await Future.delayed(const Duration(seconds: 2));

    if (!mounted) return;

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
          icon: const Icon(Icons.arrow_back),
          color: const Color(0xFF172033),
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
            constraints: const BoxConstraints(maxWidth: 900),

            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),

              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  const Text(
                    "Complete your payment",
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF172033),
                    ),
                  ),

                  const SizedBox(height: 7),

                  Text(
                    "Choose a payment method to continue.",
                    style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
                  ),

                  const SizedBox(height: 24),

                  // =================================================
                  // TRIP SUMMARY
                  // =================================================
                  Container(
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
                          "Trip Summary",
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF172033),
                          ),
                        ),

                        const SizedBox(height: 18),

                        _summaryRow(
                          Icons.location_on_outlined,
                          "Destination",
                          trip.destination,
                        ),

                        const SizedBox(height: 14),

                        _summaryRow(
                          Icons.people_outline,
                          "Travelers",
                          trip.travelers.toString(),
                        ),

                        const SizedBox(height: 14),

                        _summaryRow(
                          Icons.directions_bus_outlined,
                          "Transport",
                          trip.transport,
                        ),

                        const SizedBox(height: 14),

                        _summaryRow(
                          Icons.hotel_outlined,
                          "Stay",
                          trip.hotel.isEmpty ? "Not selected" : trip.hotel,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // =================================================
                  // PAYMENT AMOUNT
                  // =================================================
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),

                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),

                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,

                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                          ),

                          child: const Icon(
                            Icons.account_balance_wallet_outlined,
                            color: AppTheme.primary,
                          ),
                        ),

                        const SizedBox(width: 14),

                        const Expanded(
                          child: Text(
                            "Amount to pay",
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF334155),
                            ),
                          ),
                        ),

                        Text(
                          "₹${formatAmount(trip.estimatedTotal)}",
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 28),

                  // =================================================
                  // PAYMENT METHODS
                  // =================================================
                  const Text(
                    "Choose Payment Method",
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF172033),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // RadioGroup owns the selection for the options
                  // below; Radio.groupValue/onChanged were
                  // deprecated after Flutter 3.32.
                  RadioGroup<String>(
                    groupValue: selectedPayment,
                    onChanged: (newValue) {
                      if (newValue == null) return;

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

                        const SizedBox(height: 10),

                        _paymentOption(
                          value: "Google Pay",
                          title: "Google Pay",
                          subtitle: "Pay securely using Google Pay",
                          icon: Icons.account_balance_wallet_outlined,
                        ),

                        const SizedBox(height: 10),

                        _paymentOption(
                          value: "PhonePe",
                          title: "PhonePe",
                          subtitle: "Pay securely using PhonePe",
                          icon: Icons.phone_android,
                        ),

                        const SizedBox(height: 10),

                        _paymentOption(
                          value: "Paytm",
                          title: "Paytm",
                          subtitle: "Pay securely using Paytm",
                          icon: Icons.payment,
                        ),

                        const SizedBox(height: 10),

                        _paymentOption(
                          value: "Credit Card",
                          title: "Credit Card",
                          subtitle: "Visa, Mastercard and other cards",
                          icon: Icons.credit_card,
                        ),

                        const SizedBox(height: 10),

                        _paymentOption(
                          value: "Debit Card",
                          title: "Debit Card",
                          subtitle: "Pay using your debit card",
                          icon: Icons.credit_card_outlined,
                        ),

                        const SizedBox(height: 10),

                        _paymentOption(
                          value: "Net Banking",
                          title: "Net Banking",
                          subtitle: "Pay using your bank account",
                          icon: Icons.account_balance,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // =================================================
                  // SECURITY NOTICE
                  // =================================================
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),

                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                    ),

                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,

                      children: [
                        const Icon(
                          Icons.lock_outline,
                          color: Colors.green,
                          size: 22,
                        ),

                        const SizedBox(width: 11),

                        Expanded(
                          child: Text(
                            "Your payment information is securely "
                            "processed. Selected method: $selectedPayment",
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 26),

                  // =================================================
                  // PAY BUTTON
                  // =================================================
                  SizedBox(
                    width: double.infinity,
                    height: 56,

                    child: ElevatedButton(
                      onPressed: isProcessing ? null : processPayment,

                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: const Color(0xFF93C5FD),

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
                                  width: 21,
                                  height: 21,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                ),

                                SizedBox(width: 12),

                                Text(
                                  "Processing Payment...",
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
                                  "Pay ₹${formatAmount(trip.estimatedTotal)}",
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

                  const SizedBox(height: 14),

                  Center(
                    child: Text(
                      "This is currently a demo payment flow.",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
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

  // ===============================================================
  // SUMMARY ROW
  // ===============================================================

  Widget _summaryRow(IconData icon, String title, String value) {
    return Row(
      children: [
        Icon(icon, size: 20, color: const Color(0xFF64748B)),

        const SizedBox(width: 12),

        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF64748B),
            ),
          ),
        ),

        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: Color(0xFF172033),
            ),
          ),
        ),
      ],
    );
  }

  // ===============================================================
  // PAYMENT OPTION
  // ===============================================================

  Widget _paymentOption({
    required String value,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final bool selected = selectedPayment == value;

    return GestureDetector(
      onTap: () {
        setState(() {
          selectedPayment = value;
        });
      },

      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),

        padding: const EdgeInsets.all(15),

        decoration: BoxDecoration(
          color: selected ? const Color(0xFFEFF6FF) : Colors.white,

          borderRadius: BorderRadius.circular(16),

          border: Border.all(
            color: selected ? AppTheme.primary : const Color(0xFFE5E7EB),

            width: selected ? 1.5 : 1,
          ),
        ),

        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,

              decoration: BoxDecoration(
                color: selected
                    ? const Color(0xFFDBEAFE)
                    : const Color(0xFFF1F5F9),

                borderRadius: BorderRadius.circular(12),
              ),

              child: Icon(icon, color: AppTheme.primary, size: 21),
            ),

            const SizedBox(width: 13),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF172033),
                    ),
                  ),

                  const SizedBox(height: 3),

                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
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
}
