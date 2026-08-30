import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import 'otp_screen.dart';

/// Sign in.
///
/// The old version accepted any 10-digit number, waited 500ms and moved
/// on - nobody had an identity. This sends a real code to a real email
/// through Supabase, and the code is verified server-side.
///
/// Sign-up and sign-in are one path: an unrecognised email simply gets
/// an account. Asking someone to pick between two buttons that behave
/// identically is a decision the app can make for them.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController emailController = TextEditingController();

  final FocusNode emailFocus = FocusNode();

  bool isLoading = false;

  String? error;

  @override
  void dispose() {
    emailController.dispose();
    emailFocus.dispose();
    super.dispose();
  }

  bool _looksLikeEmail(String value) {
    // Deliberately loose. Strict email regexes reject valid addresses,
    // and the real check is whether the code arrives.
    return RegExp(r"^[^@\s]+@[^@\s]+\.[^@\s]+$").hasMatch(value);
  }

  Future<void> _sendCode() async {
    final email = emailController.text.trim();

    if (email.isEmpty) {
      setState(() => error = "Enter your email address");
      return;
    }

    if (!_looksLikeEmail(email)) {
      setState(() => error = "That does not look like an email address");
      return;
    }

    setState(() {
      isLoading = true;
      error = null;
    });

    try {
      await AuthService.sendCode(email);

      if (!mounted) {
        return;
      }

      setState(() => isLoading = false);

      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => OtpScreen(email: email)),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        isLoading = false;
        error = AuthService.readableError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Scaffold(
      backgroundColor: Colors.white,

      body: Column(
        children: [
          // ------------------------------------------------------
          // HERO
          // ------------------------------------------------------
          Expanded(
            flex: 5,
            child: Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF1D4ED8), Color(0xFF0B1F4B)],
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 0, 28, 0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(17),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.22),
                          ),
                        ),
                        child: const Icon(
                          Icons.explore_outlined,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),

                      const SizedBox(height: 22),

                      const Text(
                        "Batasari",
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: -0.6,
                        ),
                      ),

                      const SizedBox(height: 10),

                      Text(
                        "Plan the trip, split the cost,\nand never travel alone.",
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.5,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withValues(alpha: 0.72),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // ------------------------------------------------------
          // SHEET
          // ------------------------------------------------------
          Expanded(
            flex: 6,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(24, 28, 24, 24 + bottomInset),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Sign in or sign up",
                    style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                      letterSpacing: -0.3,
                    ),
                  ),

                  const SizedBox(height: 7),

                  const Text(
                    "We will email you a sign-in code. No password to "
                    "remember.",
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.5,
                      color: AppTheme.muted,
                    ),
                  ),

                  const SizedBox(height: 22),

                  TextField(
                    controller: emailController,
                    focusNode: emailFocus,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.done,
                    autocorrect: false,
                    enabled: !isLoading,
                    onChanged: (_) {
                      if (error != null) {
                        setState(() => error = null);
                      }
                    },
                    onSubmitted: (_) => _sendCode(),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.ink,
                    ),
                    decoration: InputDecoration(
                      hintText: "you@example.com",
                      prefixIcon: const Icon(
                        Icons.alternate_email,
                        size: 20,
                        color: Color(0xFF9CA3AF),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 17,
                      ),
                      errorText: error,
                      errorMaxLines: 2,
                    ),
                  ),

                  const SizedBox(height: 18),

                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      onPressed: isLoading ? null : _sendCode,
                      child: isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text("Continue"),
                    ),
                  ),

                  const SizedBox(height: 22),

                  // ----------------------------------------------
                  // WHAT THEY GET
                  // ----------------------------------------------
                  _point(
                    Icons.shield_outlined,
                    "Safety alerts are free, always",
                    "Cancelled buses and closed roads reach every user "
                        "instantly, paid or not.",
                  ),

                  const SizedBox(height: 14),

                  _point(
                    Icons.groups_outlined,
                    "Find people going your way",
                    "Share the cab, split the stay, halve the cost.",
                  ),

                  const SizedBox(height: 26),

                  Center(
                    child: Text(
                      "By continuing you agree to our Terms and "
                      "Privacy Policy.",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.5,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _point(IconData icon, String title, String body) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: const BoxDecoration(
            color: Color(0xFFEFF6FF),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 17, color: AppTheme.primary),
        ),

        const SizedBox(width: 12),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                body,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.45,
                  color: AppTheme.muted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
