import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../home/home_screen.dart';
import 'otp_screen.dart';
import 'user_details_screen.dart';
import '../../widgets/policy_links.dart';
import '../../routing/app_routes.dart';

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
  final TextEditingController phoneController = TextEditingController();

  final FocusNode emailFocus = FocusNode();
  final FocusNode phoneFocus = FocusNode();

  /// Which input is showing. Phone sign-in also needs an SMS provider
  /// configured on the Supabase project - see AuthService.sendPhoneCode
  /// - so this stays a real toggle rather than replacing email outright,
  /// in case that is not set up yet.
  bool useEmail = true;

  bool isLoading = false;

  String? error;

  @override
  void dispose() {
    emailController.dispose();
    phoneController.dispose();
    emailFocus.dispose();
    phoneFocus.dispose();
    super.dispose();
  }

  bool _looksLikeEmail(String value) {
    // Deliberately loose. Strict email regexes reject valid addresses,
    // and the real check is whether the code arrives.
    return RegExp(r"^[^@\s]+@[^@\s]+\.[^@\s]+$").hasMatch(value);
  }

  /// A plain 10-digit Indian mobile number, e.g. "9876543210" or
  /// "+91 98765 43210" typed with spaces - anything that reduces to
  /// 10 digits after stripping a leading 0 or +91.
  bool _looksLikePhone(String value) {
    final digits = value.replaceAll(RegExp(r"[^\d]"), "");
    final local = digits.length > 10
        ? digits.substring(digits.length - 10)
        : digits;

    return local.length == 10 && RegExp(r"^[6-9]").hasMatch(local);
  }

  /// E.164, which is what Supabase's phone auth requires.
  String _toE164(String value) {
    final digits = value.replaceAll(RegExp(r"[^\d]"), "");
    final local = digits.length > 10
        ? digits.substring(digits.length - 10)
        : digits;

    return "+91$local";
  }

  void _switchTo(bool email) {
    if (useEmail == email) return;

    setState(() {
      useEmail = email;
      error = null;
    });
  }

  Future<void> _sendCode() async {
    if (useEmail) {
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

        if (!mounted) return;

        setState(() => isLoading = false);

        await Navigator.push(
          context,
          MaterialPageRoute(
            settings: const RouteSettings(name: AppRoutes.loginCode),
            builder: (_) => OtpScreen.email(email: email),
          ),
        );
      } catch (e) {
        if (!mounted) return;

        setState(() {
          isLoading = false;
          error = AuthService.readableError(e);
        });
      }

      return;
    }

    final rawPhone = phoneController.text.trim();

    if (rawPhone.isEmpty) {
      setState(() => error = "Enter your phone number");
      return;
    }

    if (!_looksLikePhone(rawPhone)) {
      setState(() => error = "Enter a valid 10-digit mobile number");
      return;
    }

    final phone = _toE164(rawPhone);

    setState(() {
      isLoading = true;
      error = null;
    });

    try {
      await AuthService.sendPhoneCode(phone);

      if (!mounted) {
        return;
      }

      setState(() => isLoading = false);

      await Navigator.push(
        context,
        MaterialPageRoute(
          settings: const RouteSettings(name: AppRoutes.loginCode),
          builder: (_) => OtpScreen.phone(phone: phone),
        ),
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

  /// Email and password, for the few accounts that have one - such as
  /// the account Razorpay's reviewers are given. Everyone else uses a
  /// code, which is why this is a small link and not a tab.
  Future<void> _passwordSignIn() async {
    final email = TextEditingController(text: emailController.text.trim());
    final password = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Sign in with password"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(labelText: "Email"),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: password,
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              decoration: const InputDecoration(labelText: "Password"),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Sign in"),
          ),
        ],
      ),
    );

    final emailText = email.text.trim();
    final passwordText = password.text;

    email.dispose();
    password.dispose();

    if (ok != true || !mounted) return;

    if (!_looksLikeEmail(emailText) || passwordText.isEmpty) {
      setState(() => error = "Enter your email and password");
      return;
    }

    setState(() {
      isLoading = true;
      error = null;
    });

    try {
      await AuthService.signInWithPassword(
        email: emailText,
        password: passwordText,
      );

      final row = await AuthService.profile();
      final storedName = row?["full_name"];
      final needsDetails = storedName is! String || storedName.trim().isEmpty;

      if (!mounted) return;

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
      if (!mounted) return;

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

                  Text(
                    useEmail
                        ? "We will email you a sign-in code. No password "
                              "to remember."
                        : "We will text you a sign-in code. No password "
                              "to remember.",
                    style: const TextStyle(
                      fontSize: 13.5,
                      height: 1.5,
                      color: AppTheme.muted,
                    ),
                  ),

                  const SizedBox(height: 18),

                  // ----------------------------------------------
                  // EMAIL / PHONE TOGGLE
                  // ----------------------------------------------
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _modeTab(
                            "Email",
                            Icons.alternate_email,
                            selected: useEmail,
                            onTap: () => _switchTo(true),
                          ),
                        ),
                        Expanded(
                          child: _modeTab(
                            "Phone",
                            Icons.sms_outlined,
                            selected: !useEmail,
                            onTap: () => _switchTo(false),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  if (useEmail)
                    TextField(
                      key: const ValueKey("email-field"),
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
                    )
                  else
                    TextField(
                      key: const ValueKey("phone-field"),
                      controller: phoneController,
                      focusNode: phoneFocus,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.done,
                      enabled: !isLoading,
                      maxLength: 10,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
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
                        counterText: "",
                        hintText: "98765 43210",
                        prefixIcon: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: Align(
                            widthFactor: 1,
                            child: Text(
                              "+91",
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.ink,
                              ),
                            ),
                          ),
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
                  if (useEmail)
                    Center(
                      child: TextButton(
                        onPressed: isLoading ? null : _passwordSignIn,
                        child: const Text("Have a password? Sign in"),
                      ),
                    ),

                  const SizedBox(height: 8),

                  _point(
                    Icons.shield_outlined,
                    "Safety tools are free, always",
                    "Emergency contacts, a one-tap call to 112 and the "
                        "nearest hospitals - for everyone, paid or not.",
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

                  const SizedBox(height: 4),

                  const PolicyLinks(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _modeTab(
    String label,
    IconData icon, {
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 6,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? AppTheme.primary : Colors.grey.shade500,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected ? AppTheme.ink : Colors.grey.shade500,
              ),
            ),
          ],
        ),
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
