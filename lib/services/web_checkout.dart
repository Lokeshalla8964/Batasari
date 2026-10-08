/// Razorpay's browser checkout, for the web build of the app.
///
/// The Android and iOS app use razorpay_flutter, which has no web
/// implementation - so on the web, payment used to be switched off
/// entirely. Razorpay's own checkout.js (loaded when the Premium
/// checkout opens) takes the card or UPI details in Razorpay's window,
/// so Batasari never sees them; this file just opens it and reports
/// back.
///
/// On other platforms the stub is used and nothing here is called.
library;

export 'web_checkout_stub.dart'
    if (dart.library.js_interop) 'web_checkout_web.dart';

/// What happened in the checkout window.
class WebCheckoutResult {
  /// Set when Razorpay reports the payment complete. Still unverified -
  /// the backend checks the signature before anything is granted.
  final String? paymentId;
  final String? orderId;
  final String? signature;

  /// Razorpay's reason, when the payment failed.
  final String? failure;

  /// Closed without paying.
  final bool dismissed;

  const WebCheckoutResult({
    this.paymentId,
    this.orderId,
    this.signature,
    this.failure,
    this.dismissed = false,
  });

  bool get succeeded => paymentId != null;
}
