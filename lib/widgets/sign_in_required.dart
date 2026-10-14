import 'package:flutter/material.dart';

import '../routing/app_routes.dart';
import '../theme/look.dart';

/// Shown instead of a create screen to someone who isn't signed in.
///
/// On the website anyone can look around without an account, but
/// posting needs one. The create screens used to let a visitor fill in
/// the whole form and then fail with "Could not post your trip" - the
/// app had silently skipped sending it, with no account to post as.
/// Now they're told first.
class SignInRequired extends StatelessWidget {
  const SignInRequired({super.key, required this.title, required this.reason});

  /// The screen's title, e.g. "Post a trip".
  final String title;

  /// What signing in lets them do, e.g. "Sign in to post your trip".
  final String reason;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.look.canvas,
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline, size: 52, color: context.look.navy),
                const SizedBox(height: 16),
                Text(
                  reason,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: context.look.ink,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  "It takes a minute - we send you a code by email or text, no password. "
                  "Your trips, squads and chats stay with your account.",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.look.soft, height: 1.45),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: () =>
                        Navigator.pushNamed(context, AppRoutes.login),
                    child: const Text("Sign in or sign up"),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text("Not now"),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
