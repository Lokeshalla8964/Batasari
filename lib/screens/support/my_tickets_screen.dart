import 'package:flutter/material.dart';

import '../../services/support_service.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

/// The other half of the support system.
///
/// Raising a ticket already worked, but nothing in the app ever showed
/// the reply - so staff were answering into a void and the traveller
/// had no way of knowing anyone had read it.
///
/// Internal notes are absent here rather than hidden: the RLS policy on
/// ticket_messages does not return them to a traveller at all, so there
/// is nothing to filter client-side.
class MyTicketsScreen extends StatefulWidget {
  const MyTicketsScreen({super.key});

  @override
  State<MyTicketsScreen> createState() => _MyTicketsScreenState();
}

class _MyTicketsScreenState extends State<MyTicketsScreen> {
  List<Map<String, dynamic>> tickets = const [];

  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await SupportService.myTickets();

    if (!mounted) {
      return;
    }

    setState(() {
      tickets = rows;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const LookBar(),

      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          children: [
            const LookPageTitle(
              "Your tickets",
              hint: "Our team's replies come here.",
              padding: EdgeInsets.zero,
            ),

            const SizedBox(height: 20),

            if (loading)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (tickets.isEmpty)
              _empty()
            else
              for (final t in tickets)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _row(t),
                ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // ROW
  // ============================================================

  Widget _row(Map<String, dynamic> t) {
    final status = t["status"]?.toString() ?? "open";

    final (fg, bg) = _statusColours(context.look, status);

    return LookCard(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => _TicketThread(ticket: t)),
        );

        // The reply may have moved it to "Being looked at".
        _load();
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t["subject"]?.toString() ?? "Support ticket",
                  style: LookText.heading(19, color: context.look.ink),
                ),

                const SizedBox(height: 5),

                Text(
                  "${t["category"] ?? "General"} · "
                  "${_when(t["created_at"])}",
                  style: TextStyle(fontSize: 12.5, color: context.look.soft),
                ),
              ],
            ),
          ),

          const SizedBox(width: 10),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              SupportService.statusLabel(status),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty() {
    return const LookEmpty(
      icon: Icons.confirmation_number_outlined,
      title: "No tickets yet",
      hint:
          "If something goes wrong on a trip, raise a ticket and "
          "our team will answer here.",
    );
  }
}

// ============================================================
// THREAD
// ============================================================

class _TicketThread extends StatefulWidget {
  final Map<String, dynamic> ticket;

  const _TicketThread({required this.ticket});

  @override
  State<_TicketThread> createState() => _TicketThreadState();
}

class _TicketThreadState extends State<_TicketThread> {
  final TextEditingController replyController = TextEditingController();

  List<Map<String, dynamic>> messages = const [];

  bool loading = true;

  bool sending = false;

  String get _id => widget.ticket["id"]?.toString() ?? "";

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    replyController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final rows = await SupportService.messages(_id);

    if (!mounted) {
      return;
    }

    setState(() {
      messages = rows;
      loading = false;
    });
  }

  Future<void> _send() async {
    final body = replyController.text.trim();

    if (body.isEmpty) {
      return;
    }

    setState(() => sending = true);

    final ok = await SupportService.reply(ticketId: _id, body: body);

    if (!mounted) {
      return;
    }

    setState(() => sending = false);

    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Could not send. Check your connection.")),
      );
      return;
    }

    replyController.clear();

    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.ticket["status"]?.toString() ?? "open";

    final closed = status == "resolved" || status == "closed";

    return Scaffold(
      appBar: const LookBar(),

      body: Column(
        children: [
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          widget.ticket["subject"]?.toString() ?? "",
                          style: LookText.heading(
                            28,
                            color: context.look.ink,
                            height: 1.12,
                          ),
                        ),
                      ),

                      const SizedBox(height: 6),

                      Text(
                        "${widget.ticket["category"] ?? "General"} · "
                        "${SupportService.statusLabel(status)}",
                        style: LookText.hint(color: context.look.soft),
                      ),

                      const SizedBox(height: 18),

                      // The opening message is the ticket body itself.
                      _bubble(
                        from: "You",
                        body: widget.ticket["body"]?.toString() ?? "",
                        at: widget.ticket["created_at"],
                        mine: true,
                      ),

                      for (final m in messages)
                        _bubble(
                          from: m["from_staff"] == true ? "Support" : "You",
                          body: m["body"]?.toString() ?? "",
                          at: m["created_at"],
                          mine: m["from_staff"] != true,
                        ),

                      if (closed) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: context.look.success.withValues(
                              alpha: context.look.isDark ? 0.16 : 0.10,
                            ),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Text(
                            "This ticket is closed. Write below and it "
                            "reopens for the team.",
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.5,
                              color: context.look.success,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
          ),

          // --------------------------------------------------
          // REPLY
          // --------------------------------------------------
          Container(
            padding: EdgeInsets.fromLTRB(
              12,
              10,
              12,
              10 + MediaQuery.of(context).padding.bottom,
            ),
            decoration: BoxDecoration(
              color: context.look.surface,
              border: Border(top: BorderSide(color: context.look.rule)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: replyController,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: "Write a message…",
                      isDense: true,
                      filled: true,
                      fillColor: context.look.canvas,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                SizedBox(
                  height: 48,
                  width: 48,
                  child: ElevatedButton(
                    onPressed: sending ? null : _send,
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(48, 48),
                    ),
                    child: sending
                        ? SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: context.look.soft,
                            ),
                          )
                        : const Icon(Icons.arrow_upward, size: 20),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bubble({
    required String from,
    required String body,
    required Object? at,
    required bool mine,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: mine ? context.look.raised : context.look.wash,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "$from · ${_when(at)}",
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: mine ? context.look.soft : context.look.navy,
            ),
          ),

          const SizedBox(height: 5),

          Text(
            body,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.55,
              color: context.look.ink,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// SHARED HELPERS
// ============================================================

/// A status's colour and its tint: open in the danger red, being looked
/// at in amber, resolved in green, closed in grey.
(Color, Color) _statusColours(Look l, String status) {
  final fg = switch (status) {
    "in_progress" => l.isDark ? l.gold : const Color(0xFFB45309),
    "resolved" => l.success,
    "closed" => l.soft,
    _ => l.danger,
  };

  return (fg, fg.withValues(alpha: l.isDark ? 0.16 : 0.10));
}

String _when(Object? iso) {
  final parsed = DateTime.tryParse(iso?.toString() ?? "");

  if (parsed == null) {
    return "";
  }

  final diff = DateTime.now().difference(parsed.toLocal());

  if (diff.inMinutes < 1) return "just now";
  if (diff.inMinutes < 60) return "${diff.inMinutes}m ago";
  if (diff.inHours < 24) return "${diff.inHours}h ago";
  if (diff.inDays == 1) return "yesterday";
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

  return "${parsed.day} ${months[parsed.month - 1]}";
}
