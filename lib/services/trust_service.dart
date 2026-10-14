import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The state of someone's latest request for the Verified tick.
class VerificationRequest {
  /// "pending", "approved" or "rejected".
  final String status;
  final String? note;
  final DateTime createdAt;

  const VerificationRequest({
    required this.status,
    this.note,
    required this.createdAt,
  });
}

/// Trust: getting Verified, and after-trip feedback.
///
/// Verified: two photos from the app's face check - the front after a
/// blink, the side after a turn the way asked - checked by hand by staff
/// (verification_requests, private bucket 'verifications'). They're kept
/// while the account exists, so a new profile photo can be checked
/// against them; only verifiers see them, and every look is recorded.
/// No ID documents are collected.
///
/// Feedback: after a trip, "Would you travel with them again?" for each
/// person you went with (trip_feedback). Only the yeses are ever shown,
/// as a count on About me.
class TrustService {
  const TrustService._();

  static SupabaseClient get _client => Supabase.instance.client;

  // ---------------------------------------------------------- verified

  static Future<VerificationRequest?> latestRequest() async {
    try {
      final me = _client.auth.currentUser?.id;
      if (me == null) return null;

      final row = await _client
          .from("verification_requests")
          .select("status, note, created_at")
          .eq("user_id", me)
          .order("created_at", ascending: false)
          .limit(1)
          .maybeSingle();

      if (row == null) return null;

      return VerificationRequest(
        status: row["status"].toString(),
        note: row["note"]?.toString(),
        createdAt:
            DateTime.tryParse(row["created_at"].toString()) ?? DateTime.now(),
      );
    } catch (e) {
      debugPrint("TrustService.latestRequest: $e");
      return null;
    }
  }

  /// Uploads the face check's photos and asks staff to check them. Null on
  /// success, or a sentence to show.
  ///
  /// [front] is taken after a blink, [side] after the head turned the
  /// way asked (Lokesh's list, item 15). [checks] is what the phone saw -
  /// blink, the turn asked and seen, a real head - as hints for staff,
  /// who still look at both photos themselves. The request's code also
  /// tells staff how it was taken: FACE-1234 with a blink, SNAP-1234
  /// without one. Older requests carry BTS-1234, a code held up on paper.
  ///
  /// [gender] is "woman", "man" or "unspecified" - only used for
  /// women-only and men-only trips; staff confirm it against the photos.
  static Future<String?> requestVerification({
    required Uint8List front,
    Uint8List? side,
    required bool blinked,
    Map<String, Object?> checks = const {},
    String? gender,
  }) async {
    final me = _client.auth.currentUser?.id;
    if (me == null) return "Sign in first.";

    final code =
        "${blinked ? "FACE" : "SNAP"}-${1000 + Random.secure().nextInt(9000)}";

    final stamp = DateTime.now().millisecondsSinceEpoch;
    final frontPath = "$me/$stamp-front.jpg";
    final sidePath = side == null ? null : "$me/$stamp-side.jpg";

    try {
      await _upload(frontPath, front);
      if (side != null) await _upload(sidePath!, side);

      final row = {
        "user_id": me,
        "code": code,
        "selfie_path": frontPath,
        "gender": ?gender,
      };

      try {
        await _client.from("verification_requests").insert({
          ...row,
          "side_path": ?sidePath,
          "checks": checks,
        });
      } on PostgrestException catch (e) {
        // Before supabase v11 there's no side photo or checks yet.
        if (e.code != "PGRST204") rethrow;
        await _client.from("verification_requests").insert(row);
      }

      return null;
    } on PostgrestException catch (e) {
      if (e.code == "23505") {
        return "You already have a request waiting to be checked.";
      }
      if (e.message.contains("face_check_wait")) {
        return "The face check didn't work three times today. Please try "
            "again tomorrow.";
      }
      return "Couldn't send your request. Please try again.";
    } catch (e) {
      debugPrint("TrustService.requestVerification: $e");
      return "Couldn't upload your photos. Check your connection and try "
          "again.";
    }
  }

  static Future<void> _upload(String path, Uint8List bytes) => _client.storage
      .from("verifications")
      .uploadBinary(
        path,
        bytes,
        fileOptions: const FileOptions(contentType: "image/jpeg"),
      );

  /// The face check saw a photo or a screen rather than a live face.
  /// Returns when the next try is allowed - after the third in a day,
  /// 24 hours on, with a note to the Safety team - or null for now.
  static Future<DateTime?> faceCheckFailed(String reason) async {
    try {
      final until = await _client.rpc(
        "face_check_failed",
        params: {"p_reason": reason},
      );
      return until == null ? null : DateTime.tryParse(until.toString());
    } catch (e) {
      debugPrint("TrustService.faceCheckFailed: $e");
      return null;
    }
  }

  /// When the next face check is allowed, or null for now.
  static Future<DateTime?> faceCheckWait() async {
    try {
      final until = await _client.rpc("my_face_check_wait");
      return until == null ? null : DateTime.tryParse(until.toString());
    } catch (e) {
      debugPrint("TrustService.faceCheckWait: $e");
      return null;
    }
  }

  // ---------------------------------------------------------- feedback

  /// What you've already said about each person on a trip.
  static Future<Map<String, bool>> myFeedback(String tripId) async {
    final me = _client.auth.currentUser?.id;
    if (me == null) return const {};

    try {
      final rows = await _client
          .from("trip_feedback")
          .select("to_user, would_again")
          .eq("trip_id", tripId)
          .eq("from_user", me);

      return {
        for (final r in List<Map<String, dynamic>>.from(rows as List))
          r["to_user"].toString(): r["would_again"] == true,
      };
    } catch (e) {
      debugPrint("TrustService.myFeedback: $e");
      return const {};
    }
  }

  static Future<bool> giveFeedback({
    required String tripId,
    required String toUser,
    required bool wouldAgain,
  }) async {
    final me = _client.auth.currentUser?.id;
    if (me == null) return false;

    try {
      await _client.from("trip_feedback").upsert({
        "trip_id": tripId,
        "from_user": me,
        "to_user": toUser,
        "would_again": wouldAgain,
      });
      return true;
    } catch (e) {
      debugPrint("TrustService.giveFeedback: $e");
      return false;
    }
  }
}
