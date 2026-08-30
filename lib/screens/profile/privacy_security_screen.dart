import 'package:flutter/material.dart';
import 'change_password_screen.dart';
import 'blockerd_users_screen.dart';
import 'privacy_policy_screen.dart';
import 'terms_conditions_screen.dart';

class PrivacySecurityScreen extends StatefulWidget {
  const PrivacySecurityScreen({super.key});

  @override
  State<PrivacySecurityScreen> createState() => _PrivacySecurityScreenState();
}

class _PrivacySecurityScreenState extends State<PrivacySecurityScreen> {
  bool hidePhone = false;
  bool hideEmail = false;
  bool shareLiveLocation = true;
  bool shareOnlyWithConnections = true;
  bool twoFactorAuthentication = false;

  String profileVisibility = "Friends Only";

  void changeVisibility(String value) {
    setState(() {
      profileVisibility = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        title: const Text("Privacy & Security"),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                const ListTile(
                  leading: Icon(Icons.lock_outline),
                  title: Text(
                    "Account Security",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const Divider(height: 0),
                ListTile(
                  leading: const Icon(Icons.password),
                  title: const Text("Change Password"),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 18),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ChangePasswordScreen(),
                      ),
                    );
                  },
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.security),
                  title: const Text("Two-Factor Authentication"),
                  subtitle: const Text("Extra protection for your account"),
                  value: twoFactorAuthentication,
                  onChanged: (value) {
                    setState(() {
                      twoFactorAuthentication = value;
                    });
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                const ListTile(
                  leading: Icon(Icons.visibility),
                  title: Text(
                    "Privacy",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  title: const Text("Profile Visibility"),
                  trailing: DropdownButton<String>(
                    value: profileVisibility,
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(value: "Public", child: Text("Public")),
                      DropdownMenuItem(
                        value: "Friends Only",
                        child: Text("Friends Only"),
                      ),
                      DropdownMenuItem(
                        value: "Private",
                        child: Text("Private"),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        changeVisibility(value);
                      }
                    },
                  ),
                ),
                SwitchListTile(
                  title: const Text("Hide Phone Number"),
                  value: hidePhone,
                  onChanged: (value) {
                    setState(() {
                      hidePhone = value;
                    });
                  },
                ),
                SwitchListTile(
                  title: const Text("Hide Email Address"),
                  value: hideEmail,
                  onChanged: (value) {
                    setState(() {
                      hideEmail = value;
                    });
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                const ListTile(
                  leading: Icon(Icons.location_on),
                  title: Text(
                    "Location Sharing",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text("Share Live Location"),
                  value: shareLiveLocation,
                  onChanged: (value) {
                    setState(() {
                      shareLiveLocation = value;
                    });
                  },
                ),
                SwitchListTile(
                  title: const Text("Share Only With Connections"),
                  value: shareOnlyWithConnections,
                  onChanged: (value) {
                    setState(() {
                      shareOnlyWithConnections = value;
                    });
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.block),
                  title: const Text("Blocked Users"),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 18),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const BlockedUsersScreen(),
                      ),
                    );
                  },
                ),
                const Divider(height: 0),

                ListTile(
                  leading: const Icon(Icons.description),
                  title: const Text("Privacy Policy"),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 18),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const PrivacyPolicyScreen(),
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.gavel),
                  title: const Text("Terms & Conditions"),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 18),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const TermsConditionsScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 30),

          ElevatedButton.icon(
            onPressed: () {
              // Nothing here is persisted - hidePhone, hideEmail,
              // shareLiveLocation, twoFactorAuthentication and
              // profileVisibility are all local setState. Telling a
              // user their 2FA and location-sharing choices were
              // saved, when they vanish on close, is a security lie.
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    "Privacy settings are not saved yet. This will "
                    "work once accounts are enabled.",
                  ),
                  behavior: SnackBarBehavior.floating,
                  duration: Duration(seconds: 4),
                ),
              );
            },
            icon: const Icon(Icons.save),
            label: const Text("Save Settings"),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
          ),
        ],
      ),
    );
  }
}
