import 'web_checkout.dart';

/// Not on the web: nothing to load.
void preloadWebCheckout() {}

/// Not on the web: the app uses razorpay_flutter instead.
Future<WebCheckoutResult> openWebCheckout(Map<String, Object?> options) {
  throw UnsupportedError("Web checkout is only available on the web.");
}
