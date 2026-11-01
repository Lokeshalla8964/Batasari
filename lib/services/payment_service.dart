import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'api_config.dart';
import 'web_checkout.dart';

class PaymentService {
  final Razorpay _razorpay = Razorpay();

  BuildContext? _context;

  PaymentService() {
    // The website's payment window, loading while the plan is chosen. The
    // website pays through it alone: razorpay_flutter has no web side, and
    // listening to it there threw "MissingPluginException ... resync" as
    // the Premium page opened (found checking every screen, 21 Oct 2026).
    if (kIsWeb) {
      preloadWebCheckout();
      return;
    }

    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);

    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);

    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
  }

  /// Called only after the backend has confirmed the signature.
  /// Never fires on an unverified payment.
  /// Called once the backend has confirmed the signature. The
  /// reference is the server-generated booking id, or null when the
  /// payer was signed out or the booking write failed - the payment
  /// still succeeded either way.
  void Function(String paymentId, String? bookingReference)? _onVerified;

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
    // Descriptive only - recorded on the booking so support can read
    // back what was bought. Never used to price anything.
    String? fromCity,
    String? destination,
    String? tripDate,
    int? travellers,
    required BuildContext context,
    required double baseAmount,
    required String name,
    required String email,
    required String phone,
    bool addMembership = false,
    bool standalone = false,
    String planId = "1m",
    String description = "Batasari Booking",
    void Function(String paymentId, String? bookingReference)? onVerified,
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
          "fromCity": fromCity,
          "destination": destination,
          "tripDate": tripDate,
          "travellers": travellers,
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

      await _openCheckout(
        keyId: keyId,
        orderId: orderId,
        amount: orderAmount,
        description: description,
        name: name,
        email: email,
        phone: phone,
      );
    } catch (e) {
      final reason = e.toString().replaceFirst("Exception: ", "");

      _showMessage("Couldn't start the payment: $reason");

      // Without this the Pay button stayed on its spinner for good.
      _onFailed?.call(reason);
    }
  }

  /// A private package from a tour operator (v17). The server prices it
  /// from the packages table and splits the payment to the operator
  /// through Razorpay Route (backend/packages.js); the app says only
  /// which package, how many people and the day they start. Verified
  /// exactly like any other payment, and the booking is filed by the
  /// server when it is.
  Future<void> startPackagePayment({
    required BuildContext context,
    required String packageId,
    required int travellers,
    required String travelDate,
    required String title,
    required String name,
    required String email,
    required String phone,
    void Function(String paymentId, String? bookingReference)? onVerified,
    void Function(String reason)? onFailed,
  }) async {
    _context = context;
    _onVerified = onVerified;
    _onFailed = onFailed;

    try {
      final response = await http
          .post(
            Uri.parse("${ApiConfig.baseUrl}/api/packages/create-order"),
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({
              "accessToken": _accessToken,
              "packageId": packageId,
              "travellers": travellers,
              "travelDate": travelDate,
            }),
          )
          .timeout(const Duration(seconds: 20));

      Map<String, dynamic>? data;

      try {
        data = jsonDecode(response.body) as Map<String, dynamic>;
      } catch (_) {
        data = null;
      }

      if (response.statusCode != 201 || data == null || data["success"] != true) {
        throw Exception(
          data?["message"] ?? "We couldn't reach Batasari. Please try again.",
        );
      }

      await _openCheckout(
        keyId: data["keyId"] as String,
        orderId: data["orderId"] as String,
        amount: (data["amount"] as num).toInt(),
        description: title,
        name: name,
        email: email,
        phone: phone,
      );
    } catch (e) {
      final reason = e.toString().replaceFirst("Exception: ", "");

      _showMessage("Couldn't start the payment: $reason");
      _onFailed?.call(reason);
    }
  }

  // --------------------------------------------------
  // RAZORPAY CHECKOUT
  // --------------------------------------------------

  Future<void> _openCheckout({
    required String keyId,
    required String orderId,
    required int amount,
    required String description,
    required String name,
    required String email,
    required String phone,
  }) async {
    final options = {
      "key": keyId,
      "amount": amount,
      "currency": "INR",
      "order_id": orderId,
      "name": "Batasari",
      "description": description,
      "prefill": {"name": name, "email": email, "contact": phone},
      "theme": {"color": "#000000"},
    };

    if (kIsWeb) {
      await _openOnWeb(options);
    } else {
      _razorpay.open(options);
    }
  }

  /// The web build: Razorpay's browser checkout, reported back through
  /// the same success and failure paths as the mobile SDK - so the
  /// backend verifies a web payment exactly like any other.
  Future<void> _openOnWeb(Map<String, Object?> options) async {
    final result = await openWebCheckout(options);

    if (result.succeeded) {
      await _handlePaymentSuccess(
        PaymentSuccessResponse(
          result.paymentId,
          result.orderId,
          result.signature,
          null,
        ),
      );
    } else if (result.dismissed) {
      _onFailed?.call("Payment cancelled.");
    } else {
      _showMessage("Payment failed: ${result.failure}");
      _onFailed?.call(result.failure ?? "Payment failed.");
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
    final result = await _verifyPayment(
      orderId: response.orderId,
      paymentId: response.paymentId,
      signature: response.signature,
    );

    if (result.verified) {
      _showMessage("Payment successful.");

      // Only now is it safe to treat the booking as paid.
      _onVerified?.call(response.paymentId ?? "", result.reference);
    } else {
      _showMessage(
        "We could not confirm this payment. "
        "If money was deducted it will be refunded.",
      );

      _onFailed?.call("Payment could not be verified.");
    }
  }

  /// Confirms the signature with the backend and returns the booking
  /// reference it recorded.
  ///
  /// A null reference with verified true is a real state, not an
  /// error: the payment went through but no booking row was written
  /// (signed-out payer, or the insert failed). The caller must still
  /// treat the payment as successful - telling someone their payment
  /// failed after it succeeded invites a second charge.
  Future<({bool verified, String? reference})> _verifyPayment({
    required String? orderId,
    required String? paymentId,
    required String? signature,
  }) async {
    if (orderId == null || paymentId == null || signature == null) {
      debugPrint("VERIFY SKIPPED: Razorpay returned incomplete fields.");
      return (verified: false, reference: null);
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

      return (
        verified: verified,
        reference: verified ? data["bookingReference"] as String? : null,
      );
    } catch (e) {
      // Network failure is not proof of payment - fail closed.
      debugPrint("PAYMENT VERIFICATION FAILED: $e");
      return (verified: false, reference: null);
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

    final reason = _reasonFrom(response.message);

    _showMessage(
      reason == null
          ? "Payment failed. Please try again."
          : "Payment failed: $reason",
    );

    _onFailed?.call(reason ?? "Payment failed.");
  }

  /// Razorpay's own explanation, when it gave one. Its message is often
  /// JSON - {"error": {"description": "..."}} - and a plain "Payment
  /// failed" hid reasons like a cancelled UPI request or a declined
  /// card, leaving nobody able to tell what went wrong.
  static String? _reasonFrom(String? message) {
    if (message == null || message.trim().isEmpty) return null;

    try {
      final data = jsonDecode(message);

      if (data is Map) {
        final error = data["error"];

        if (error is Map) {
          final description = error["description"]?.toString();
          final reason = error["reason"]?.toString();

          if (description != null && description.isNotEmpty) {
            return description;
          }

          if (reason != null && reason.isNotEmpty) {
            return reason.replaceAll("_", " ");
          }
        }
      }
    } catch (_) {
      // Not JSON - use it as it is.
    }

    return message.trim();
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
