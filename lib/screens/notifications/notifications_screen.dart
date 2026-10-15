import 'package:flutter/material.dart';

import '../../models/notification_model.dart';
import '../../services/notification_service.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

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
    final unread = NotificationService.unreadCount;

    return Scaffold(
      backgroundColor: context.look.canvas,

      appBar: LookBar(
        actions: [
          if (unread > 0)
            TextButton(onPressed: _markAll, child: const Text("Mark all read")),
        ],
      ),

      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
              children: [
                LookPageTitle(
                  "Notifications",
                  hint: unread > 0 ? "$unread new" : null,
                  padding: EdgeInsets.zero,
                ),

                if (items.isEmpty)
                  _emptyState()
                else ...[
                  const SizedBox(height: 22),
                  _planBanner(),
                  const SizedBox(height: 16),
                  LookCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < items.length; i++) ...[
                          if (i > 0)
                            Divider(height: 1, color: context.look.rule),
                          _row(items[i]),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  /// Each kind's colour, from the look, so it reads in light and dark.
  Color _colour(NotificationKind kind) {
    final l = context.look;

    return switch (kind) {
      NotificationKind.trip => l.navy,
      NotificationKind.booking => l.success,
      NotificationKind.offer => l.accent,
      NotificationKind.safety => l.danger,
      NotificationKind.system => l.soft,
    };
  }

  // ============================================================
  // PLAN BANNER
  // ============================================================

  /// Explains, without lying, why some rows say "9:00 PM".
  Widget _planBanner() {
    final l = context.look;

    if (NotificationService.isPremium) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: l.brand,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: l.gold, shape: BoxShape.circle),
              child: const Icon(Icons.bolt, size: 20, color: Colors.white),
            ),

            const SizedBox(width: 12),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Instant alerts are on",
                    style: LookText.heading(18, color: Colors.white),
                  ),
                  const SizedBox(height: 3),
                  CapsLabel(
                    "Founding member",
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return LookCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.schedule, size: 18, color: l.soft),

              const SizedBox(width: 8),

              Expanded(
                child: Text(
                  "Free plan",
                  style: LookText.heading(18, color: l.ink),
                ),
              ),

              _chip("DAILY", l.raised, l.soft),
            ],
          ),

          const SizedBox(height: 8),

          Text(
            "Trip and squad updates arrive together in your "
            "${NotificationService.summaryTime} summary. "
            "Safety alerts always reach you instantly.",
            style: TextStyle(fontSize: 13, height: 1.5, color: l.soft),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ROW
  // ============================================================

  Widget _row(AppNotification n) {
    final l = context.look;
    final unread = !n.read;
    final instant = NotificationService.isInstant(n);
    final safety = n.kind == NotificationKind.safety;
    final colour = _colour(n.kind);

    return Material(
      // Unread rows sit on a tint; an unread safety alert on red's.
      color: unread
          ? (safety ? l.danger.withValues(alpha: 0.07) : l.wash)
          : Colors.transparent,
      child: InkWell(
        onTap: () => _tap(n),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colour.withValues(alpha: l.isDark ? 0.18 : 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(n.kind.icon, size: 20, color: colour),
              ),

              const SizedBox(width: 13),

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
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: l.ink,
                            ),
                          ),
                        ),

                        const SizedBox(width: 8),

                        Text(
                          // A held notification shows when it will land,
                          // not when it was raised. Otherwise a free user
                          // reads "2m ago" for something nobody has told
                          // them yet.
                          instant
                              ? n.relativeTime
                              : NotificationService.summaryTime,
                          style: TextStyle(fontSize: 12, color: l.soft),
                        ),
                      ],
                    ),

                    const SizedBox(height: 4),

                    Text(
                      n.body,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: l.soft,
                      ),
                    ),

                    const SizedBox(height: 9),

                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _chip(
                          n.kind.label.toUpperCase(),
                          colour.withValues(alpha: l.isDark ? 0.18 : 0.1),
                          colour,
                        ),

                        if (instant)
                          _chip(
                            "INSTANT",
                            l.gold,
                            Colors.white,
                            icon: Icons.bolt,
                          )
                        else
                          _chip(
                            "IN SUMMARY",
                            l.raised,
                            l.soft,
                            icon: Icons.schedule,
                          ),

                        if (safety && !NotificationService.isPremium)
                          Text(
                            "free for everyone",
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: l.danger,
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
                  width: 9,
                  height: 9,
                  margin: const EdgeInsets.only(top: 6),
                  decoration: BoxDecoration(
                    color: safety ? l.danger : l.accent,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String text, Color bg, Color fg, {IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: fg),
            const SizedBox(width: 3),
          ],
          Text(text, style: LookText.caps(color: fg, size: 10)),
        ],
      ),
    );
  }

  // ============================================================
  // EMPTY
  // ============================================================

  Widget _emptyState() {
    return const Padding(
      padding: EdgeInsets.only(top: 40),
      child: LookEmpty(
        icon: Icons.notifications_none_rounded,
        title: "You are all caught up",
        hint:
            "Join requests, squad messages, support replies and safety "
            "alerts will show up here.",
      ),
    );
  }
}
