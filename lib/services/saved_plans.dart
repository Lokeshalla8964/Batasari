import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A trip plan saved from Plan a trip, to open again later.
///
/// Kept on the device: a plan is a private sketch, not something to
/// sync or show anyone, and it costs nothing to keep. Fares are not
/// stored - they're looked up fresh when the plan is opened, because a
/// price from last week is exactly what a plan shouldn't show.
class SavedPlan {
  const SavedPlan({
    required this.from,
    required this.to,
    required this.plan,
    required this.start,
    required this.end,
    required this.travellers,
    required this.way,
    required this.stay,
    required this.food,
    required this.local,
    required this.skippedPlaces,
    required this.extras,
    required this.perPerson,
    required this.savedAt,
  });

  final String from;
  final String to;
  final String plan;
  final DateTime start;
  final DateTime end;
  final int travellers;

  /// TravelWay name, or null when travel was left out.
  final String? way;
  final int? stay;
  final int? food;
  final bool local;
  final List<String> skippedPlaces;
  final int extras;

  /// The total when it was saved, for the card - not reused as a price.
  final int perPerson;
  final DateTime savedAt;

  /// One saved plan per route and start date: saving again replaces it.
  String get id =>
      "${from.trim().toLowerCase()}|${to.trim().toLowerCase()}|"
      "${start.toIso8601String().substring(0, 10)}";

  Map<String, dynamic> toJson() => {
    "from": from,
    "to": to,
    "plan": plan,
    "start": start.toIso8601String(),
    "end": end.toIso8601String(),
    "travellers": travellers,
    "way": way,
    "stay": stay,
    "food": food,
    "local": local,
    "skippedPlaces": skippedPlaces,
    "extras": extras,
    "perPerson": perPerson,
    "savedAt": savedAt.toIso8601String(),
  };

  static SavedPlan? fromJson(Map<String, dynamic> json) {
    try {
      return SavedPlan(
        from: json["from"] as String,
        to: json["to"] as String,
        plan: (json["plan"] as String?) ?? "",
        start: DateTime.parse(json["start"] as String),
        end: DateTime.parse(json["end"] as String),
        travellers: (json["travellers"] as num).toInt(),
        way: json["way"] as String?,
        stay: (json["stay"] as num?)?.toInt(),
        food: (json["food"] as num?)?.toInt(),
        local: json["local"] == true,
        skippedPlaces: [
          for (final p in (json["skippedPlaces"] as List? ?? const []))
            p.toString(),
        ],
        extras: (json["extras"] as num?)?.toInt() ?? 0,
        perPerson: (json["perPerson"] as num?)?.toInt() ?? 0,
        savedAt: DateTime.parse(json["savedAt"] as String),
      );
    } catch (_) {
      // One unreadable entry (an older shape) must not hide the rest.
      return null;
    }
  }
}

class SavedPlans {
  SavedPlans._();

  static const String _key = "batasari.plans.v1";
  static const int _max = 12;

  /// Newest first. Empty when nothing is saved or storage is unavailable.
  static Future<List<SavedPlan>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);

      if (raw == null) return [];

      return [
        for (final item in jsonDecode(raw) as List)
          ?SavedPlan.fromJson(Map<String, dynamic>.from(item as Map)),
      ];
    } catch (e) {
      debugPrint("SavedPlans.load: $e");
      return [];
    }
  }

  /// Saves [plan] at the front, replacing an earlier save of the same
  /// route and date. False when storage is unavailable.
  static Future<bool> save(SavedPlan plan) async {
    try {
      final existing = await load();
      final next = [
        plan,
        ...existing.where((p) => p.id != plan.id),
      ].take(_max).toList();

      final prefs = await SharedPreferences.getInstance();

      return await prefs.setString(
        _key,
        jsonEncode([for (final p in next) p.toJson()]),
      );
    } catch (e) {
      debugPrint("SavedPlans.save: $e");
      return false;
    }
  }

  static Future<void> remove(String id) async {
    try {
      final next = (await load()).where((p) => p.id != id).toList();
      final prefs = await SharedPreferences.getInstance();

      await prefs.setString(
        _key,
        jsonEncode([for (final p in next) p.toJson()]),
      );
    } catch (e) {
      debugPrint("SavedPlans.remove: $e");
    }
  }
}
