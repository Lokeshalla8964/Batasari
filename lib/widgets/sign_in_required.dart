import 'package:flutter/material.dart';

import '../routing/app_routes.dart';
import 'glass/glass.dart';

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
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            // A glass card, the icon in a quiet rounded square.
            child: GlassSurface(
              radius: 28,
              soft: true,
              padding: const EdgeInsets.fromLTRB(22, 26, 22, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: context.glass.chip,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: context.glass.glassLine),
                    ),
                    child: Icon(
                      Icons.lock_outline,
                      size: 30,
                      color: context.glass.sky,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    reason,
                    textAlign: TextAlign.center,
                    style: GlassTheme.heading(
                      19,
                      weight: FontWeight.w800,
                      color: context.glass.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "It takes a minute - we send you a code by email or text, no password. "
                    "Your trips, squads and chats stay with your account.",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.glass.ink2, height: 1.45),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: GlassButton(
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
    );
  }
}
