import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'user_details_screen.dart';

class OtpScreen extends StatefulWidget {
  final String phoneNumber;

  const OtpScreen({super.key, required this.phoneNumber});

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  static const int _resendSeconds = 30;

  final TextEditingController otpController = TextEditingController();

  Timer? _resendTimer;
  int _secondsLeft = _resendSeconds;

  String? errorText;

  @override
  void initState() {
    super.initState();
    _startResendTimer();
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    otpController.dispose();
    super.dispose();
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() => _secondsLeft = _resendSeconds);

    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsLeft <= 1) {
        timer.cancel();
      }
      setState(() => _secondsLeft = _secondsLeft > 0 ? _secondsLeft - 1 : 0);
    });
  }

  void _verify() {
    final otp = otpController.text.trim();

    if (otp.length != 6) {
      setState(() => errorText = "Enter the 6-digit OTP");
      return;
    }

    setState(() => errorText = null);

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => UserDetailsScreen(phoneNumber: widget.phoneNumber),
      ),
    );
  }

  void _resend() {
    _startResendTimer();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("OTP sent again to ${widget.phoneNumber}")),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Verify OTP"), centerTitle: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(height: 30),

            const Icon(Icons.sms, size: 80, color: Color(0xFF1976D2)),

            const SizedBox(height: 20),

            const Text(
              "OTP Verification",
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 10),

            Text(
              "Enter the 6-digit OTP sent to ${widget.phoneNumber}.",
              textAlign: TextAlign.center,
            ),

            const SizedBox(height: 6),

            Text(
              "Demo build — any 6 digits will do.",
              style: TextStyle(color: Theme.of(context).hintColor),
            ),

            const SizedBox(height: 34),

            TextField(
              controller: otpController,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(fontSize: 22, letterSpacing: 8),
              onSubmitted: (_) => _verify(),
              decoration: InputDecoration(
                hintText: "------",
                counterText: "",
                errorText: errorText,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),

            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: _verify,
                child: const Text("Verify OTP"),
              ),
            ),

            const SizedBox(height: 20),

            TextButton(
              onPressed: _secondsLeft == 0 ? _resend : null,
              child: Text(
                _secondsLeft == 0
                    ? "Resend OTP"
                    : "Resend OTP in ${_secondsLeft}s",
              ),
            ),
          ],
        ),
      ),
    );
  }
}
