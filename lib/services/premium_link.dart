import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../routing/app_routes.dart';
import '../screens/premium/premium_checkout_screen.dart';
import 'auth_service.dart';

/// Where Premium is paid for: only on the website.
///
/// The Android app sells nothing digital. Google Play requires its own
/// billing for digital purchases inside an Android app, and a button or
/// link that sends people to pay somewhere else counts as well. So in
/// the app Premium is described but has no pay button, and Premium
/// bought on the website works in the app as always. (Lokesh's choice,
/// 7 Oct 2026: safest through Play's review; adding Google's
/// alternative billing for India later would bring paying back.)
///
/// A website visit opened with ?pay=premium goes straight to Premium
/// once the visitor is signed in.
abstract final class PremiumLink {
  /// True where Premium can be bought - the website, not the app.
  static bool get canBuyHere => kIsWeb;

  static bool _pending = false;

  /// True when this website visit was opened to pay and Premium hasn't
  /// been shown yet.
  static bool get isPending => _pending;

  /// Website only, before the first frame: was this visit opened to pay?
  static void capture() {
    if (kIsWeb && Uri.base.queryParameters["pay"] == "premium") {
      _pending = true;
    }
  }

  /// Home calls this once it is on screen. Signed out: sign in first -
  /// Home comes back afterwards and Premium opens then.
  static Future<void> resume(BuildContext context) async {
    if (!_pending) return;

    if (!AuthService.isSignedIn) {
      await Navigator.pushNamed(context, AppRoutes.login);
      return;
    }

    _pending = false;

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PremiumCheckoutScreen()),
    );
  }

  /// The website's Premium buttons: the checkout screen. Never reached
  /// in the app, where those buttons aren't shown.
  static Future<void> open(BuildContext context) async {
    if (!canBuyHere) return;

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PremiumCheckoutScreen()),
    );
  }
}
