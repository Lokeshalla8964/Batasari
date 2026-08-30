import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'premium_gate.dart';

/// How many travellers this user has reached out to.
///
/// Free accounts get a limited number of connection requests; premium
/// removes the cap. The count is what the limit is checked against, so
/// it has to survive app restarts.
///
/// Stored on the device for now, deliberately: there is no connections
/// table yet, and inventing one here would mean writing rows that
/// nothing else reads. The honest consequence is that the cap is
/// per-device rather than per-account - a reinstall resets it. That is
/// acceptable while the traveller directory itself is still empty, and
/// this class is the single place to change when a real backend lands
/// (swap the two SharedPreferences calls for Supabase reads/writes and
/// every caller keeps working).
class ConnectionService {
  ConnectionService._();

  static const String _key = "batasari.connections.count.v1";

  static Future<int> used() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      return prefs.getInt(_key) ?? 0;
    } catch (e) {
      debugPrint("Connection count read failed: $e");

      // Fails to zero rather than blocking: a storage error must not
      // lock someone out of a feature they are entitled to.
      return 0;
    }
  }

  static Future<void> record() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      await prefs.setInt(_key, (prefs.getInt(_key) ?? 0) + 1);
    } catch (e) {
      debugPrint("Connection count write failed: $e");
    }
  }

  /// How many are left on a free account. Null means unlimited.
  static Future<int?> remaining() async {
    if (PremiumGate.isPremium) {
      return null;
    }

    final count = await used();
    final left = PremiumGate.freeConnectionLimit - count;

    return left < 0 ? 0 : left;
  }

  /// Whether another connection may be made right now.
  static Future<bool> canConnect() async {
    if (PremiumGate.isPremium) {
      return true;
    }

    return await used() < PremiumGate.freeConnectionLimit;
  }
}
