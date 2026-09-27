import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'web_checkout.dart';

@JS("Razorpay")
extension type _Razorpay._(JSObject _) implements JSObject {
  external _Razorpay(JSObject options);

  external void open();

  external void on(String event, JSFunction handler);
}

String? _str(JSObject? o, String key) {
  final v = o?[key];
  return v.isA<JSString>() ? (v as JSString).toDart : null;
}

/// Opens Razorpay's checkout window and completes when the payment
/// succeeds, fails, or the window is closed.
Future<WebCheckoutResult> openWebCheckout(Map<String, Object?> options) {
  final done = Completer<WebCheckoutResult>();

  // A failure is not the end: Razorpay keeps its window open so the
  // person can try another way, and a later success must still count.
  // So a failure is only remembered, and reported if they then close.
  String? lastFailure;

  void finish(WebCheckoutResult r) {
    if (!done.isCompleted) done.complete(r);
  }

  if (!globalContext.has("Razorpay")) {
    return Future.value(
      const WebCheckoutResult(
        failure: "The payment window could not load. Check your connection.",
      ),
    );
  }

  final opts = options.jsify() as JSObject;

  opts["handler"] = ((JSObject response) {
    finish(
      WebCheckoutResult(
        paymentId: _str(response, "razorpay_payment_id"),
        orderId: _str(response, "razorpay_order_id"),
        signature: _str(response, "razorpay_signature"),
      ),
    );
  }).toJS;

  final modal = JSObject();
  modal["ondismiss"] = (() {
    finish(
      lastFailure == null
          ? const WebCheckoutResult(dismissed: true)
          : WebCheckoutResult(failure: lastFailure),
    );
  }).toJS;
  opts["modal"] = modal;

  final checkout = _Razorpay(opts);

  checkout.on(
    "payment.failed",
    ((JSObject response) {
      final error = response["error"];
      final reason = error.isA<JSObject>()
          ? _str(error as JSObject, "description")
          : null;

      lastFailure = reason ?? "Payment failed.";
    }).toJS,
  );

  checkout.open();

  return done.future;
}
