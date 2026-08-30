import 'package:flutter/material.dart';

import '../../emergency_contacts_screen.dart';
import '../../services/launch_service.dart';
import '../../theme/app_theme.dart';
import '../profile/safe_mode_screen.dart';

/// One place for everything safety-related.
///
/// Emergency contacts and Safe mode already existed but were buried in
/// Profile, several taps deep. In an emergency nobody navigates a
/// settings tree, so they get a home on the Home screen.
///
/// This is also the app's clearest reason to exist next to RedBus and
/// ConfirmTkt, which are booking pipes and offer nothing like it.
class SafetyScreen extends StatelessWidget {
  const SafetyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Safety")),

      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          // ------------------------------------------------------
          // EMERGENCY DIAL
          // ------------------------------------------------------
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF7F7),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFFECACA)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFEE2E2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.emergency_outlined,
                        size: 20,
                        color: AppTheme.danger,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        "In an emergency",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ink,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                const Text(
                  "112 reaches police, fire and ambulance anywhere in "
                  "India. It works without balance and without a SIM.",
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.5,
                    color: AppTheme.muted,
                  ),
                ),

                const SizedBox(height: 14),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => LaunchService.call("112"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.danger,
                    ),
                    icon: const Icon(Icons.call, size: 18),
                    label: const Text("Call 112"),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          const Text(
            "Before you travel",
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppTheme.ink,
            ),
          ),

          const SizedBox(height: 12),

          _tile(
            context,
            icon: Icons.contact_phone_outlined,
            tint: const Color(0xFFEFF6FF),
            fg: AppTheme.primary,
            title: "Emergency contacts",
            body: "People we alert if something goes wrong on a trip.",
            screen: const EmergencyContactsScreen(),
          ),

          const SizedBox(height: 10),

          _tile(
            context,
            icon: Icons.shield_outlined,
            tint: const Color(0xFFECFDF5),
            fg: AppTheme.success,
            title: "Safe mode",
            body: "Extra checks while travelling alone.",
            screen: const SafeModeScreen(),
          ),

          const SizedBox(height: 18),

          // ------------------------------------------------------
          // THE PROMISE, STATED PLAINLY
          // ------------------------------------------------------
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.line),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.info_outline,
                  size: 17,
                  color: AppTheme.muted,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    "Safety alerts are never delayed and never behind a "
                    "subscription. Cancelled buses, closed roads and "
                    "weather warnings reach every user instantly, paid "
                    "or not.",
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: AppTheme.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required Color tint,
    required Color fg,
    required String title,
    required String body,
    required Widget screen,
  }) {
    return InkWell(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => screen),
      ),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.line),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
              child: Icon(icon, size: 21, color: fg),
            ),

            const SizedBox(width: 12),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    body,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: AppTheme.muted,
                    ),
                  ),
                ],
              ),
            ),

            const Icon(
              Icons.chevron_right,
              size: 20,
              color: Color(0xFF9CA3AF),
            ),
          ],
        ),
      ),
    );
  }
}
