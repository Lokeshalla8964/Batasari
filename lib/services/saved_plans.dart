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
    this.open = false,
    required this.skippedPlaces,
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

  /// The traveller's budgets: stay per room per night, food per person
  /// per day. Null when left out.
  final int? stay;
  final int? food;

  /// Open to all: [travellers] is how many can go at most, not a fixed
  /// group. (Plans saved before 3 Dec 2026 also had a "local" travel
  /// flag; Plan a trip no longer counts local travel, so it's ignored.)
  final bool open;
  final List<String> skippedPlaces;

  /// The total when it was saved, for the card - not reused as a price.
  final int perPerson;
  final DateTime savedAt;

  /// One saved plan per route and start date: saving again replaces it.
  String get id =>
      "${from.trim().toLowerCase()}|${to.trim().toLowerCase()}|"
      "${start.toIso8601String().substring(0, 10)}";

  Map<String, dynamic> toJson() => {
    "v": 2,
    "from": from,
    "to": to,
    "plan": plan,
    "start": start.toIso8601String(),
    "end": end.toIso8601String(),
    "travellers": travellers,
    "way": way,
    "stay": stay,
    "food": food,
    "open": open,
    "skippedPlaces": skippedPlaces,
    "perPerson": perPerson,
    "savedAt": savedAt.toIso8601String(),
  };

  /// What the old fixed choices cost (Budget / Mid-range / Comfort
  /// stays per room per night; Simple / Comfortable / Premium food per
  /// day), so plans saved before budgets open with the same amounts.
  static const _oldStay = [1200, 2500, 4500];
  static const _oldFood = [500, 900, 1500];

  static int? _amount(Object? value, bool budgets, List<int> old) {
    final n = (value as num?)?.toInt();

    if (n == null || budgets) return n;

    return n >= 0 && n < old.length ? old[n] : null;
  }

  static SavedPlan? fromJson(Map<String, dynamic> json) {
    try {
      // Before version 2, stay and food were 0-2: which fixed choice.
      final budgets = json["v"] == 2;

      return SavedPlan(
        from: json["from"] as String,
        to: json["to"] as String,
        plan: (json["plan"] as String?) ?? "",
        start: DateTime.parse(json["start"] as String),
        end: DateTime.parse(json["end"] as String),
        travellers: (json["travellers"] as num).toInt(),
        way: json["way"] as String?,
        stay: _amount(json["stay"], budgets, _oldStay),
        food: _amount(json["food"], budgets, _oldFood),
        open: json["open"] == true,
        skippedPlaces: [
          for (final p in (json["skippedPlaces"] as List? ?? const []))
            p.toString(),
        ],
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
