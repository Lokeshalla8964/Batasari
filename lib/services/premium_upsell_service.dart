import 'package:shared_preferences/shared_preferences.dart';

/// Tracks whether the post-login premium upsell popup has already
/// been shown, so it only ever appears once per device - not once
/// per login. Device-local like TripStore/NotificationService: a
/// second account signing in on the same device won't see it again.
class PremiumUpsellService {
  PremiumUpsellService._();

  static const String _key = "batasari.premium_upsell.shown.v1";

  /// Defaults to "not shown" on any read failure - the downside of a
  /// rare repeat popup is mild annoyance, not a money or safety
  /// issue, so this fails soft rather than fail closed.
  static Future<bool> hasShown() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      return prefs.getBool(_key) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> markShown() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      await prefs.setBool(_key, true);
    } catch (_) {
      // Worst case the popup shows again next login - acceptable.
    }
  }
}
