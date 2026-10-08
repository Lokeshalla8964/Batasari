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

const _checkoutJs = "https://checkout.razorpay.com/v1/checkout.js";

/// Razorpay's checkout.js, loading or loaded. It used to sit in
/// web/index.html, where every visit waited for it before the page could
/// show anything - for a window only someone buying Premium opens.
Future<bool>? _script;

/// Starts loading checkout.js - the Premium checkout calls this as it
/// opens, so the window is ready by the time Pay is tapped.
void preloadWebCheckout() {
  _loadScript();
}

Future<bool> _loadScript() {
  if (globalContext.has("Razorpay")) return Future.value(true);

  return _script ??= () {
    final loaded = Completer<bool>();
    final document = globalContext["document"] as JSObject;
    final script = document.callMethod<JSObject>(
      "createElement".toJS,
      "script".toJS,
    );

    script["src"] = _checkoutJs.toJS;
    script["async"] = true.toJS;
    script["onload"] = ((JSAny? _) {
      if (!loaded.isCompleted) loaded.complete(true);
    }).toJS;
    script["onerror"] = ((JSAny? _) {
      if (!loaded.isCompleted) loaded.complete(false);
    }).toJS;

    (document["head"] as JSObject).callMethod<JSAny?>(
      "appendChild".toJS,
      script,
    );

    return loaded.future
        .timeout(const Duration(seconds: 20), onTimeout: () => false)
        .then((ok) {
          // Tried again on the next tap.
          if (!ok) _script = null;
          return ok;
        });
  }();
}

String? _str(JSObject? o, String key) {
  final v = o?[key];
  return v.isA<JSString>() ? (v as JSString).toDart : null;
}

/// Opens Razorpay's checkout window and completes when the payment
/// succeeds, fails, or the window is closed.
Future<WebCheckoutResult> openWebCheckout(Map<String, Object?> options) async {
  final done = Completer<WebCheckoutResult>();

  // A failure is not the end: Razorpay keeps its window open so the
  // person can try another way, and a later success must still count.
  // So a failure is only remembered, and reported if they then close.
  String? lastFailure;

  void finish(WebCheckoutResult r) {
    if (!done.isCompleted) done.complete(r);
  }

  if (!await _loadScript()) {
    return const WebCheckoutResult(
      failure: "The payment window could not load. Check your connection.",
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
