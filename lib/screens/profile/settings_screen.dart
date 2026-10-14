import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/squad_service.dart';
import '../../services/update_notifier.dart';
import '../../theme/app_theme.dart';

/// Settings that actually do something.
///
/// This screen used to hold a Notifications switch that was saved
/// nowhere and connected to nothing; a Language picker offering Telugu
/// in an app with no Telugu, which changed a label and nothing else;
/// "Dark Mode - Coming Soon" for a theme that does not exist; and
/// "Rate Batasari", for an app not yet on the Play Store. Each looked
/// like a setting and was a promise. They are gone rather than faked.
/// What is left all works - including Fun reminders (1.0.7), which
/// UpdateNotifier reads before asking for the weekly fun note.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String? upiId;
  bool loadingUpi = true;

  @override
  void initState() {
    super.initState();
    _loadUpi();
    _loadFun();
  }

  Future<void> _loadUpi() async {
    final value = await SquadService.myUpiId();

    if (!mounted) return;

    setState(() {
      upiId = value;
      loadingUpi = false;
    });
  }

  /// Notifications only exist in the Android app.
  static bool get _hasNotifications =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool funReminders = true;

  Future<void> _loadFun() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final on = prefs.getBool(UpdateNotifier.funRemindersKey) ?? true;
      if (mounted) setState(() => funReminders = on);
    } catch (_) {}
  }

  Future<void> _setFun(bool on) async {
    setState(() => funReminders = on);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(UpdateNotifier.funRemindersKey, on);
    } catch (_) {}
  }

  void _snack(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _editUpi() async {
    final controller = TextEditingController(text: upiId ?? "");
    String? error;

    final saved = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text("Your UPI ID"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "So your squads can pay you back in one tap. Only people "
                "in your squads see it.",
                style: TextStyle(fontSize: 13, color: AppTheme.muted),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  hintText: "yourname@okaxis",
                  errorText: error,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: () {
                final value = controller.text.trim();

                if (value.isNotEmpty &&
                    !SquadService.upiPattern.hasMatch(value)) {
                  setDialogState(
                    () => error = "That doesn't look like a UPI ID",
                  );
                  return;
                }

                Navigator.pop(dialogContext, value);
              },
              child: const Text("Save"),
            ),
          ],
        ),
      ),
    );

    controller.dispose();

    if (saved == null) return;

    try {
      await SquadService.setMyUpiId(saved);
      await _loadUpi();
      _snack(saved.isEmpty ? "UPI ID removed" : "UPI ID saved");
    } catch (_) {
      _snack("Could not save your UPI ID.");
    }
  }

  /// Opens the system's own permission page for Batasari - the only
  /// place location access can actually be changed once granted or
  /// refused.
  Future<void> _openPermissions() async {
    final opened = await openAppSettings();

    if (!opened) {
      _snack("Open your phone's Settings → Apps → Batasari → Permissions.");
    }
  }

  Future<void> _share() async {
    await Share.share(
      "I'm planning trips on Batasari - find people heading the same way, "
      "make a squad, and split the cost.\n\nhttps://app.batasariapp.com",
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text("Settings"), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          _section("Payments"),
          ListTile(
            leading: const Icon(Icons.account_balance_wallet_outlined),
            title: const Text("UPI ID for settle-ups"),
            subtitle: Text(
              loadingUpi
                  ? "Loading…"
                  : (upiId == null || upiId!.isEmpty)
                  ? "Not set - squads can't pay you back in one tap"
                  : upiId!,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: loadingUpi ? null : _editUpi,
          ),

          if (_hasNotifications) ...[
            _section("Notifications"),
            SwitchListTile(
              secondary: const Icon(Icons.celebration_outlined),
              title: const Text("Fun reminders"),
              subtitle: const Text(
                "A light note, at most once a week, about trips leaving "
                "near you. Never at night.",
              ),
              value: funReminders,
              onChanged: _setFun,
            ),
          ],

          _section("Privacy"),
          ListTile(
            leading: const Icon(Icons.location_on_outlined),
            title: const Text("Location permission"),
            subtitle: const Text(
              "Used only when you share your location with a squad",
            ),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: _openPermissions,
          ),

          _section("Batasari"),
          ListTile(
            leading: const Icon(Icons.share_outlined),
            title: const Text("Share Batasari"),
            subtitle: const Text("Bring your travel friends along"),
            onTap: _share,
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text("About Batasari"),
            subtitle: const Text("Version 1.0.0"),
            onTap: () {
              showAboutDialog(
                context: context,
                applicationName: "Batasari",
                applicationVersion: "1.0.0",
                applicationLegalese: "© 2026 Batasari. All rights reserved.",
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          fontSize: 11.5,
          letterSpacing: 1.2,
          fontWeight: FontWeight.w700,
          color: AppTheme.muted,
        ),
      ),
    );
  }
}
