import 'package:flutter/material.dart';

import '../routing/app_routes.dart';
import '../theme/look.dart';
import 'look_page.dart';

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
      appBar: LookBar(title: title),
      // Scrolls, and stays above the phone's navigation buttons: on a
      // small phone with big text "Not now" ran under them and the
      // column 7 pixels past the screen (every_screen_layout_test,
      // 14 Nov 2026). Still centred when it fits.
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (box.maxHeight - 64).clamp(0.0, double.infinity),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // The lock in a soft circle, the reason in the serif.
                      Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          color: context.look.wash,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.lock_outline,
                          size: 38,
                          color: context.look.navy,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        reason,
                        textAlign: TextAlign.center,
                        style: LookText.heading(26, color: context.look.ink),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        "It takes a minute - we send a code to your email, no password. "
                        "Your trips, squads and chats stay with your account.",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14.5,
                          color: context.look.soft,
                          height: 1.5,
                        ),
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
          ),
        ),
      ),
    );
  }
}
