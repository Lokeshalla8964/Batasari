import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'api_config.dart';

class PaymentService {
  final Razorpay _razorpay = Razorpay();

  BuildContext? _context;

  PaymentService() {
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);

    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);

    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
  }

  /// Called only after the backend has confirmed the signature.
  /// Never fires on an unverified payment.
  void Function(String paymentId)? _onVerified;

  void Function(String reason)? _onFailed;

  /// The Supabase session token proves who is paying, server-side -
  /// a raw user id would be spoofable (anyone could send someone
  /// else's id), but only the real signed-in user has a valid token
  /// for their own session. This is how the backend resolves the
  /// payer's membership tier without trusting anything the client
  /// asserts about itself.
  static String? get _accessToken =>
      Supabase.instance.client.auth.currentSession?.accessToken;

  /// Best-effort pre-checkout preview - never throws, returns null on
  /// any failure so a broken preview can't block reaching the Pay
  /// button. The number actually charged always comes from
  /// startPayment's create-order call, not this one.
  ///
  /// addMembership bundles a membership purchase onto a trip's
  /// payment; standalone means "membership only, no trip" (baseAmount
  /// is ignored server-side in that case).
  Future<Map<String, dynamic>?> fetchQuote({
    double baseAmount = 0,
    bool addMembership = false,
    bool standalone = false,
    String planId = "1m",
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse("${ApiConfig.baseUrl}/api/payment/quote"),
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({
              "baseAmount": baseAmount,
              "accessToken": _accessToken,
              "addMembership": addMembership,
              "standalone": standalone,
              "planId": planId,
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body);

      if (data["success"] != true) return null;

      return data as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> startPayment({
    required BuildContext context,
    required double baseAmount,
    required String name,
    required String email,
    required String phone,
    bool addMembership = false,
    bool standalone = false,
    String planId = "1m",
    String description = "Batasari Booking",
    void Function(String paymentId)? onVerified,
    void Function(String reason)? onFailed,
    void Function(num base, num fee, num membership, num total)? onQuote,
  }) async {
    _context = context;
    _onVerified = onVerified;
    _onFailed = onFailed;

    try {
      // --------------------------------------------------
      // CREATE ORDER THROUGH YOUR BATASARI BACKEND
      // --------------------------------------------------
      // The backend prices this, not the app - it resolves the
      // payer's tier itself from accessToken and adds Batasari's
      // service fee (and membership price, if requested). baseAmount
      // is only ever a starting point, never the amount actually
      // charged.

      final response = await http.post(
        Uri.parse("${ApiConfig.baseUrl}/api/payment/create-order"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "baseAmount": baseAmount,
          "accessToken": _accessToken,
          "addMembership": addMembership,
          "standalone": standalone,
          "planId": planId,
        }),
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

      onQuote?.call(
        (data["base"] as num?) ?? baseAmount,
        (data["fee"] as num?) ?? 0,
        (data["membership"] as num?) ?? 0,
        (data["total"] as num?) ?? baseAmount,
      );

      // --------------------------------------------------
      // RAZORPAY CHECKOUT
      // --------------------------------------------------

      final options = {
        "key": keyId,
        "amount": orderAmount,
        "currency": "INR",
        "order_id": orderId,
        "name": "Batasari",
        "description": description,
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

  Future<void> _handlePaymentSuccess(PaymentSuccessResponse response) async {
    debugPrint("================================");
    debugPrint("RAZORPAY PAYMENT SUCCESS (unverified)");
    debugPrint("Payment ID: ${response.paymentId}");
    debugPrint("Order ID: ${response.orderId}");
    debugPrint("================================");

    // This callback runs on the user's device, so on its own it
    // proves nothing - anyone could invoke it with made up values.
    // Only the backend can confirm the payment, by checking the
    // signature against the key secret.
    final verified = await _verifyPayment(
      orderId: response.orderId,
      paymentId: response.paymentId,
      signature: response.signature,
    );

    if (verified) {
      _showMessage("Payment successful.");

      // Only now is it safe to treat the booking as paid.
      _onVerified?.call(response.paymentId ?? "");
    } else {
      _showMessage(
        "We could not confirm this payment. "
        "If money was deducted it will be refunded.",
      );

      _onFailed?.call("Payment could not be verified.");
    }
  }

  /// Returns true only when the backend confirms the signature.
  Future<bool> _verifyPayment({
    required String? orderId,
    required String? paymentId,
    required String? signature,
  }) async {
    if (orderId == null || paymentId == null || signature == null) {
      debugPrint("VERIFY SKIPPED: Razorpay returned incomplete fields.");
      return false;
    }

    try {
      final response = await http.post(
        Uri.parse("${ApiConfig.baseUrl}/api/payment/verify"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "razorpay_order_id": orderId,
          "razorpay_payment_id": paymentId,
          "razorpay_signature": signature,
        }),
      );

      final data = jsonDecode(response.body);

      final verified = response.statusCode == 200 && data["verified"] == true;

      debugPrint(
        verified
            ? "PAYMENT VERIFIED BY BACKEND"
            : "PAYMENT REJECTED BY BACKEND: ${data["message"]}",
      );

      return verified;
    } catch (e) {
      // Network failure is not proof of payment - fail closed.
      debugPrint("PAYMENT VERIFICATION FAILED: $e");
      return false;
    }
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

    _onFailed?.call(response.message ?? "Payment failed.");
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
