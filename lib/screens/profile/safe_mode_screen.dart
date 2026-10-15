import 'package:flutter/material.dart';

import '../../emergency_contacts_screen.dart';
import '../../services/safe_mode_service.dart';
import '../../services/verified_gate.dart';
import '../../widgets/trip_safety.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

/// Safe Mode, for real (Lokesh, 10 Oct 2026).
///
/// This screen used to be six switches and links that did nothing:
/// Enable Safe Mode, Live Location Sharing, Offline Mode and Safety
/// Notifications changed nothing and weren't even saved, SOS Settings
/// went nowhere and Quiet Hours saved nothing. What's left is what
/// works: Safe Mode itself (SafeModeService: the family link in a trip
/// chat's location button), emergency contacts and SOS.
class SafeModeScreen extends StatefulWidget {
  const SafeModeScreen({super.key});

  @override
  State<SafeModeScreen> createState() => _SafeModeScreenState();
}

class _SafeModeScreenState extends State<SafeModeScreen> {
  int? _contacts;
  bool _woman = false;

  @override
  void initState() {
    super.initState();
    _loadContacts();
    VerifiedGate.current().then((status) {
      if (mounted) setState(() => _woman = status?.gender == "woman");
    });
  }

  Future<void> _loadContacts() async {
    final contacts = await EmergencyContactsStore.load();
    if (mounted) setState(() => _contacts = contacts.length);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final contacts = _contacts;

    return Scaffold(
      appBar: const LookBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          const LookPageTitle(
            "Safe Mode",
            hint: "A private live link for your family, when you want one.",
            padding: EdgeInsets.zero,
          ),
          const SizedBox(height: 22),
          ValueListenableBuilder<bool>(
            valueListenable: SafeModeService.on,
            builder: (context, on, _) => LookRowGroup(
              children: [
                LookRow(
                  icon: Icons.shield_outlined,
                  iconColor: l.success,
                  title: "Safe Mode",
                  subtitle:
                      "Lets you send your family a private live link from "
                      "your trip's chat, if you want to.",
                  trailing: Switch(value: on, onChanged: SafeModeService.set),
                  onTap: () => SafeModeService.set(!on),
                ),
              ],
            ),
          ),
          if (_woman) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: l.wash,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                "Women keep Safe Mode on and an emergency contact to post or "
                "join a trip. You can switch it off during a trip.",
                style: TextStyle(fontSize: 13.5, height: 1.45, color: l.ink),
              ),
            ),
          ],
          const SizedBox(height: 16),
          LookRowGroup(
            children: [
              LookRow(
                icon: Icons.people_outline,
                title: "Emergency contacts",
                subtitle: contacts == null
                    ? " "
                    : contacts == 0
                    ? "None yet - add someone you trust"
                    : "$contacts saved on this phone",
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const EmergencyContactsScreen(),
                    ),
                  );
                  _loadContacts();
                },
              ),
              LookRow(
                icon: Icons.sos,
                iconColor: l.danger,
                title: "SOS",
                subtitle:
                    "Call 112, or message your emergency contacts where you "
                    "are.",
                onTap: () => SosSheet.show(context),
              ),
            ],
          ),
          const LookSection(
            title: "How it works",
            size: 22,
            padding: EdgeInsets.only(top: 26, bottom: 14),
          ),
          for (final line in const [
            "With Safe Mode on, the location button in your trip's chat has "
                "Family link: a private link to where you are, for your "
                "emergency contacts, until the trip ends. Only if you send it "
                "- and you can stop it any time.",
            "Your squad sees your location only if you share it with them "
                "there. The family link never shows it to the squad.",
            "SOS is here whenever you need it.",
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.check_circle_outline,
                      size: 18,
                      color: l.success,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      line,
                      style: TextStyle(fontSize: 14, height: 1.5, color: l.ink),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
