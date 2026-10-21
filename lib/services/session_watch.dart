import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../routing/app_navigator.dart';
import '../screens/splash/splash_screen.dart';

/// A sign-in that ends on its own takes the person back to the start, with
/// a word on why: its renewal refused ("Refresh Token Not Found" - signed
/// out on another device, or away too long), or signed out in another tab.
///
/// Before, nothing listened: the app stayed on a Home where nothing loaded
/// - seen in the logs on 21 Oct 2026, nine requests refused at once when
/// one traveller opened the app. Signing out from the app itself goes back
/// to the start on its own and isn't touched here.
class SessionWatch {
  SessionWatch._();

  static bool _started = false;

  static void start() {
    if (_started) return;
    _started = true;

    Supabase.instance.client.auth.onAuthStateChange.listen((change) {
      if (change.event != AuthChangeEvent.signedOut) return;

      final byThisApp =
          change.signOutReason == SignOutReason.userInitiated &&
          !change.fromBroadcast;
      if (!byThisApp) _backToStart();
    }, onError: (Object e) => debugPrint("SessionWatch: $e"));
  }

  static void _backToStart() {
    final navigator = appNavigatorKey.currentState;
    if (navigator == null) return;

    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SplashScreen()),
      (_) => false,
    );

    ScaffoldMessenger.maybeOf(navigator.context)?.showSnackBar(
      const SnackBar(
        content: Text("You were signed out. Please sign in again."),
      ),
    );
  }
}
