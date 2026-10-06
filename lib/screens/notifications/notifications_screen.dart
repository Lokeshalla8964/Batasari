import 'package:flutter/material.dart';

import '../../models/notification_model.dart';
import '../../services/notification_service.dart';
import '../../theme/glass_theme.dart';

/// Gold, used only for things the subscription actually buys.
const Color _gold = Color(0xFFE0921E);

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await NotificationService.load();

    if (!mounted) {
      return;
    }

    setState(() => loading = false);
  }

  Future<void> _markAll() async {
    await NotificationService.markAllRead();

    if (!mounted) {
      return;
    }

    setState(() {});
  }

  Future<void> _tap(AppNotification n) async {
    await NotificationService.markRead(n.id);

    if (!mounted) {
      return;
    }

    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final items = NotificationService.all;

    return Scaffold(
      backgroundColor: Colors.transparent,

      appBar: AppBar(
        elevation: 0,
        foregroundColor: context.glass.ink,
        title: const Text(
          "Notifications",
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        actions: [
          if (NotificationService.unreadCount > 0)
            TextButton(
              onPressed: _markAll,
              child: Text(
                "Mark all read",
                style: TextStyle(
                  color: context.glass.sky,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                ),
              ),
            ),
        ],
      ),

      body: loading
          ? const Center(child: CircularProgressIndicator())
          : items.isEmpty
          ? _emptyState()
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                _planBanner(),
                const SizedBox(height: 14),
                for (final n in items) ...[_row(n), const SizedBox(height: 10)],
              ],
            ),
    );
  }

  // ============================================================
  // PLAN BANNER
  // ============================================================

  /// Explains, without lying, why some rows say "9:00 PM".
  Widget _planBanner() {
    if (NotificationService.isPremium) {
      return Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: context.glass.ink,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                color: _gold,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.bolt, size: 18, color: Colors.white),
            ),

            const SizedBox(width: 10),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Instant alerts are on",
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    "Founding member",
                    style: TextStyle(color: context.glass.ink3, fontSize: 11.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.glass.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.schedule, size: 16, color: context.glass.ink2),

              const SizedBox(width: 8),

              Expanded(
                child: Text(
                  "Free plan",
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    color: context.glass.ink,
                  ),
                ),
              ),

              _chip("DAILY", context.glass.chip, context.glass.ink2),
            ],
          ),

          const SizedBox(height: 7),

          Text(
            "Trip and squad updates arrive together in your "
            "${NotificationService.summaryTime} summary. "
            "Safety alerts always reach you instantly.",
            style: TextStyle(
              fontSize: 12.5,
              height: 1.5,
              color: context.glass.ink2,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ROW
  // ============================================================

  Widget _row(AppNotification n) {
    final unread = !n.read;

    final instant = NotificationService.isInstant(n);

    final safety = n.kind == NotificationKind.safety;

    return InkWell(
      onTap: () => _tap(n),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: safety && unread
              ? context.glass.dangerWash
              : unread
              ? context.glass.skyWash
              : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: safety && unread
                ? context.glass.danger.withValues(alpha: 0.3)
                : unread
                ? context.glass.sky.withValues(alpha: 0.22)
                : context.glass.line,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: n.kind.color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(n.kind.icon, size: 19, color: n.kind.color),
            ),

            const SizedBox(width: 12),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          n.title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: unread
                                ? FontWeight.w800
                                : FontWeight.w700,
                            color: unread
                                ? context.glass.ink
                                : context.glass.ink2,
                          ),
                        ),
                      ),

                      const SizedBox(width: 7),

                      Text(
                        // A held notification shows when it will land, not
                        // when it was raised. Otherwise a free user reads
                        // "2m ago" for something nobody has told them yet.
                        instant
                            ? n.relativeTime
                            : NotificationService.summaryTime,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: context.glass.ink2,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 4),

                  Text(
                    n.body,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.5,
                      color: context.glass.ink2,
                    ),
                  ),

                  const SizedBox(height: 8),

                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _chip(
                        n.kind.label,
                        n.kind.color.withValues(alpha: 0.12),
                        n.kind.color,
                      ),

                      if (instant)
                        _chip("INSTANT", _gold, Colors.white, icon: Icons.bolt)
                      else
                        _chip(
                          "IN SUMMARY",
                          context.glass.chip,
                          context.glass.ink2,
                          icon: Icons.schedule,
                        ),

                      if (safety && !NotificationService.isPremium)
                        Text(
                          "free for everyone",
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: context.glass.danger,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),

            if (unread) ...[
              const SizedBox(width: 8),
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: 6),
                decoration: BoxDecoration(
                  color: safety ? context.glass.danger : context.glass.sky,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _chip(String text, Color bg, Color fg, {IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 10, color: fg),
            const SizedBox(width: 3),
          ],
          Text(
            text,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // EMPTY
  // ============================================================

  Widget _emptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.notifications_none, size: 56, color: context.glass.ink3),

            const SizedBox(height: 14),

            Text(
              "You are all caught up",
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: context.glass.ink,
              ),
            ),

            const SizedBox(height: 8),

            Text(
              "Join requests, squad messages, support replies and "
              "safety alerts "
              "will show up here.",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: context.glass.ink2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
