import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../home/home_screen.dart';
import 'user_details_screen.dart';
import '../../routing/app_routes.dart';

/// Verifies a code sent by email or SMS.
///
/// The old version compared against a hardcoded `testOtp = "123456"`,
/// so anyone typing six ones got in as nobody. Verification now happens
/// on Supabase's servers, and a real session comes back.
///
/// Exactly one of [email] / [phone] is set - which one decides every
/// piece of copy on this screen and which AuthService methods get
/// called, but the flow itself (send, wait, verify, resend) is
/// identical either way, so there is one screen, not two.
class OtpScreen extends StatefulWidget {
  final String? email;
  final String? phone;

  const OtpScreen.email({super.key, required String this.email}) : phone = null;

  const OtpScreen.phone({super.key, required String this.phone}) : email = null;

  bool get isPhone => phone != null;

  /// What was sent to - shown to the user and passed to AuthService.
  String get destination => isPhone ? phone! : email!;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final TextEditingController codeController = TextEditingController();

  bool isLoading = false;

  bool isResending = false;

  String? error;

  /// Seconds until "Resend" becomes available. Supabase rate-limits
  /// sends, so offering resend immediately would just produce errors.
  int cooldown = 45;

  Timer? timer;

  @override
  void initState() {
    super.initState();
    _startCooldown();
  }

  @override
  void dispose() {
    timer?.cancel();
    codeController.dispose();
    super.dispose();
  }

  void _startCooldown() {
    timer?.cancel();

    setState(() => cooldown = 45);

    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }

      if (cooldown <= 1) {
        t.cancel();
        setState(() => cooldown = 0);
      } else {
        setState(() => cooldown--);
      }
    });
  }

  // ============================================================
  // VERIFY
  // ============================================================

  Future<void> _verify() async {
    final code = codeController.text.trim();

    if (code.length < 4) {
      setState(
        () => error = widget.isPhone
            ? "Enter the code from your SMS"
            : "Enter the code from your email",
      );
      return;
    }

    setState(() {
      isLoading = true;
      error = null;
    });

    try {
      if (widget.isPhone) {
        await AuthService.verifyPhoneCode(phone: widget.phone!, code: code);
      } else {
        await AuthService.verifyCode(email: widget.email!, code: code);
      }

      // A first-time account has no name yet, so ask for it before
      // dropping them on Home - otherwise the app greets them by the
      // part of their email before the "@" forever. Returning users
      // skip straight through.
      final row = await AuthService.profile();
      final storedName = row?["full_name"];
      final needsDetails = storedName is! String || storedName.trim().isEmpty;

      if (!mounted) {
        return;
      }

      // Whole stack replaced: back from Home must not return to a
      // login screen for someone who is already signed in.
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          settings: RouteSettings(
            name: needsDetails ? AppRoutes.loginDetails : AppRoutes.home,
          ),
          builder: (_) => needsDetails
              ? const UserDetailsScreen()
              : const HomeScreen(justLoggedIn: true),
        ),
        (route) => false,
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

  Future<void> _resend() async {
    // Guards against rapid taps firing several signInWithOtp calls
    // straight into Supabase's rate limiter, which then rejects the
    // user's next legitimate attempt.
    if (isResending) {
      return;
    }

    setState(() {
      error = null;
      isResending = true;
    });

    try {
      if (widget.isPhone) {
        await AuthService.sendPhoneCode(widget.phone!);
      } else {
        await AuthService.sendCode(widget.email!);
      }

      if (!mounted) {
        return;
      }

      setState(() => isResending = false);

      _startCooldown();

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("New code sent")));
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        isResending = false;
        error = AuthService.readableError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,

      appBar: AppBar(backgroundColor: Colors.white, elevation: 0),

      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          8,
          24,
          24 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(17),
              ),
              child: Icon(
                widget.isPhone
                    ? Icons.sms_outlined
                    : Icons.mark_email_unread_outlined,
                color: AppTheme.primary,
                size: 27,
              ),
            ),

            const SizedBox(height: 20),

            Text(
              widget.isPhone ? "Check your phone" : "Check your email",
              style: const TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w800,
                color: AppTheme.ink,
                letterSpacing: -0.3,
              ),
            ),

            const SizedBox(height: 8),

            RichText(
              text: TextSpan(
                style: const TextStyle(
                  fontFamily: "Inter",
                  fontSize: 13.5,
                  height: 1.5,
                  color: AppTheme.muted,
                ),
                children: [
                  const TextSpan(text: "We sent a code to "),
                  TextSpan(
                    text: widget.destination,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                    ),
                  ),
                  const TextSpan(text: ". It expires in an hour."),
                ],
              ),
            ),

            const SizedBox(height: 26),

            TextField(
              controller: codeController,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              autofocus: true,
              enabled: !isLoading,
              maxLength: 10,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: 8,
                color: AppTheme.ink,
              ),
              onChanged: (value) {
                if (error != null) {
                  setState(() => error = null);
                }

                // No auto-submit on a fixed length: the code length is
                // a server setting and can change without the app
                // knowing. Verify is an explicit tap.
              },
              decoration: InputDecoration(
                counterText: "",
                hintText: "Code",
                hintStyle: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 8,
                  color: Colors.grey.shade300,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 20),
                errorText: error,
                errorMaxLines: 2,
                errorStyle: const TextStyle(fontSize: 12.5),
              ),
            ),

            const SizedBox(height: 18),

            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: isLoading ? null : _verify,
                child: isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text("Verify and continue"),
              ),
            ),

            const SizedBox(height: 18),

            Center(
              child: cooldown > 0
                  ? Text(
                      "Resend code in ${cooldown}s",
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.muted,
                      ),
                    )
                  : TextButton(
                      onPressed: _resend,
                      child: const Text("Send a new code"),
                    ),
            ),

            const SizedBox(height: 8),

            if (!widget.isPhone)
              Center(
                child: Text(
                  "Not in your inbox? Check spam.",
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
