import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';

/// Feedback from Profile -> Send feedback.
///
/// Kept apart from support tickets: feedback has no deadline and needs
/// no reply, so it goes to its own table (supabase/v3_feedback.sql),
/// which staff read in the portal's Feedback tab. A traveller can add
/// their own and read none - Row Level Security decides that, not this
/// code.
class FeedbackService {
  FeedbackService._();

  static SupabaseClient get _client => Supabase.instance.client;

  static String get _platform {
    if (kIsWeb) return "web";

    return defaultTargetPlatform == TargetPlatform.iOS ? "ios" : "android";
  }

  /// Saves one piece of feedback. [rating] is 1-5, or null when they
  /// didn't pick one. False when it could not be saved.
  static Future<bool> send({int? rating, required String message}) async {
    final uid = AuthService.user?.id;

    if (uid == null) return false;

    try {
      await _client.from("app_feedback").insert({
        "user_id": uid,
        "rating": rating,
        "message": message.trim(),
        "platform": _platform,
      });

      return true;
    } catch (e) {
      debugPrint("FeedbackService.send: $e");
      return false;
    }
  }
}
