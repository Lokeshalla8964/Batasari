import 'package:flutter/material.dart';

class TermsConditionsScreen extends StatelessWidget {
  const TermsConditionsScreen({super.key});

  Widget buildSection(String title, String content) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Text(content, style: const TextStyle(fontSize: 15, height: 1.5)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        title: const Text("Terms & Conditions"),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            buildSection(
              "Acceptance of Terms",
              "By creating an account or using TripConnect, you agree to these Terms & Conditions. If you do not agree, please discontinue using the app.",
            ),

            buildSection(
              "User Accounts",
              "You are responsible for maintaining the confidentiality of your account credentials and for all activities that occur under your account.",
            ),

            buildSection(
              "Travel Connections",
              "TripConnect helps travelers connect with each other. Users are responsible for their own decisions when meeting or traveling with others.",
            ),

            buildSection(
              "Bookings & Payments",
              "Bookings made through TripConnect or partner services are subject to the respective provider's terms. TripConnect may receive a commission from partner bookings at no extra cost to the user.",
            ),

            buildSection(
              "Safety",
              "Users should exercise caution when interacting with other travelers. TripConnect provides safety features but cannot guarantee the actions of third parties.",
            ),

            buildSection(
              "Prohibited Activities",
              "Users must not engage in fraud, harassment, abuse, illegal activities, impersonation, or misuse of the platform.",
            ),

            buildSection(
              "Account Suspension",
              "TripConnect reserves the right to suspend or terminate accounts that violate these Terms & Conditions or applicable laws.",
            ),

            buildSection(
              "Limitation of Liability",
              "TripConnect is not liable for losses, damages, travel disruptions, or disputes arising from the use of the platform or third-party services.",
            ),

            buildSection(
              "Changes to Terms",
              "We may update these Terms & Conditions from time to time. Continued use of the app after updates means you accept the revised terms.",
            ),

            buildSection(
              "Contact Us",
              "If you have any questions regarding these Terms & Conditions, please contact the TripConnect support team through the Help & Support section.",
            ),

            const SizedBox(height: 20),

            const Text(
              "Last Updated: July 2026",
              style: TextStyle(color: Colors.grey, fontWeight: FontWeight.w500),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
