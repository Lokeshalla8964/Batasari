import 'package:flutter/material.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool notificationsEnabled = true;

  String selectedLanguage = "English";

  void showComingSoon() {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text("Coming Soon")));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Settings"), centerTitle: true),
      body: ListView(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.notifications),
            title: const Text("Notifications"),
            subtitle: const Text("Receive trip and chat notifications"),
            value: notificationsEnabled,
            onChanged: (value) {
              setState(() {
                notificationsEnabled = value;
              });
            },
          ),

          ListTile(
            leading: const Icon(Icons.language),
            title: const Text("Language"),
            subtitle: Text(selectedLanguage),
            trailing: const Icon(Icons.arrow_forward_ios, size: 18),
            onTap: () async {
              final language = await showDialog<String>(
                context: context,
                builder: (context) => SimpleDialog(
                  title: const Text("Select Language"),
                  children: [
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, "English"),
                      child: const Text("English"),
                    ),
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, "Telugu"),
                      child: const Text("Telugu"),
                    ),
                  ],
                ),
              );

              if (language != null) {
                setState(() {
                  selectedLanguage = language;
                });
              }
            },
          ),

          ListTile(
            leading: const Icon(Icons.location_on),
            title: const Text("Location Permission"),
            subtitle: const Text("Manage location access"),
            trailing: const Icon(Icons.arrow_forward_ios, size: 18),
            onTap: showComingSoon,
          ),

          ListTile(
            leading: const Icon(Icons.dark_mode),
            title: const Text("Dark Mode"),
            subtitle: const Text("Coming Soon"),
            trailing: const Icon(Icons.arrow_forward_ios, size: 18),
            onTap: showComingSoon,
          ),

          ListTile(
            leading: const Icon(Icons.star_rate),
            title: const Text("Rate TripConnect"),
            trailing: const Icon(Icons.arrow_forward_ios, size: 18),
            onTap: showComingSoon,
          ),

          ListTile(
            leading: const Icon(Icons.share),
            title: const Text("Share TripConnect"),
            trailing: const Icon(Icons.arrow_forward_ios, size: 18),
            onTap: showComingSoon,
          ),

          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text("About TripConnect"),
            trailing: const Icon(Icons.arrow_forward_ios, size: 18),
            onTap: () {
              showAboutDialog(
                context: context,
                applicationName: "TripConnect",
                applicationVersion: "1.0.0",
                applicationLegalese: "© 2026 TripConnect. All rights reserved.",
              );
            },
          ),

          const ListTile(
            leading: Icon(Icons.phone_android),
            title: Text("App Version"),
            subtitle: Text("Version 1.0.0"),
          ),
        ],
      ),
    );
  }
}
