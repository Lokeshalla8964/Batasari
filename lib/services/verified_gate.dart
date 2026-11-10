import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/get_verified_sheet.dart';
import 'auth_service.dart';
import 'trust_service.dart';
import 'update_notifier.dart';

/// Where the signed-in person stands with the Verified tick.
enum VerifiedStep {
  /// Has the tick.
  verified,

  /// Never asked for it (or no longer has it).
  notVerified,

  /// A selfie is waiting for the Batasari team.
  waiting,

  /// The last selfie wasn't approved.
  rejected,

  /// Staff paused the tick: a fake-profile report, or a new profile
  /// photo that isn't the verified person. A new face check approved by
  /// staff gives it back. Their old request still says "approved".
  paused,
}

class VerifiedStatus {
  const VerifiedStatus(this.step, {this.gender, this.note});

  final VerifiedStep step;

  /// What staff confirmed when they approved the selfie: "woman", "man",
  /// or null when not stated. Only women-only and men-only trips use it.
  final String? gender;

  /// The team's note on a selfie that wasn't approved, or why the tick
  /// was paused.
  final String? note;

  bool get isVerified => step == VerifiedStep.verified;
}

/// Verified to connect.
///
/// Only people with the Verified tick can ask to join a trip, post a
/// trip, ride or day plan, be in a squad, club or chat, or send a
/// message. The database enforces that (supabase/v7_verified_to_connect
/// .sql on main) and every refusal carries a stable hint. This side only
/// explains the rule and leads people to the tick, so nobody meets a
/// bare "Could not..." for a rule they didn't know about.
///
/// Browsing stays open to everyone.
abstract final class VerifiedGate {
  /// The signed-in person's standing, kept for the session. Null while
  /// it is unknown and whenever nobody is signed in - nothing about the
  /// tick is shown then.
  static final ValueNotifier<VerifiedStatus?> status = ValueNotifier(null);

  static const String otherNotVerified =
      "This traveller hasn't got the Verified tick yet, so you can't "
      "connect with them.";

  static String? _statusFor;
  static Future<VerifiedStatus?>? _loading;
  static bool _started = false;

  /// Tests stand in for the signed-in user here.
  @visibleForTesting
  static String? Function()? debugUserId;

  static String? get _userId =>
      debugUserId != null ? debugUserId!() : AuthService.user?.id;

  @visibleForTesting
  static void debugSet(VerifiedStatus? next) {
    _statusFor = next == null ? null : _userId;
    status.value = next;
  }

  /// Once, after Supabase is ready: follows sign-in and sign-out, and
  /// looks again whenever the app comes back to the front - the tick
  /// may have arrived while it was away.
  static void start() {
    if (_started) return;
    _started = true;

    WidgetsBinding.instance.addObserver(_ResumeWatcher());

    // "You're verified" arriving through the app's own update check.
    UpdateNotifier.onVerificationNews = refresh;

    Supabase.instance.client.auth.onAuthStateChange.listen((change) {
      if (change.event == AuthChangeEvent.signedOut) {
        _forget();
      } else if (_userId != null && _userId != _statusFor) {
        refresh();
      }
    });
  }

  static void _forget() {
    _statusFor = null;
    status.value = null;
  }

  /// The standing kept for this session, read the first time it is
  /// needed.
  static Future<VerifiedStatus?> current() {
    final me = _userId;

    if (me == null) {
      _forget();
      return Future.value(null);
    }

    if (_statusFor == me && status.value != null) {
      return Future.value(status.value);
    }

    return refresh();
  }

  /// Reads it again: when the app resumes, when the verification screen
  /// closes, when a verification update arrives, and after a refusal.
  static Future<VerifiedStatus?> refresh() {
    return _loading ??= _load().whenComplete(() => _loading = null);
  }

  static Future<VerifiedStatus?> _load() async {
    String? me;

    try {
      me = _userId;

      if (me == null) {
        _forget();
        return null;
      }

      final profile = await Supabase.instance.client
          .from("profiles")
          .select(
            "is_verified, verified_gender, verified_paused_at, "
            "verified_pause_reason",
          )
          .eq("id", me)
          .maybeSingle();

      final next = decide(
        profile,
        profile?["is_verified"] == true
            ? null
            : await TrustService.latestRequest(),
      );

      // Signed out, or someone else signed in, while this was loading.
      if (_userId != me) return status.value;

      _statusFor = me;
      status.value = next;
      _remind(next, me);

      return next;
    } catch (e) {
      debugPrint("VerifiedGate: $e");

      // Offline: keep what was known. The database still decides.
      return _statusFor == me ? status.value : null;
    }
  }

