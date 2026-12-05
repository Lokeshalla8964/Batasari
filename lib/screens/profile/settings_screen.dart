import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/squad_service.dart';
import '../../services/update_notifier.dart';
import '../../services/appearance.dart';
import '../../theme/look.dart';
import '../../widgets/buddy/buddy_painter.dart';
import '../../widgets/buddy/buddy_prefs.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

/// Settings that actually do something.
///
/// This screen used to hold a Notifications switch that was saved
/// nowhere and connected to nothing; a Language picker offering Telugu
/// in an app with no Telugu, which changed a label and nothing else;
/// "Dark Mode - Coming Soon" for a theme that does not exist; and
/// "Rate Batasari", for an app not yet on the Play Store. Each looked
/// like a setting and was a promise. They are gone rather than faked.
/// What is left all works - including Fun reminders (1.0.7), which
/// UpdateNotifier reads before asking for the weekly fun note,
/// Appearance: light, dark, or as the phone is set - and whether Laddu
/// lives on Home (its own menu can hide it; this brings it back).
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
    BuddyPrefs.load();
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
              Text(
                "So your squads can pay you back in one tap. Only people "
                "in your squads see it.",
                style: TextStyle(fontSize: 13, color: context.look.soft),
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
    final l = context.look;

    return Scaffold(
      backgroundColor: l.canvas,
      appBar: const LookBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
        children: [
          const LookPageTitle("Settings", padding: EdgeInsets.zero),

          // ---------------------------------------------------
          // APPEARANCE - light, dark, or as the phone is set
          // ---------------------------------------------------
          const LookSection(
            title: "Appearance",
            rule: false,
            padding: EdgeInsets.only(top: 26),
          ),
          const SizedBox(height: 14),
          const _AppearancePicker(),

          _section(kBuddyName),
          ValueListenableBuilder<bool>(
            valueListenable: BuddyPrefs.onHome,
            builder: (context, on, _) => LookRowGroup(
              children: [
                LookRow(
                  icon: Icons.emoji_emotions_outlined,
                  title: "$kBuddyName on Home",
                  subtitle:
                      "Your buddy above the tab bar. Off keeps Home quiet - "
                      "Ask $kBuddyName stays in Help & Support.",
                  trailing: Switch(value: on, onChanged: BuddyPrefs.setOnHome),
                  onTap: () => BuddyPrefs.setOnHome(!on),
                ),
              ],
            ),
          ),

          _section("Payments"),
          LookRowGroup(
            children: [
              LookRow(
                icon: Icons.account_balance_wallet_outlined,
                title: "UPI ID for settle-ups",
                subtitle: loadingUpi
                    ? "Loading…"
                    : (upiId == null || upiId!.isEmpty)
                    ? "Not set - squads can't pay you back in one tap"
                    : upiId!,
                onTap: loadingUpi ? null : _editUpi,
              ),
            ],
          ),

          if (_hasNotifications) ...[
            _section("Notifications"),
            LookRowGroup(
              children: [
                LookRow(
                  icon: Icons.celebration_outlined,
                  title: "Fun reminders",
                  subtitle:
                      "A light note, at most once a week, when it fits - "
                      "weekend plans, salary day. Never at night.",
                  trailing: Switch(value: funReminders, onChanged: _setFun),
                  onTap: () => _setFun(!funReminders),
                ),
              ],
            ),
          ],

          _section("Privacy"),
          LookRowGroup(
            children: [
              LookRow(
                icon: Icons.location_on_outlined,
                title: "Location permission",
                subtitle: "Used only when you share your location with a squad",
                trailing: Icon(Icons.open_in_new, size: 18, color: l.faint),
                onTap: _openPermissions,
              ),
            ],
          ),

          _section("Batasari"),
          LookRowGroup(
            children: [
              LookRow(
                icon: Icons.share_outlined,
                title: "Share Batasari",
                subtitle: "Bring your travel friends along",
                onTap: _share,
              ),
              LookRow(
                icon: Icons.info_outline,
                title: "About Batasari",
                // The version this build was made as (flutter build
                // --build-name, or pubspec.yaml) - it said 1.0.0 always.
                subtitle:
                    "Version ${const String.fromEnvironment("FLUTTER_BUILD_NAME", defaultValue: "1.0.12")}",
                onTap: () {
                  showAboutDialog(
                    context: context,
                    applicationName: "Batasari",
                    applicationVersion: const String.fromEnvironment(
                      "FLUTTER_BUILD_NAME",
                      defaultValue: "1.0.10",
                    ),
                    applicationLegalese:
                        "© 2026 Batasari. All rights reserved.",
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: LookSection(title: title, padding: const EdgeInsets.only(top: 30)),
    );
  }
}

/// Light, dark, or as the phone is set: three small pictures of the app,
/// the chosen one outlined. Remembered on the phone (Appearance).
class _AppearancePicker extends StatelessWidget {
  const _AppearancePicker();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: Appearance.mode,
      builder: (context, mode, _) => LookCard(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                for (final option in ThemeMode.values) ...[
                  if (option != ThemeMode.values.first)
                    const SizedBox(width: 10),
                  Expanded(
                    child: _ModeTile(
                      mode: option,
                      selected: option == mode,
                      onTap: () => Appearance.set(option),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Text(switch (mode) {
              ThemeMode.system =>
                "Light by day and dark at night, as your phone is set.",
              ThemeMode.light => "Always light.",
              ThemeMode.dark => "Always dark - easier on the eyes at night.",
            }, style: TextStyle(fontSize: 13, color: context.look.soft)),
          ],
        ),
      ),
    );
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final ThemeMode mode;
  final bool selected;
  final VoidCallback onTap;

  String get _label => switch (mode) {
    ThemeMode.system => "Auto",
    ThemeMode.light => "Light",
    ThemeMode.dark => "Dark",
  };

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    Widget page(Look look) => ColoredBox(
      color: look.canvas,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 22,
              height: 5,
              decoration: BoxDecoration(
                color: look.ink,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: look.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(7),
                  ),
                  border: look.isDark ? Border.all(color: look.rule) : null,
                ),
                padding: const EdgeInsets.all(6),
                alignment: Alignment.topLeft,
                child: Container(
                  width: 18,
                  height: 6,
                  decoration: BoxDecoration(
                    color: look.accent,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final preview = switch (mode) {
      ThemeMode.light => page(Look.light),
      ThemeMode.dark => page(Look.dark),
      ThemeMode.system => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: page(Look.light)),
          Expanded(child: page(Look.dark)),
        ],
      ),
    };

    return Semantics(
      button: true,
      selected: selected,
      label: _label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 70,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: selected ? l.navy : l.rule,
                  width: selected ? 2 : 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: preview,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (selected) ...[
                  Icon(Icons.check_circle, size: 15, color: l.navy),
                  const SizedBox(width: 4),
                ],
                Flexible(
                  child: Text(
                    _label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected ? l.ink : l.soft,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
