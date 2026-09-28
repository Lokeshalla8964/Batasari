import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

enum NotificationKind { trip, booking, offer, safety, system }

extension NotificationKindStyle on NotificationKind {
  IconData get icon {
    switch (this) {
      case NotificationKind.trip:
        return Icons.map_outlined;
      case NotificationKind.booking:
        return Icons.confirmation_number_outlined;
      case NotificationKind.offer:
        return Icons.local_offer_outlined;
      case NotificationKind.safety:
        return Icons.shield_outlined;
      case NotificationKind.system:
        return Icons.info_outline;
    }
  }

  Color get color {
    switch (this) {
      case NotificationKind.trip:
        return AppTheme.primary;
      case NotificationKind.booking:
        return Colors.green;
      case NotificationKind.offer:
        return Colors.orange;
      case NotificationKind.safety:
        return Colors.red;
      case NotificationKind.system:
        return Colors.blueGrey;
    }
  }

  String get label {
    switch (this) {
      case NotificationKind.trip:
        return "Trip";
      case NotificationKind.booking:
        return "Booking";
      case NotificationKind.offer:
        return "Offer";
      case NotificationKind.safety:
        return "Safety";
      case NotificationKind.system:
        return "Batasari";
    }
  }
}

class AppNotification {
  final String id;
  final String title;
  final String body;
  final NotificationKind kind;
  final DateTime createdAt;
  final bool read;

  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.kind,
    required this.createdAt,
    this.read = false,
  });

  AppNotification copyWith({bool? read}) {
    return AppNotification(
      id: id,
      title: title,
      body: body,
      kind: kind,
      createdAt: createdAt,
      read: read ?? this.read,
    );
  }

  /// "2h ago", "Yesterday", "12 Aug".
  String get relativeTime {
    final diff = DateTime.now().difference(createdAt);

    if (diff.inMinutes < 1) return "Just now";
    if (diff.inMinutes < 60) return "${diff.inMinutes}m ago";
    if (diff.inHours < 24) return "${diff.inHours}h ago";
    if (diff.inDays == 1) return "Yesterday";
    if (diff.inDays < 7) return "${diff.inDays}d ago";

    const months = [
      "Jan",
      "Feb",
      "Mar",
      "Apr",
      "May",
      "Jun",
      "Jul",
      "Aug",
      "Sep",
      "Oct",
      "Nov",
      "Dec",
    ];

    return "${createdAt.day} ${months[createdAt.month - 1]}";
  }
}
