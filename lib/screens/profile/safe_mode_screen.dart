import 'package:flutter/material.dart';

import '../../emergency_contacts_screen.dart';
import '../../services/safe_mode_service.dart';
import '../../services/verified_gate.dart';
import '../../theme/app_theme.dart';
import '../../widgets/trip_safety.dart';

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
    final contacts = _contacts;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text("Safe Mode")),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: ValueListenableBuilder<bool>(
              valueListenable: SafeModeService.on,
              builder: (context, on, _) => SwitchListTile(
                value: on,
                onChanged: SafeModeService.set,
                title: const Text(
                  "Safe Mode",
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  "Lets you send your family a private live link from your "
                  "trip's chat, if you want to.",
                ),
              ),
            ),
          ),
          if (_woman) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.primaryWash,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                "Women keep Safe Mode on and an emergency contact to post or "
                "join a trip. You can switch it off during a trip.",
                style: TextStyle(height: 1.4),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.people_outline),
                  title: const Text("Emergency contacts"),
                  subtitle: Text(
                    contacts == null
                        ? " "
                        : contacts == 0
                        ? "None yet - add someone you trust"
                        : "$contacts saved on this phone",
                  ),
                  trailing: const Icon(Icons.chevron_right),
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
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.sos, color: AppTheme.danger),
                  title: const Text("SOS"),
                  subtitle: const Text(
                    "Call 112, or message your emergency contacts where you "
                    "are.",
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => SosSheet.show(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            "How it works",
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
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
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.check_circle_outline,
                      size: 18,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(line, style: const TextStyle(height: 1.4)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
