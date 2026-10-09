import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../emergency_contacts_screen.dart' show EmergencyContact;
import '../models/squad_model.dart';
import 'launch_service.dart';
import 'live_location_service.dart';

/// The emergency contacts saved on this phone (EmergencyContactsScreen
/// keeps them, on the phone on purpose - they're needed most when there
/// is no signal). Read for Safe Mode, SOS and the before-a-trip check.
class EmergencyContactsStore {
  const EmergencyContactsStore._();

  static const String prefsKey = "emergency_contacts_v1";

  static Future<List<EmergencyContact>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);

      if (raw == null) return const [];

      return [
        for (final m in (jsonDecode(raw) as List).cast<Map<String, dynamic>>())
          EmergencyContact(
            name: m["name"] as String? ?? "",
            phone: m["phone"] as String? ?? "",
            relationship: m["relationship"] as String? ?? "Other",
          ),
      ].where((c) => c.phone.trim().isNotEmpty).toList();
    } catch (e) {
      debugPrint("EmergencyContactsStore.load: $e");
      return const [];
    }
  }

  /// Opens the phone's messages app to every contact, with [message]
  /// written in - the traveller taps send. False when there's no one to
  /// send to.
  static Future<bool> message(String message) async {
    final contacts = await load();
    if (contacts.isEmpty) return false;

    final numbers = contacts
        .map((c) => c.phone.replaceAll(RegExp(r"[\s\-()]"), ""))
        .join(",");

    return LaunchService.openLink(
      "sms:$numbers?body=${Uri.encodeComponent(message)}",
    );
  }
}

/// Safe Mode (Lokesh, 10 Oct 2026), saved on this phone.
///
/// With it on, the location button in a trip's chat has Family link: a
/// private link to your live location for the trip, for your emergency
/// contacts - only if you send it (nothing pops up in the chat). It
/// never shares with your squad: that's a choice of its own. Women need
/// it on, with an emergency contact, to post or join a trip
/// (TripSafetyGate); they can switch it off during the trip.
class SafeModeService {
  const SafeModeService._();

  static final ValueNotifier<bool> on = ValueNotifier(false);

  static const String _key = "safe_mode_v1";

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      on.value = prefs.getBool(_key) ?? false;
    } catch (e) {
      debugPrint("SafeModeService.load: $e");
    }
  }

  static Future<void> set(bool value) async {
    on.value = value;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, value);
    } catch (e) {
      debugPrint("SafeModeService.set: $e");
    }
  }

  /// Starts the family link for [squad]'s trip and opens the messages
  /// app to the emergency contacts with it. Null when done; otherwise
  /// why not, in words.
  static Future<String?> sendFamilyLink(Squad squad) async {
    final contacts = await EmergencyContactsStore.load();
    if (contacts.isEmpty) {
      return "Add an emergency contact first - the link goes to them.";
    }

    final problem = await LiveLocationService.shareWithFamily(squad.id, true);
    if (problem != null) return problem;

    final link = LiveLocationService.sharing.value[squad.id]?.link;
    if (link == null) return "Could not make your link. Try again.";

    final where = squad.destination?.trim().isNotEmpty == true
        ? " to ${squad.destination!.trim()}"
        : "";

    final sent = await EmergencyContactsStore.message(
      "I'm on a trip$where with Batasari. You can see where I am until it "
      "ends: $link",
    );

    return sent ? null : "Could not open your messages app.";
  }
}