  /// Where someone stands, from their profile row and their latest face
  /// check request.
  ///
  /// The profile's is_verified decides whether they have the tick; the
  /// request only says why not. A paused tick leaves the old request
  /// "approved" - reading that as verified is the bug a tester hit on
  /// 10 Nov 2026: "You're verified" on one screen, "Get the Verified
  /// tick" on the next, and no way to take the new face check. A check
  /// sent after the pause speaks for itself.
  static VerifiedStatus decide(
    Map<String, dynamic>? profile,
    VerificationRequest? request,
  ) {
    if (profile?["is_verified"] == true) {
      return VerifiedStatus(
        VerifiedStep.verified,
        gender: profile?["verified_gender"]?.toString(),
      );
    }

    final pausedAt = DateTime.tryParse(
      profile?["verified_paused_at"]?.toString() ?? "",
    );
    final afterPause =
        request != null &&
        (pausedAt == null || request.createdAt.isAfter(pausedAt));

    return switch (request?.status) {
      "pending" => const VerifiedStatus(VerifiedStep.waiting),
      "rejected" when afterPause => VerifiedStatus(
        VerifiedStep.rejected,
        note: request.note,
      ),
      _ when pausedAt != null => VerifiedStatus(
        VerifiedStep.paused,
        note: profile?["verified_pause_reason"]?.toString().trim(),
      ),
      "rejected" => VerifiedStatus(VerifiedStep.rejected, note: request?.note),
      _ => const VerifiedStatus(VerifiedStep.notVerified),
    };
  }

  /// What someone whose tick is paused reads: the team's reason, and how
  /// to get the tick back unless the reason already says so.
  static String pausedWords(String? reason) {
    var why = (reason ?? "").trim();

    if (why.isNotEmpty && !RegExp(r"[.!?]$").hasMatch(why)) why = "$why.";

    final how = why.toLowerCase().contains("face check")
        ? ""
        : "Take a new face check to get it back.";

    if (why.isEmpty) return "Our team paused it. $how".trim();

    return how.isEmpty ? why : "$why $how";
  }

  /// The words for a women-only or men-only trip someone with the tick
  /// can't join, going by the gender staff confirmed. Null when they can
  /// ask to join.
  static String? onlyFor(String whoCanJoin, VerifiedStatus status) {
    if (!status.isVerified) return null;

    return switch (whoCanJoin) {
      "women_only" when status.gender != "woman" =>
        "This trip is for verified women only.",
      "men_only" when status.gender != "man" =>
        "This trip is for verified men only.",
      _ => null,
    };
  }

  /// Another screen read my own profile row anyway (My Profile does):
  /// keep the tick and its gender in step without asking again.
  static void noteProfile(Map<String, dynamic>? row) {
    final me = _userId;

    if (row == null || me == null) return;

    final known = _statusFor == me ? status.value : null;

    if (row["is_verified"] == true) {
      final next = VerifiedStatus(
        VerifiedStep.verified,
        gender: row["verified_gender"]?.toString(),
      );

      _statusFor = me;
      status.value = next;

      if (known?.isVerified != true) _remind(next, me);
    } else if (known?.isVerified == true) {
      // The tick has gone: find out where they stand now.
      refresh();
    }
  }

  /// The one reminder notification, 24 hours after sign-up, is only for
  /// people still without the tick - and is cancelled once it arrives.
  static void _remind(VerifiedStatus next, String me) {
    if (debugUserId != null) return;

    if (next.isVerified) {
      UpdateNotifier.cancelVerifyReminder();
    } else {
      UpdateNotifier.scheduleVerifyReminder(
        userId: me,
        signedUpAt: DateTime.tryParse(AuthService.user?.createdAt ?? ""),
      );
    }
  }

  /// Call at the start of every connecting action. True when the person
  /// has the tick - or isn't signed in (the action's own sign-in step
  /// handles that) or the tick couldn't be read (the database still
  /// decides). Otherwise shows the Get verified sheet and returns false.
  static Future<bool> ensureVerified(BuildContext context) async {
    if (_userId == null) return true;

    final known = await current();

    if (known == null || known.isVerified) return true;

    if (context.mounted) await GetVerifiedSheet.show(context, known);

    return false;
  }

  /// Turns the database's refusal into what to do about it. True when
  /// it was one of the Verified-to-connect refusals and has been shown;
  /// false for anything else, so the screen shows its own error.
  static Future<bool> handleConnectError(
    BuildContext context,
    Object? error,
  ) async {
    if (error is! PostgrestException) return false;

    switch (error.hint) {
      case "verification_required":
        final known = await refresh();

        if (context.mounted) {
          await GetVerifiedSheet.show(
            context,
            known != null && !known.isVerified
                ? known
                : const VerifiedStatus(VerifiedStep.notVerified),
          );
        }
        return true;

      case "other_not_verified":
        _snack(context, otherNotVerified);
        return true;

      case "women_only":
      case "men_only":
        _snack(context, error.message);
        return true;
    }

    return false;
  }

  static void _snack(BuildContext context, String text) {
    if (!context.mounted) return;

    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }
}

class _ResumeWatcher with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && VerifiedGate._userId != null) {
      VerifiedGate.refresh();
    }
  }
}
