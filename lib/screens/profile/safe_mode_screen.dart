import 'package:flutter/material.dart';

import '../../emergency_contacts_screen.dart';
import 'quiet_hours_screen.dart';

class SafeModeScreen extends StatefulWidget {
  const SafeModeScreen({super.key});

  @override
  State<SafeModeScreen> createState() => _SafeModeScreenState();
}

class _SafeModeScreenState extends State<SafeModeScreen> {
  bool safeMode = false;
  bool liveLocation = false;
  bool notifications = true;
  bool offlineMode = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Safe Mode")),

      body: ListView(
        children: [
          const SizedBox(height: 15),

          SwitchListTile(
            title: const Text("Enable Safe Mode"),
            subtitle: const Text("Activate Batasari safety features"),
            value: safeMode,
            onChanged: (value) {
              setState(() {
                safeMode = value;
              });
            },
          ),

          const Divider(),

          SwitchListTile(
            title: const Text("Live Location Sharing"),
            value: liveLocation,
            onChanged: (value) {
              setState(() {
                liveLocation = value;
              });
            },
          ),

          // These two had empty onTap handlers despite showing a
          // chevron, even though both screens exist and are wired
          // correctly from the profile menu.
          ListTile(
            leading: const Icon(Icons.people),
            title: const Text("Emergency Contacts"),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const EmergencyContactsScreen(),
                ),
              );
            },
          ),

          ListTile(
            leading: const Icon(Icons.nightlight_round),
            title: const Text("Quiet Hours"),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const QuietHoursScreen()),
              );
            },
          ),

          SwitchListTile(
            title: const Text("Offline Mode"),
            value: offlineMode,
            onChanged: (value) {
              setState(() {
                offlineMode = value;
              });
            },
          ),

          SwitchListTile(
            title: const Text("Safety Notifications"),
            value: notifications,
            onChanged: (value) {
              setState(() {
                notifications = value;
              });
            },
          ),

          ListTile(
            leading: const Icon(Icons.sos),
            title: const Text("SOS Settings"),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () {},
          ),

          const SizedBox(height: 30),
        ],
      ),
    );
  }
}
