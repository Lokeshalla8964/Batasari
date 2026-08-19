import 'package:flutter/material.dart';
import '../location_access_screen.dart';

class OtpScreen extends StatefulWidget {
  final String phoneNumber;

  const OtpScreen({super.key, required this.phoneNumber});

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final TextEditingController otpController = TextEditingController();

  bool isLoading = false;

  // ============================================================
  // DEVELOPMENT OTP
  // ============================================================

  // Development-only fake OTP.
  // Real OTP will be connected later.
  static const String testOtp = "123456";

  // ============================================================
  // VERIFY OTP
  // ============================================================

  void verifyOtp() {
    final otp = otpController.text.trim();

    // Empty OTP
    if (otp.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Please enter the OTP")));
      return;
    }

    // Invalid length
    if (otp.length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter the 6-digit OTP")),
      );
      return;
    }

    setState(() {
      isLoading = true;
    });

    // ==========================================================
    // FAKE OTP VERIFICATION
    // ==========================================================

    Future.delayed(const Duration(milliseconds: 500), () {
      if (!mounted) return;

      if (otp == testOtp) {
        // ======================================================
        // OTP SUCCESS
        // ======================================================

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const LocationAccessScreen()),
        );
      } else {
        // ======================================================
        // OTP FAILED
        // ======================================================

        setState(() {
          isLoading = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Invalid OTP. For testing, use 123456."),
          ),
        );
      }
    });
  }

  // ============================================================
  // DISPOSE
  // ============================================================

  @override
  void dispose() {
    otpController.dispose();
    super.dispose();
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,

      // ========================================================
      // APP BAR
      // ========================================================
      appBar: AppBar(
        title: const Text("Verify OTP"),
        centerTitle: true,
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
      ),

      // ========================================================
      // RESPONSIVE BODY
      // ========================================================
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(24),

              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),

                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // ==================================================
                      // TOP SPACING
                      // ==================================================
                      const SizedBox(height: 30),

                      // ==================================================
                      // OTP ICON
                      // ==================================================
                      const Icon(Icons.sms, size: 80, color: Color(0xFF1976D2)),

                      const SizedBox(height: 20),

                      // ==================================================
                      // TITLE
                      // ==================================================
                      const Text(
                        "OTP Verification",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 10),

                      // ==================================================
                      // PHONE NUMBER
                      // ==================================================
                      Text(
                        "Enter the 6-digit OTP for\n${widget.phoneNumber}",
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 15,
                          color: Colors.black87,
                        ),
                      ),

                      const SizedBox(height: 30),

                      // ==================================================
                      // DEVELOPMENT OTP MESSAGE
                      // ==================================================
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),

                        decoration: BoxDecoration(
                          color: Colors.blue.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                        ),

                        child: const Text(
                          "Development mode\nTest OTP: 123456",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Colors.black87,
                          ),
                        ),
                      ),

                      const SizedBox(height: 25),

                      // ==================================================
                      // OTP INPUT
                      // ==================================================
                      TextField(
                        controller: otpController,
                        keyboardType: TextInputType.number,
                        maxLength: 6,

                        decoration: InputDecoration(
                          hintText: "Enter OTP",
                          prefixIcon: const Icon(Icons.lock_outline),

                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),

                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: Colors.grey.shade400),
                          ),

                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: Color(0xFF1976D2),
                              width: 1.5,
                            ),
                          ),

                          counterText: "",
                        ),
                      ),

                      const SizedBox(height: 20),

                      // ==================================================
                      // VERIFY BUTTON
                      // ==================================================
                      SizedBox(
                        width: double.infinity,
                        height: 55,

                        child: ElevatedButton(
                          onPressed: isLoading ? null : verifyOtp,

                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1976D2),
                            foregroundColor: Colors.white,

                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),

                          child: isLoading
                              ? const SizedBox(
                                  height: 24,
                                  width: 24,

                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  "Verify OTP",
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),

                      const SizedBox(height: 20),

                      // ==================================================
                      // RESEND OTP
                      // ==================================================
                      TextButton(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                "OTP resend will be connected later.",
                              ),
                            ),
                          );
                        },

                        child: const Text(
                          "Resend OTP",
                          style: TextStyle(fontSize: 15),
                        ),
                      ),

                      // ==================================================
                      // BOTTOM FLEXIBLE SPACE
                      // ==================================================
                      const Spacer(),

                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
