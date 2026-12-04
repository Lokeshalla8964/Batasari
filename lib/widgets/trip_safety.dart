import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../emergency_contacts_screen.dart';
import '../models/squad_model.dart';
import '../services/launch_service.dart';
import '../services/live_location_service.dart';
import '../services/safe_mode_service.dart';
import '../services/verified_gate.dart';
import '../theme/look.dart';

/// Before a woman posts or joins a trip: an emergency contact, and Safe
/// Mode on (Lokesh, 10 Oct 2026). Men and everyone else go straight on.
class TripSafetyGate {
  const TripSafetyGate._();

  /// Tests set whose account this is.
  @visibleForTesting
  static String? Function()? debugGender;

  /// True when ready to go on; false when she closed the checklist.
  static Future<bool> ensureReady(BuildContext context) async {
    final gender = debugGender != null
        ? debugGender!()
        : (await VerifiedGate.current())?.gender;

    if (gender != "woman") return true;

    while (context.mounted) {
      final hasContact = (await EmergencyContactsStore.load()).isNotEmpty;
      final safeMode = SafeModeService.on.value;

      if (hasContact && safeMode) return true;
      if (!context.mounted) return false;

      final step = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        backgroundColor: context.look.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        builder: (sheetContext) => _Checklist(
          hasContact: hasContact,
          safeMode: safeMode,
          onStep: (step) => Navigator.pop(sheetContext, step),
        ),
      );

      if (step == null || !context.mounted) return false;

      if (step == "contact") {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const EmergencyContactsScreen()),
        );
      } else if (step == "safe") {
        await SafeModeService.set(true);
      }
    }

    return false;
  }
}

class _Checklist extends StatelessWidget {
  const _Checklist({
    required this.hasContact,
    required this.safeMode,
    required this.onStep,
  });

  final bool hasContact;
  final bool safeMode;
  final void Function(String step) onStep;

  @override
  Widget build(BuildContext context) {
    Widget row({
      required bool done,
      required String title,
      required String about,
      required String action,
      required String step,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              done ? Icons.check_circle : Icons.radio_button_unchecked,
              color: done ? context.look.success : context.look.soft,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    about,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: context.look.soft,
                    ),
                  ),
                ],
              ),
            ),
            if (!done) ...[
              const SizedBox(width: 8),
              FilledButton(onPressed: () => onStep(step), child: Text(action)),
            ],
          ],
        ),
      );
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Before your trip",
              style: LookText.heading(24, color: context.look.ink),
            ),
            const SizedBox(height: 6),
            Text(
              "For your safety, women travelling with Batasari keep an "
              "emergency contact and Safe Mode on. It takes a minute.",
              style: TextStyle(
                fontSize: 14,
                height: 1.45,
                color: context.look.soft,
              ),
            ),
            const SizedBox(height: 18),
            row(
              done: hasContact,
              title: "An emergency contact",
              about:
                  "Someone you trust, who can be called or told where "
                  "you are.",
              action: "Add",
              step: "contact",
            ),
            row(
              done: safeMode,
              title: "Safe Mode",
              about:
                  "Lets you send your family a private live link from "
                  "your trip's chat, if you want. You can switch it off later.",
              action: "Turn on",
              step: "safe",
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("Not now"),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A short, friendly note on respect for men in a chat with women
/// travellers (Lokesh, 10 Oct 2026: light and simple, not harsh). Seen
/// once per chat; "I understand" is kept, with when (supabase/v10).
class ConductNote {
  const ConductNote._();

  @visibleForTesting
  static Future<dynamic> Function(String fn, Map<String, dynamic> params)?
  debugRpc;

  static Future<dynamic> _rpc(String fn, Map<String, dynamic> params) {
    final fake = debugRpc;
    if (fake != null) return fake(fn, params);
    return Supabase.instance.client.rpc(fn, params: params);
  }

  /// False when he chose to leave the chat instead.
  static Future<bool> check(BuildContext context, Squad squad) async {
    bool needed;

    try {
      needed = await _rpc("needs_conduct_note", {"p_group": squad.id}) == true;
    } catch (_) {
      // Before supabase/v10, or offline: nothing to show.
      return true;
    }

    if (!needed || !context.mounted) return true;

    final understood = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(
          Icons.volunteer_activism_outlined,
          color: context.look.navy,
          size: 36,
        ),
        title: const Text("Travelling with women"),
        content: const Text(
          "Some travellers here are women. Please keep it friendly and "
          "respectful:\n\n"
          "• No rude or personal comments.\n"
          "• No unwanted messages or photos, and don't ask for numbers.\n"
          "• If someone says no, that's okay - respect it.\n\n"
          "Disrespect can get an account suspended.",
          style: TextStyle(height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text("Leave"),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text("I understand"),
          ),
        ],
      ),
    );

    if (understood != true) return false;

    try {
      await _rpc("accept_conduct_note", {"p_group": squad.id});
    } catch (e) {
      debugPrint("ConductNote.accept: $e");
    }

    return true;
  }
}

/// SOS, from Safe Mode: call 112, or message your emergency contacts
/// where you are (with your family link when one is on).
class SosSheet {
  const SosSheet._();

  static Future<void> show(BuildContext context) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.look.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 18, 12, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Text(
                  "SOS",
                  style: LookText.heading(24, color: context.look.danger),
                ),
              ),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: context.look.danger.withValues(
                    alpha: context.look.isDark ? 0.18 : 0.10,
                  ),
                  child: Icon(Icons.call, color: context.look.danger),
                ),
                title: const Text("Call 112"),
                subtitle: const Text(
                  "Police, fire and ambulance, anywhere in India",
                ),
                onTap: () => Navigator.pop(sheetContext, "112"),
              ),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: context.look.gold.withValues(
                    alpha: context.look.isDark ? 0.18 : 0.12,
                  ),
                  child: Icon(Icons.sms_outlined, color: context.look.gold),
                ),
                title: const Text("Message my emergency contacts"),
                subtitle: const Text(
                  "Tells them you need help, and where you are",
                ),
                onTap: () => Navigator.pop(sheetContext, "contacts"),
              ),
            ],
          ),
        ),
      ),
    );

    if (!context.mounted) return;

    switch (choice) {
      case "112":
        await LaunchService.call("112");
      case "contacts":
        await alertContacts(context);
    }
  }

  /// Opens the phone's messages app to your emergency contacts: you need
  /// help, and where you are. Also from Find help's Trouble.
  static Future<void> alertContacts(BuildContext context) async {
    void say(String text) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
    }

    if ((await EmergencyContactsStore.load()).isEmpty) {
      say("Add an emergency contact first - then SOS can reach them.");
      if (context.mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const EmergencyContactsScreen()),
        );
      }
      return;
    }

    final (at, problem) = await LiveLocationService.here();
    final link = LiveLocationService.sharing.value.values
        .where((share) => share.toContacts)
        .map((share) => share.link)
        .nonNulls
        .firstOrNull;

    final where = at == null
        ? ""
        : " I'm here: https://maps.google.com/?q=${at.latitude},${at.longitude}";
    final live = link == null ? "" : " Live: $link";

    final opened = await EmergencyContactsStore.message(
      "SOS - I need help.$where$live (sent from Batasari)",
    );

    if (!opened) {
      say(problem ?? "Could not open your messages app.");
    } else if (at == null && problem != null) {
      say("Your location couldn't be added: $problem");
    }
  }
}
