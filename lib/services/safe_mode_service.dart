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
/// On a trip day it offers - only offers - to send your family a private
/// link to your live location for the trip, and keeps SOS one tap away
/// in the trip's chat. It never shares with your squad: that's a choice
/// of its own, in the chat. Women need it on, with an emergency contact,
/// to post or join a trip (TripSafetyGate); they can switch it off
/// during the trip.
class SafeModeService {
  const SafeModeService._();

  static final ValueNotifier<bool> on = ValueNotifier(false);

  static const String _key = "safe_mode_v1";
  static const String _notNowKey = "safe_mode_family_not_now_v1";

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

  /// A squad's trip is on: from its first day to its last.
  static bool tripIsOn(Squad squad, [DateTime? now]) {
    final start = squad.startDate;
    if (start == null) return false;

    final today = _dateOnly(now ?? DateTime.now());
    final last = _dateOnly(squad.endDate ?? start);

    return !today.isBefore(_dateOnly(start)) && !today.isAfter(last);
  }

  /// Whether a trip's chat offers the family link now: Safe Mode on, the
  /// trip on, not already sent, and not "Not now" for this trip today.
  static Future<bool> offerFamilyLink(Squad squad) async {
    if (!on.value || squad.isDirect || !tripIsOn(squad)) return false;
    if (LiveLocationService.sharing.value[squad.id]?.toContacts ?? false) {
      return false;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString("$_notNowKey:${squad.id}") != _today();
    } catch (_) {
      return true;
    }
  }

  static Future<void> notNow(Squad squad) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString("$_notNowKey:${squad.id}", _today());
    } catch (_) {}
  }

  static String _today() => _dateOnly(DateTime.now()).toIso8601String();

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

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
