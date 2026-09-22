import 'package:flutter/material.dart';

import '../screens/auth/login_screen.dart';
import '../theme/app_theme.dart';
import 'auth_service.dart';

/// Asks for an account at the point where one is actually needed.
///
/// The app used to ask at the door: onboarding ended at LoginScreen
/// and there was no way past it. On a phone that is merely pushy - the
/// person has already installed the app, so they will probably sign
/// up. On the web it loses the visit. Someone arriving from a search
/// result for "Hyderabad to Tirupati bus" has no relationship with
/// Batasari yet, and a sign-in form is not an answer to the question
/// they came with.
///
/// So browsing is open: fares, routes, destinations, who else is
/// travelling. An account is required only where it means something -
/// paying, holding a booking, joining a group, messaging someone.
/// That is the difference between a wall and a gate.
///
/// WHAT THIS DOES NOT DO YET
/// -------------------------
/// It does not bring you back. Signing in ends at Home, because
/// otp_screen replaces the whole navigation stack on success - which
/// is right for someone who opened the app to sign in, and wrong for
/// someone who was halfway through checkout. Until the auth flow can
/// return a result to its caller, the sheet says so plainly rather
/// than dropping the person on Home with no explanation.
class AuthGate {
  const AuthGate._();

  /// True when the caller may proceed.
  ///
  /// [action] completes the sentence "Sign in to ..." - so pass
  /// "pay for this trip", not "Payment".
  static Future<bool> require(
    BuildContext context, {
    required String action,
  }) async {
    if (AuthService.isSignedIn) {
      return true;
    }

    final wantsToSignIn = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  "Sign in to $action",
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.ink,
                  ),
                ),

                const SizedBox(height: 10),

                const Text(
                  "Browsing needs no account. This step does, so the "
                  "booking has somewhere to live and you can find it "
                  "again.",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: AppTheme.muted),
                ),

                const SizedBox(height: 6),

                // Said here because it is about to happen. Better than
                // letting someone discover it by losing their place.
                const Text(
                  "You'll come back to the home screen once you're in.",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: AppTheme.muted),
                ),

                const SizedBox(height: 20),

                ElevatedButton(
                  onPressed: () => Navigator.pop(sheetContext, true),
                  child: const Text("Sign in"),
                ),

                const SizedBox(height: 8),

                TextButton(
                  onPressed: () => Navigator.pop(sheetContext, false),
                  child: const Text("Keep looking"),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (wantsToSignIn != true || !context.mounted) {
      return false;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );

    // Only true if they came back without completing it - a successful
    // sign-in never returns here, it replaces the stack.
    return AuthService.isSignedIn;
  }
}
