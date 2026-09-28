import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../home/home_screen.dart';
import '../../routing/app_routes.dart';

/// Asks a brand-new account for the details the rest of the app needs.
///
/// This file existed but was empty, and nothing imported it - so a new
/// user went straight from the OTP screen to Home with an empty
/// profile row. Every screen then fell back to the part of their email
/// before the "@", which is why the app greeted people as
/// "lokeshalla8964" and showed a one-letter avatar.
///
/// Only the name is required; city and phone are genuinely optional and
/// can be filled in later from Edit Profile. Phone is worth asking for
/// here because the payment screen pre-fills Razorpay with it.
class UserDetailsScreen extends StatefulWidget {
  const UserDetailsScreen({super.key});

  @override
  State<UserDetailsScreen> createState() => _UserDetailsScreenState();
}

class _UserDetailsScreenState extends State<UserDetailsScreen> {
  final TextEditingController nameController = TextEditingController();
  final TextEditingController cityController = TextEditingController();
  final TextEditingController phoneController = TextEditingController();

  bool isSaving = false;
  String? error;

  @override
  void dispose() {
    nameController.dispose();
    cityController.dispose();
    phoneController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = nameController.text.trim();

    if (name.isEmpty) {
      setState(() => error = "Please enter your name.");
      return;
    }

    setState(() {
      isSaving = true;
      error = null;
    });

    final ok = await AuthService.updateProfile(
      displayName: name,
      homeCity: cityController.text.trim(),
      phone: phoneController.text.trim(),
    );

    if (!mounted) {
      return;
    }

    if (!ok) {
      setState(() {
        isSaving = false;
        error = "Could not save your details. Please try again.";
      });

      return;
    }

    _goHome();
  }

  void _goHome() {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: AppRoutes.home),
        builder: (_) => const HomeScreen(justLoggedIn: true),
      ),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,

      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 28),

          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Almost there",
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
              ),

              const SizedBox(height: 8),

              Text(
                "Tell us what to call you. You can change any of this "
                "later from your profile.",
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.5,
                  color: Colors.grey.shade600,
                ),
              ),

              const SizedBox(height: 28),

              _field(
                controller: nameController,
                label: "Full name",
                icon: Icons.person_outline,
                textCapitalization: TextCapitalization.words,
                autofocus: true,
              ),

              const SizedBox(height: 14),

              _field(
                controller: cityController,
                label: "Home city (optional)",
                icon: Icons.location_city_outlined,
                textCapitalization: TextCapitalization.words,
              ),

              const SizedBox(height: 14),

              _field(
                controller: phoneController,
                label: "Phone (optional)",
                icon: Icons.phone_outlined,
                keyboardType: TextInputType.phone,
              ),

              if (error != null) ...[
                const SizedBox(height: 14),

                Text(
                  error!,
                  style: const TextStyle(color: Colors.red, fontSize: 13),
                ),
              ],

              const SizedBox(height: 28),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: isSaving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          "Continue",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
              ),

              const SizedBox(height: 10),

              Center(
                child: TextButton(
                  onPressed: isSaving ? null : _goHome,
                  child: const Text("Skip for now"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextCapitalization textCapitalization = TextCapitalization.none,
    TextInputType? keyboardType,
    bool autofocus = false,
  }) {
    return TextField(
      controller: controller,
      textCapitalization: textCapitalization,
      keyboardType: keyboardType,
      autofocus: autofocus,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: const Color(0xFFF7F8FC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
      ),
    );
  }
}
