import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';
import '../models/notification_model.dart';

/// In-app notifications.
///
/// Read state is persisted so the unread badge does not reset every
/// launch. The list itself starts empty and only fills as real events
/// happen - it no longer ships with invented seed notifications.
///
/// Push notifications (arriving when the app is closed) are a separate
/// problem: they need Firebase Cloud Messaging re-added with a real
/// google-services.json.
class NotificationService {
  NotificationService._();

  static const String _readKey = "batasari.notifications.read.v1";

  static final List<AppNotification> _items = <AppNotification>[];

  static bool _loaded = false;

  // ============================================================
  // DELIVERY TIER
  // ============================================================

  /// Whether this user pays for instant alerts.
  ///
  /// Refreshed from the server in load(). Cached rather than looked up
  /// per notification, because isInstant() is called while building
  /// every row and must stay synchronous.
  ///
  /// Defaults to false and fails closed: a lookup that errors leaves
  /// the user on the free tier rather than handing out premium.
  static bool isPremium = false;

  static Future<void> refreshTier() async {
    isPremium = await AuthService.isPremium();
  }

  /// Safety alerts are instant for everyone, paid or not.
  ///
  /// This is deliberate and should not be "optimised" into a plain
  /// premium check: delaying a cancelled last bus by hours to sell a
  /// subscription is how someone ends up stranded at night.
  static bool isInstant(AppNotification n) {
    return n.kind == NotificationKind.safety || isPremium;
  }

  /// When a held notification will actually reach a free user.
  static const String summaryTime = "9:00 PM";

  // ============================================================
  // LOAD
  // ============================================================

  static Future<void> load() async {
    if (_loaded) {
      return;
    }

    _loaded = true;

    // Starts empty. This used to seed a fixed list of invented
    // notifications ("your booking is confirmed", "your trip starts
    // tomorrow") that referred to bookings and trips the user had
    // never made. Real notifications are added through add() as
    // actual events happen.
    final seeded = <AppNotification>[];

    Set<String> readIds = <String>{};

    try {
      final prefs = await SharedPreferences.getInstance();

      readIds = (prefs.getStringList(_readKey) ?? const <String>[]).toSet();
    } catch (_) {
      // No stored read state is fine - everything just shows unread.
    }

    _items
      ..clear()
      ..addAll(
        seeded.map(
          (n) => readIds.contains(n.id) ? n.copyWith(read: true) : n,
        ),
      );

    _sort();

    await refreshTier();
  }

  static void _sort() {
    _items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  // ============================================================
  // READING
  // ============================================================

  static List<AppNotification> get all => List.unmodifiable(_items);

  static int get unreadCount => _items.where((n) => !n.read).length;

  // ============================================================
  // MARKING
  // ============================================================

  static Future<void> markRead(String id) async {
    final index = _items.indexWhere((n) => n.id == id);

    if (index == -1 || _items[index].read) {
      return;
    }

    _items[index] = _items[index].copyWith(read: true);

    await _flush();
  }

  static Future<void> markAllRead() async {
    for (var i = 0; i < _items.length; i++) {
      if (!_items[i].read) {
        _items[i] = _items[i].copyWith(read: true);
      }
    }

    await _flush();
  }

  static Future<void> _flush() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      await prefs.setStringList(
        _readKey,
        _items.where((n) => n.read).map((n) => n.id).toList(),
      );
    } catch (_) {
      // In-memory state is still correct for this session.
    }
  }
}
