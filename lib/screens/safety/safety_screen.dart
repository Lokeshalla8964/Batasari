import 'package:flutter/material.dart';

import '../../emergency_contacts_screen.dart';
import '../../services/launch_service.dart';
import '../profile/safe_mode_screen.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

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
    final l = context.look;

    return Scaffold(
      appBar: const LookBar(),

      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          const LookPageTitle(
            "Safety",
            hint: "Help in an emergency, and what to set up before a trip.",
            padding: EdgeInsets.zero,
          ),

          const SizedBox(height: 22),

          // ------------------------------------------------------
          // EMERGENCY DIAL
          // ------------------------------------------------------
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: l.danger.withValues(alpha: l.isDark ? 0.12 : 0.06),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: l.danger.withValues(alpha: l.isDark ? 0.35 : 0.22),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: l.danger.withValues(
                          alpha: l.isDark ? 0.2 : 0.12,
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.emergency_outlined,
                        size: 20,
                        color: l.danger,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        "In an emergency",
                        style: LookText.heading(22, color: l.ink),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                Text(
                  "112 reaches police, fire and ambulance anywhere in "
                  "India. It works without balance and without a SIM.",
                  style: TextStyle(fontSize: 13.5, height: 1.5, color: l.soft),
                ),

                const SizedBox(height: 16),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => LaunchService.call("112"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: l.danger,
                      foregroundColor: l.isDark ? l.canvas : Colors.white,
                    ),
                    icon: const Icon(Icons.call, size: 18),
                    label: const Text("Call 112"),
                  ),
                ),
              ],
            ),
          ),

          const LookSection(
            title: "Before you travel",
            size: 22,
            padding: EdgeInsets.only(top: 26, bottom: 14),
          ),

          LookRowGroup(
            children: [
              LookRow(
                icon: Icons.contact_phone_outlined,
                title: "Emergency contacts",
                subtitle: "Who SOS messages, and who your family link goes to.",
                onTap: () => _open(context, const EmergencyContactsScreen()),
              ),
              LookRow(
                icon: Icons.shield_outlined,
                iconColor: l.success,
                title: "Safe mode",
                subtitle:
                    "SOS, and a private live link for your family on trips.",
                onTap: () => _open(context, const SafeModeScreen()),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // ------------------------------------------------------
          // THE PROMISE, STATED PLAINLY
          // ------------------------------------------------------
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(Icons.info_outline, size: 17, color: l.soft),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  "Safety alerts are never delayed and never behind a "
                  "subscription. Cancelled buses, closed roads and "
                  "weather warnings reach every user instantly, paid "
                  "or not.",
                  style: TextStyle(fontSize: 12.5, height: 1.5, color: l.soft),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _open(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }
}
