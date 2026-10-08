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
/// Verified: a selfie from the app's face check (face in the circle, a
/// blink), checked by staff against the profile photo
/// (verification_requests, private bucket 'verifications'). No ID
/// documents are collected.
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

  /// Uploads the selfie and asks staff to check it. Null on success, or
  /// a sentence to show.
  ///
  /// [blinked] says whether the face check saw a blink. The request's
  /// code tells staff how the photo was taken: FACE-1234 with a blink,
  /// SNAP-1234 without one (check it more carefully). Older requests
  /// carry BTS-1234, the code the traveller held up on paper.
  ///
  /// [gender] is "woman", "man" or "unspecified" - only used for
  /// women-only and men-only trips; staff confirm it against the selfie.
  static Future<String?> requestVerification({
    required Uint8List selfie,
    required bool blinked,
    String? gender,
  }) async {
    final me = _client.auth.currentUser?.id;
    if (me == null) return "Sign in first.";

    final code =
        "${blinked ? "FACE" : "SNAP"}-${1000 + Random.secure().nextInt(9000)}";

    final path = "$me/${DateTime.now().millisecondsSinceEpoch}.jpg";

    try {
      await _client.storage
          .from("verifications")
          .uploadBinary(
            path,
            selfie,
            fileOptions: const FileOptions(contentType: "image/jpeg"),
          );

      await _client.from("verification_requests").insert({
        "user_id": me,
        "code": code,
        "selfie_path": path,
        "gender": ?gender,
      });

      return null;
    } on PostgrestException catch (e) {
      if (e.code == "23505") {
        return "You already have a request waiting to be checked.";
      }
      return "Couldn't send your request. Please try again.";
    } catch (e) {
      debugPrint("TrustService.requestVerification: $e");
      return "Couldn't upload your photo. Check your connection and try again.";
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
