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
              "By creating an account or using Batasari, you agree to these Terms & Conditions. If you do not agree, please discontinue using the app.",
            ),

            buildSection(
              "User Accounts",
              "You are responsible for maintaining the confidentiality of your account credentials and for all activities that occur under your account.",
            ),

            buildSection(
              "Travel Connections",
              "Batasari helps travellers connect with each other. Users are responsible for their own decisions when meeting or travelling with others.",
            ),

            buildSection(
              "Bookings & Payments",
              "Bookings made through Batasari or partner services are subject to the respective provider's terms. Batasari may receive a commission from partner bookings at no extra cost to the user.",
            ),

            // Kept word for word with batasariapp.com/terms.html, which
            // the payment provider reviews. Prices: backend/pricing.js.
            buildSection(
              "Batasari Premium",
              "Premium is an optional paid membership, bought in the app for 1 month (₹29, or a founding price of ₹9 for early members while it lasts) or 3 months (₹78 - ₹87 less 10% - or a founding price of ₹24 - ₹27 less 10% - while it lasts). The price is shown before you pay and is charged once through Razorpay; it does not renew automatically. Premium starts when the payment is confirmed and lasts until the same date one or three months later, with 2 further days to renew before the account returns to the free plan.",
            ),

            buildSection(
              "Refunds & Cancellation",
              "If you buy Premium and haven't used any Premium benefit, you can ask for a full refund within 24 hours of paying. After that, or once a benefit has been used, the fee for that period is non-refundable. Tickets and stays booked through links in the app are made with that operator or website, and their own cancellation and refund terms apply. Full policy: batasariapp.com/refund.html",
            ),

            buildSection(
              "Safety",
              "Users should exercise caution when interacting with other travellers. Batasari provides safety features but cannot guarantee the actions of third parties.",
            ),

            buildSection(
              "Prohibited Activities",
              "Users must not engage in fraud, harassment, abuse, illegal activities, impersonation, or misuse of the platform.",
            ),

            buildSection(
              "Account Suspension",
              "Batasari reserves the right to suspend or terminate accounts that violate these Terms & Conditions or applicable laws.",
            ),

            buildSection(
              "Limitation of Liability",
              "Batasari is not liable for losses, damages, travel disruptions, or disputes arising from the use of the platform or third-party services.",
            ),

            buildSection(
              "Changes to Terms",
              "We may update these Terms & Conditions from time to time. Continued use of the app after updates means you accept the revised terms.",
            ),

            buildSection(
              "Contact Us",
              "If you have any questions regarding these Terms & Conditions, please contact the Batasari support team through the Help & Support section.",
            ),

            const SizedBox(height: 20),

            const Text(
              "Last Updated: September 2026",
              style: TextStyle(color: Colors.grey, fontWeight: FontWeight.w500),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
