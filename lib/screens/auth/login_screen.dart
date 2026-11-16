import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../../services/auth_service.dart';
import '../home/home_screen.dart';
import 'otp_screen.dart';
import 'user_details_screen.dart';
import '../../widgets/policy_links.dart';
import '../../widgets/web_layout.dart';
import '../../routing/app_routes.dart';
import '../../theme/look.dart';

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

/// The brand navy behind the sign-in photo.
const _brandNavy = Color(0xFF02204D);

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

  /// Phone sign-in texts the code through Twilio (Supabase Auth ->
  /// Phone). Each text costs money; email codes are free.
  ///
  /// Off (Lokesh, 14 Nov 2026): the Twilio account is a trial, which texts
  /// only numbers verified on it (error 21608), so real people never got
  /// their code. Upgrading Twilio (about ₹7 a text to India) or moving to
  /// MSG91 (DLT registration, about ₹5,900) costs more than email codes,
  /// which are free - so sign-in is email only until he decides otherwise.
  static const bool _phoneSignInEnabled = false;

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
  /// A password sign-in just failed: the main button offers the code
  /// instead (most accounts have no password).
  bool passwordFailed = false;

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
      final needsDetails = AuthService.needsDetails(row);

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

      final wrongPassword =
          e is AuthException &&
          e.message.toLowerCase().contains("invalid login credentials");

      setState(() {
        isLoading = false;
        error = AuthService.readableError(e);
        if (wrongPassword) {
          // The code goes to the email they just typed.
          emailController.text = emailText;
          passwordFailed = true;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final wide = WebLayout.isWide(context);

    final hero = Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          "assets/images/destinations/gandikota.jpg",
          fit: BoxFit.cover,
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, 0.55, 1],
              colors: [Color(0x3302204D), Color(0xB302204D), _brandNavy],
            ),
          ),
        ),
        SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(28, 0, 28, wide ? 0 : 36),
            // Shrinks to fit its share of the screen instead of running
            // past it: at Android 14's 200% text it ran 145 pixels over,
            // and a small phone with the keyboard open does the same
            // (every_screen_layout_test, 14 Nov 2026).
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: wide ? Alignment.centerLeft : Alignment.bottomLeft,
              child: Column(
                mainAxisSize: MainAxisSize.min,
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
                    padding: const EdgeInsets.all(11),
                    child: Image.asset(
                      "assets/brand/logo_white.png",
                      filterQuality: FilterQuality.high,
                    ),
                  ),

                  const SizedBox(height: 22),

                  Text(
                    "Batasari",
                    style: LookText.heading(40, color: Colors.white),
                  ),

                  const SizedBox(height: 8),

                  Text(
                    "Plan the trip, split the cost,\nand never travel alone.",
                    style: LookText.hint(
                      size: 17,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );

    final sheet = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 28, 24, 24 + bottomInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Sign in or sign up",
            style: LookText.heading(28, color: context.look.ink),
          ),

          const SizedBox(height: 8),

          Text(
            useEmail
                ? "We will email you a sign-in code. No password "
                      "to remember."
                : "We will text you a sign-in code. No password "
                      "to remember.",
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: context.look.soft,
            ),
          ),

          const SizedBox(height: 20),

          // ----------------------------------------------
          // EMAIL / PHONE TOGGLE
          // ----------------------------------------------
          // Hidden until an SMS provider is connected in Supabase Auth:
          // without one every phone code fails, and no account has ever
          // signed in by phone. Email codes go out through Resend.
          if (_phoneSignInEnabled)
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: context.look.raised,
                borderRadius: BorderRadius.circular(999),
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
                if (error != null || passwordFailed) {
                  setState(() {
                    error = null;
                    passwordFailed = false;
                  });
                }
              },
              onSubmitted: (_) => _sendCode(),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: context.look.ink,
              ),
              decoration: InputDecoration(
                hintText: "you@example.com",
                prefixIcon: Icon(
                  Icons.alternate_email,
                  size: 20,
                  color: context.look.faint,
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
                if (error != null || passwordFailed) {
                  setState(() {
                    error = null;
                    passwordFailed = false;
                  });
                }
              },
              onSubmitted: (_) => _sendCode(),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: context.look.ink,
              ),
              decoration: InputDecoration(
                counterText: "",
                hintText: "98765 43210",
                prefixIcon: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Align(
                    widthFactor: 1,
                    child: Text(
                      "+91",
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: context.look.ink,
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
                  ? SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: context.look.soft,
                      ),
                    )
                  : Text(
                      passwordFailed && useEmail
                          ? "Email me a code"
                          : "Continue",
                    ),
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
                color: context.look.soft,
              ),
            ),
          ),

          const SizedBox(height: 4),

          const PolicyLinks(),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: context.look.surface,

      // On a wide browser window the brand panel and the form sit side
      // by side, as a website's sign-in does; on a phone, stacked.
      body: WebLayout.isWide(context)
          ? Row(
              children: [
                Expanded(flex: 5, child: hero),
                Expanded(
                  flex: 6,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: sheet,
                    ),
                  ),
                ),
              ],
            )
          : ColoredBox(
              color: _brandNavy,
              child: Column(
                children: [
                  Expanded(flex: 5, child: hero),
                  Expanded(
                    flex: 6,
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: context.look.surface,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(32),
                        ),
                      ),
                      child: sheet,
                    ),
                  ),
                ],
              ),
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
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: selected ? context.look.navy : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? context.look.onNavy : context.look.soft,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: selected ? context.look.onNavy : context.look.ink,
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
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: context.look.wash,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 18, color: context.look.navy),
        ),

        const SizedBox(width: 14),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: context.look.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                body,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: context.look.soft,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
