import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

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

/// Reads membership pricing from the server.
///
/// Prices are deliberately never hardcoded in the app: the server
/// decides them (founding-member rate vs standard, which plans are on
/// offer), so a price change needs no app release - and an app built
/// months ago can't sell membership at a price that no longer exists.
class MembershipService {
  MembershipService._();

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
