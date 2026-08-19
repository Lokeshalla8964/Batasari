import 'package:flutter/material.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  Widget buildSection(String title, String content) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      elevation: 2,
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
      appBar: AppBar(title: const Text("Privacy Policy"), centerTitle: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            buildSection(
              "Introduction",
              "Welcome to TripConnect. Your privacy is important to us. This Privacy Policy explains how we collect, use, store, and protect your information while you use our services.",
            ),

            buildSection(
              "Information We Collect",
              "We may collect your name, email address, phone number, profile picture, travel preferences, trip details, and other information you choose to share.",
            ),

            buildSection(
              "Location Information",
              "With your permission, TripConnect may access your location to help you discover nearby travelers, improve trip planning, and enable safety features such as live location sharing.",
            ),

            buildSection(
              "How We Use Your Information",
              "Your information is used to provide our services, personalize your travel experience, improve app performance, enhance security, and connect you with compatible travelers.",
            ),

            buildSection(
              "Data Security",
              "We use industry-standard security measures to help protect your personal information. However, no online service can guarantee complete security.",
            ),

            buildSection(
              "Information Sharing",
              "TripConnect does not sell your personal information. We only share information when necessary to provide services, comply with legal requirements, or with your permission.",
            ),

            buildSection(
              "Your Rights",
              "You can update your profile, manage your privacy settings, request account deletion, or contact us regarding your personal data at any time.",
            ),

            buildSection(
              "Changes to this Policy",
              "We may update this Privacy Policy from time to time. Any significant changes will be communicated through the app.",
            ),

            buildSection(
              "Contact Us",
              "If you have any questions about this Privacy Policy, you can contact the TripConnect support team through the Help & Support section.",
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
