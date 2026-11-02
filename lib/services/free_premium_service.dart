import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/premium_renew_banner.dart' show premiumDate;

/// Free Premium for new travellers (Lokesh, 2 Nov 2026; v20 in the
/// database, which decides everything):
///
///  - the free month: someone new follows @batasariapp and DMs PREMIUM
///    with their Batasari ID; staff send a code made for that account
///    only - 30 days;
///  - friend codes: a traveller's Batasari ID, used by a new account -
///    5 days, and 15 for the one who shared it when such a friend's face
///    check is approved - once ("the friend get 5 days the person who
///    refferd will get 15 days").
///
/// The amounts come from the database (my_invites); the numbers here are
/// only what to show before it answers.
///
/// New accounts only (made in the last 30 days), each gift once.

/// What a code gave, or why it didn't.
class CodeResult {
  final bool ok;

  /// "tag" (the free month) or "friend".
  final String? kind;
  final int days;
  final DateTime? premiumUntil;
  final String? reason;

  const CodeResult({
    required this.ok,
    this.kind,
    this.days = 0,
    this.premiumUntil,
    this.reason,
  });

  /// No answer from the server.
  static const failed = CodeResult(ok: false, reason: "network");

  factory CodeResult.fromJson(Map<String, dynamic> json) {
    final until = json["premium_until"];

    return CodeResult(
      ok: json["ok"] == true,
      kind: json["kind"]?.toString(),
      days: (json["days"] as num?)?.toInt() ?? 0,
      premiumUntil: until == null ? null : DateTime.tryParse(until.toString())?.toLocal(),
      reason: json["reason"]?.toString(),
    );
  }

  String get title {
    if (!ok) return "That code didn't work";
    if (kind != "friend") return "1 month of Premium is yours";
    return days == 1 ? "1 day of Premium is yours" : "$days days of Premium are yours";
  }

  /// What to tell the traveller.
  String get message {
    if (ok) {
      final until = premiumUntil;
      return until == null
          ? "Premium is on. Enjoy your trips!"
          : "Premium is on until ${premiumDate(until)}. Enjoy your trips!";
    }

    switch (reason) {
      case "not_found":
        return "We couldn't find that code. Check it and try again - a free-month "
            "code starts with BT-, and a friend's code has 8 letters and numbers.";
      case "used":
        return "This code has already been used. Each code works once.";
      case "not_yours":
        return "This code was made for another Batasari account. Use it on the "
            "account whose Batasari ID you sent us.";
      case "expired":
        return "This code has run out - codes work for 14 days after we send them.";
      case "cancelled":
        return "This code doesn't work any more. Message @batasariapp on Instagram if you think that's wrong.";
      case "not_new":
        return "Codes are for new accounts - made in the last 30 days.";
      case "already_tag":
        return "You've already had your free month - it's once for each person.";
      case "already_friend":
        return "You've already used a friend's code - it's once for each person.";
      case "own_code":
        return "That's your own code. Share it with friends who are new to Batasari.";
      case "swap":
        return "Two new accounts can't use each other's codes.";
      case "offer_off":
        return "Friend codes have ended for now. Thank you for being here!";
      case "too_many_tries":
        return "Too many wrong codes today. Please try again tomorrow.";
      case "not_allowed":
        return "Codes can't be used on this account right now.";
      default:
        return "We couldn't check the code. Check your connection and try again.";
    }
  }
}

/// Invite friends: your code and what it has earned. Counts only - who
/// joined isn't shown.
class Invites {
  /// Your Batasari ID, which works as a friend code.
  final String code;
  final bool friendsOn;
  final bool tagOn;
  final int friendsJoined;
  final int friendsVerified;
  final int bonusDays;
  final int bonusMax;

  /// What a friend's code gives the new friend, and what the one who
  /// shared it gets (once).
  final int friendDays;
  final int bonusEach;

  /// Until when this account counts as new (for using a code itself).
  final DateTime? newUntil;
  final bool hadTag;
  final bool hadFriend;

  const Invites({
    required this.code,
    this.friendsOn = true,
    this.tagOn = true,
    this.friendsJoined = 0,
    this.friendsVerified = 0,
    this.bonusDays = 0,
    this.bonusMax = 15,
    this.friendDays = 5,
    this.bonusEach = 15,
    this.newUntil,
    this.hadTag = false,
    this.hadFriend = false,
  });

  factory Invites.fromJson(Map<String, dynamic> json) {
    int n(String key) => (json[key] as num?)?.toInt() ?? 0;
    final until = json["new_until"];

    return Invites(
      code: json["code"]?.toString() ?? "",
      friendsOn: json["friends_on"] != false,
      tagOn: json["tag_on"] != false,
      friendsJoined: n("friends_joined"),
      friendsVerified: n("friends_verified"),
      bonusDays: n("bonus_days"),
      bonusMax: json["bonus_max"] == null ? 15 : n("bonus_max"),
      friendDays: json["friend_days"] == null ? 5 : n("friend_days"),
      bonusEach: json["bonus_each"] == null ? 15 : n("bonus_each"),
      newUntil: until == null ? null : DateTime.tryParse(until.toString())?.toLocal(),
      hadTag: json["had_tag"] == true,
      hadFriend: json["had_friend"] == true,
    );
  }

  /// The sharer's days came: sharing still helps friends, but earns no more.
  bool get bonusDone => bonusDays >= bonusMax;

  String get earnedLine {
    if (friendsJoined == 0) return "No friends have joined with your code yet.";

    final joined = friendsJoined == 1 ? "1 friend joined" : "$friendsJoined friends joined";
    final verified = friendsVerified == 1 ? "1 verified" : "$friendsVerified verified";

    return bonusDone
        ? "$joined · $verified · you got your $bonusDays days"
        : "$joined · $verified";
  }

  /// The Android app on Google Play (public since 1.0.12).
  static const playLink = "https://play.google.com/store/apps/details?id=com.batasari.app";

  /// What goes out from the share button: both links, Android and the
  /// website for iPhone and everyone else (Lokesh, 2 Nov).
  String get shareText {
    const base = "I'm using Batasari to find people to travel with, plan trips "
        "together and split the cost. Come along:\n"
        "Android: $playLink\n"
        "iPhone or computer: https://app.batasariapp.com";

    if (!friendsOn) {
      return "$base\n\nMy Batasari ID is $code - search it in Connect to find me.";
    }

    return "$base\n\nNew to Batasari? Sign up, go to Profile → Have a code? and "
        "type my code $code - you get $friendDays days of Premium free.";
  }
}

class FreePremiumService {
  FreePremiumService._();

  static Future<CodeResult> redeem(String code) async {
    try {
      final data = await Supabase.instance.client.rpc(
        "redeem_code",
        params: {"p_code": code},
      );

      if (data is! Map) return CodeResult.failed;

      return CodeResult.fromJson(Map<String, dynamic>.from(data));
    } catch (e) {
      debugPrint("Redeem code error: $e");
      return CodeResult.failed;
    }
  }

  /// Null when signed out or on failure.
  static Future<Invites?> myInvites() async {
    try {
      if (Supabase.instance.client.auth.currentSession == null) return null;

      final data = await Supabase.instance.client.rpc("my_invites");

      if (data is! Map) return null;

      return Invites.fromJson(Map<String, dynamic>.from(data));
    } catch (e) {
      debugPrint("Invites error: $e");
      return null;
    }
  }
}
