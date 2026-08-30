import 'package:flutter/material.dart';
import 'package:batasari/routing/route_names.dart';
import 'package:batasari/screens/payment/payment_success_screen.dart';

class PaymentMethodScreen extends StatefulWidget {
  final double amount;
  final String fromCity;
  final String destination;
  final DateTime departureDate;
  final DateTime returnDate;
  final int totalPassengers;
  final String transport;
  final String stay;

  const PaymentMethodScreen({
    super.key,
    required this.amount,
    required this.fromCity,
    required this.destination,
    required this.departureDate,
    required this.returnDate,
    required this.totalPassengers,
    required this.transport,
    required this.stay,
  });

  @override
  State<PaymentMethodScreen> createState() => _PaymentMethodScreenState();
}

class _PaymentMethodScreenState extends State<PaymentMethodScreen> {
  String selectedMethod = "Google Pay";

  final List<Map<String, dynamic>> paymentMethods = [
    {
      "title": "Google Pay",
      "subtitle": "Pay using Google Pay",
      "icon": Icons.account_balance_wallet,
    },
    {
      "title": "PhonePe",
      "subtitle": "Pay using PhonePe",
      "icon": Icons.phone_android,
    },
    {"title": "Paytm", "subtitle": "Pay using Paytm", "icon": Icons.payment},
    {
      "title": "Credit / Debit Card",
      "subtitle": "Visa, Mastercard, RuPay",
      "icon": Icons.credit_card,
    },
    {
      "title": "Net Banking",
      "subtitle": "All major banks",
      "icon": Icons.account_balance,
    },
    {
      "title": "Wallet",
      "subtitle": "Amazon Pay, Mobikwik etc.",
      "icon": Icons.wallet,
    },
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Payment Method"), centerTitle: true),

      body: ListView(
        padding: const EdgeInsets.all(20),

        children: [
          Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),

            child: Padding(
              padding: const EdgeInsets.all(20),

              child: Column(
                children: [
                  const Icon(Icons.lock, color: Colors.green, size: 45),

                  const SizedBox(height: 10),

                  const Text(
                    "Secure Payment",
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 15),

                  Text(
                    "Amount to Pay",
                    style: TextStyle(color: Colors.grey.shade700),
                  ),

                  const SizedBox(height: 10),

                  Text(
                    "₹${widget.amount.toStringAsFixed(0)}",
                    style: const TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.bold,
                      color: Colors.green,
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 25),

          const Text(
            "Choose Payment Method",
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 15),

          // The selection is owned by RadioGroup now. Each tile
          // only declares its own value; groupValue/onChanged on
          // RadioListTile were deprecated after Flutter 3.32.
          RadioGroup<String>(
            groupValue: selectedMethod,

            onChanged: (value) {
              if (value == null) return;

              setState(() {
                selectedMethod = value;
              });
            },

            child: Column(
              children: paymentMethods.map((method) {
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),

                  child: RadioListTile<String>(
                    value: method["title"],

                    secondary: Icon(method["icon"]),

                    title: Text(method["title"]),

                    subtitle: Text(method["subtitle"]),
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 100),
        ],
      ),

      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            height: 55,
            width: double.infinity,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.lock),
              label: Text(
                "Pay ₹${widget.amount.toStringAsFixed(0)}",
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: () async {
                showDialog(
                  context: context,
                  barrierDismissible: false,
                  builder: (context) {
                    return const AlertDialog(
                      content: Row(
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(width: 20),
                          Expanded(child: Text("Processing Payment...")),
                        ],
                      ),
                    );
                  },
                );

                await Future.delayed(const Duration(seconds: 2));

                // Guard the same context we are about to use.
                // `mounted` checks the State, which the analyzer
                // treats as unrelated to this build() context.
                if (!context.mounted) return;

                Navigator.pop(context);

                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    settings: const RouteSettings(name: kPaymentRouteName),
                    builder: (_) => PaymentSuccessScreen(
                      amount: widget.amount,
                      paymentMethod: selectedMethod,
                      fromCity: widget.fromCity,
                      destination: widget.destination,
                      departureDate: widget.departureDate,
                      returnDate: widget.returnDate,
                      totalPassengers: widget.totalPassengers,
                    ),
                  ),
                );
                /*
               Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => PaymentSuccessScreen(
                    amount: widget.amount,
                    paymentMethod: selectedMethod,
                  ),
                ),
              );
              */
              },
            ),
          ),
        ),
      ),
    );
  }
}
