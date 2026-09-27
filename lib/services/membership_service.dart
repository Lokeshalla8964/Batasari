import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'api_config.dart';

/// One membership plan on offer, as priced by the server.
class MembershipPlan {
  final String id;
  final int months;
  final String label;

  /// What this plan costs in total, in rupees.
  final num price;

  /// What the same months would cost at the plain monthly rate -
  /// higher than [price] on discounted plans, equal on the rest.
  final num undiscounted;

  final int discountPercent;

  /// Effective monthly cost on this plan.
  final num perMonth;

  final num savings;

  const MembershipPlan({
    required this.id,
    required this.months,
    required this.label,
    required this.price,
    required this.undiscounted,
    required this.discountPercent,
    required this.perMonth,
    required this.savings,
  });

  bool get hasDiscount => discountPercent > 0 && savings > 0;

  factory MembershipPlan.fromJson(Map<String, dynamic> json) {
    return MembershipPlan(
      id: json["id"]?.toString() ?? "1m",
      months: (json["months"] as num?)?.toInt() ?? 1,
      label: json["label"]?.toString() ?? "1 month",
      price: (json["price"] as num?) ?? 0,
      undiscounted: (json["undiscounted"] as num?) ?? 0,
      discountPercent: (json["discountPercent"] as num?)?.toInt() ?? 0,
      perMonth: (json["perMonth"] as num?) ?? 0,
      savings: (json["savings"] as num?) ?? 0,
    );
  }
}

/// What premium costs right now, and on what terms.
class MembershipOffer {
  /// True while founding-member pricing is still running.
  final bool isIntro;

  final num monthlyPrice;

  /// What the monthly price becomes once intro pricing ends - used to
  /// show what a founding member is saving.
  final num standardPrice;

  final int introSeatsLeft;

  final List<MembershipPlan> plans;

  const MembershipOffer({
    required this.isIntro,
    required this.monthlyPrice,
    required this.standardPrice,
    required this.introSeatsLeft,
    required this.plans,
  });

  factory MembershipOffer.fromJson(Map<String, dynamic> json) {
    final rawPlans = json["plans"];

    return MembershipOffer(
      isIntro: json["isIntro"] == true,
      monthlyPrice: (json["monthlyPrice"] as num?) ?? 0,
      standardPrice: (json["standardPrice"] as num?) ?? 0,
      introSeatsLeft: (json["introSeatsLeft"] as num?)?.toInt() ?? 0,
      plans: rawPlans is List
          ? rawPlans
                .map(
                  (p) => MembershipPlan.fromJson(Map<String, dynamic>.from(p)),
                )
                .toList()
          : const [],
    );
  }
}

/// The signed-in member's own Premium dates, from my_premium_status().
///
/// Premium keeps working for 2 days after [expiresAt] (see user_tier in
/// the database), so a member has time to renew; [inGrace] is true in
/// those 2 days, and the app says so.
class PremiumStatus {
  final bool isPremium;
  final DateTime? expiresAt;
  final DateTime? graceUntil;
  final bool inGrace;

  const PremiumStatus({
    required this.isPremium,
    required this.expiresAt,
    required this.graceUntil,
    required this.inGrace,
  });

  /// In the last 2 days before it ends.
  bool get endingSoon {
    final end = expiresAt;

    if (end == null || inGrace) return false;

    final left = end.difference(DateTime.now());

    return !left.isNegative && left <= const Duration(days: 2);
  }

  /// When to remind: the 2 days before it ends and the 2 days after.
  /// Never the rest of the month.
  bool get needsRenewal => isPremium && (endingSoon || inGrace);

  factory PremiumStatus.fromJson(Map<String, dynamic> json) {
    DateTime? at(dynamic v) =>
        v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

    return PremiumStatus(
      isPremium: json["tier"] == "premium",
      expiresAt: at(json["expires_at"]),
      graceUntil: at(json["grace_until"]),
      inGrace: json["in_grace"] == true,
    );
  }
}

/// Reads membership pricing from the server.
///
/// Prices are deliberately never hardcoded in the app: the server
/// decides them (founding-member rate vs standard, which plans are on
/// offer), so a price change needs no app release - and an app built
/// months ago can't sell membership at a price that no longer exists.
class MembershipService {
  MembershipService._();

  /// Null when signed out, never subscribed, or on failure.
  static Future<PremiumStatus?> myStatus() async {
    try {
      if (Supabase.instance.client.auth.currentSession == null) return null;

      final data = await Supabase.instance.client.rpc("my_premium_status");

      if (data is! Map) return null;

      return PremiumStatus.fromJson(Map<String, dynamic>.from(data));
    } catch (e) {
      debugPrint("Premium status error: $e");
      return null;
    }
  }

  static Future<MembershipOffer?> fetchOffer() async {
    try {
      final response = await http
          .get(
            Uri.parse("${ApiConfig.baseUrl}/api/membership/plans"),
            headers: {"Accept": "application/json"},
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode != 200) {
        return null;
      }

      final data = jsonDecode(response.body);

      if (data is! Map || data["success"] != true) {
        return null;
      }

      return MembershipOffer.fromJson(Map<String, dynamic>.from(data));
    } catch (e) {
      debugPrint("Membership plans error: $e");

      // Null rather than a fabricated fallback price: showing a made-up
      // number the server never agreed to would mean charging something
      // different at checkout.
      return null;
    }
  }
}
