import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:razorpay_flutter/razorpay_flutter.dart';

class PaymentService {
  final Razorpay _razorpay = Razorpay();

  BuildContext? _context;

  PaymentService() {
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);

    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);

    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
  }

  Future<void> startPayment({
    required BuildContext context,
    required double amount,
    required String name,
    required String email,
    required String phone,
  }) async {
    _context = context;

    try {
      // --------------------------------------------------
      // CREATE ORDER THROUGH YOUR TRIPCONNECT BACKEND
      // --------------------------------------------------

      final response = await http.post(
        Uri.parse("http://192.168.29.2:3000/api/payment/create-order"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"amount": amount}),
      );

      if (response.statusCode != 201) {
        throw Exception("Failed to create Razorpay order: ${response.body}");
      }

      final data = jsonDecode(response.body);

      if (data["success"] != true) {
        throw Exception(data["message"] ?? "Unable to create payment order.");
      }

      final String orderId = data["orderId"];
      final String keyId = data["keyId"];
      final int orderAmount = data["amount"];

      // --------------------------------------------------
      // RAZORPAY CHECKOUT
      // --------------------------------------------------

      final options = {
        "key": keyId,
        "amount": orderAmount,
        "currency": "INR",
        "order_id": orderId,
        "name": "TripConnect",
        "description": "TripConnect Booking",
        "prefill": {"name": name, "email": email, "contact": phone},
        "theme": {"color": "#000000"},
      };

      _razorpay.open(options);
    } catch (e) {
      _showMessage("Payment Error: ${e.toString()}");
    }
  }

  // --------------------------------------------------
  // PAYMENT SUCCESS
  // --------------------------------------------------

  void _handlePaymentSuccess(PaymentSuccessResponse response) {
    debugPrint("================================");
    debugPrint("RAZORPAY PAYMENT SUCCESS");
    debugPrint("Payment ID: ${response.paymentId}");
    debugPrint("Order ID: ${response.orderId}");
    debugPrint("Signature: ${response.signature}");
    debugPrint("================================");

    _showMessage("Payment successful!");

    // IMPORTANT:
    // Later we will send paymentId,
    // orderId and signature to your backend
    // for server-side verification.
  }

  // --------------------------------------------------
  // PAYMENT FAILURE
  // --------------------------------------------------

  void _handlePaymentError(PaymentFailureResponse response) {
    debugPrint("================================");
    debugPrint("RAZORPAY PAYMENT FAILED");
    debugPrint("Code: ${response.code}");
    debugPrint("Message: ${response.message}");
    debugPrint("================================");

    _showMessage("Payment failed. Please try again.");
  }

  // --------------------------------------------------
  // EXTERNAL WALLET
  // --------------------------------------------------

  void _handleExternalWallet(ExternalWalletResponse response) {
    debugPrint("External Wallet: ${response.walletName}");

    _showMessage("External wallet selected.");
  }

  // --------------------------------------------------
  // SHOW MESSAGE
  // --------------------------------------------------

  void _showMessage(String message) {
    if (_context == null) return;

    if (!_context!.mounted) return;

    ScaffoldMessenger.of(
      _context!,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  // --------------------------------------------------
  // DISPOSE
  // --------------------------------------------------

  void dispose() {
    _razorpay.clear();
  }
}
