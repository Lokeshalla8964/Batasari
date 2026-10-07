import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../routing/app_routes.dart';
import '../screens/premium/premium_checkout_screen.dart';
import 'auth_service.dart';
import 'launch_service.dart';

/// Where Premium is paid for.
///
/// On the website: the checkout screen, as always. From the Android app,
/// for now: the website, in the phone's browser - Lokesh's choice while
/// the app goes through Google Play's review; paying inside the app
/// comes back after it is published. Premium is shown in the app as
/// before; only the pay step moves.
///
/// The link carries ?pay=premium, and the website opens Premium as soon
/// as the visitor is signed in (asking them to sign in first if needed).
abstract final class PremiumLink {
  static const String url = "https://app.batasariapp.com/?pay=premium";

  static bool _pending = false;

  /// True when this website visit came from the app's Premium button
  /// and Premium hasn't been opened yet.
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

  /// Every "Premium" button: the checkout screen on the website, the
  /// website itself from the Android app.
  static Future<void> open(BuildContext context) async {
    if (kIsWeb) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const PremiumCheckoutScreen()),
      );
      return;
    }

    await LaunchService.openLink(url);
  }
}
