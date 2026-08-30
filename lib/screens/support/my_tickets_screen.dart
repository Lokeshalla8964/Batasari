import 'package:flutter/material.dart';

import '../../services/support_service.dart';
import '../../theme/app_theme.dart';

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
      appBar: AppBar(title: const Text("Your tickets")),

      body: loading
          ? const Center(child: CircularProgressIndicator())
          : tickets.isEmpty
          ? _empty()
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                itemCount: tickets.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, i) => _row(tickets[i]),
              ),
            ),
    );
  }

  // ============================================================
  // ROW
  // ============================================================

  Widget _row(Map<String, dynamic> t) {
    final status = t["status"]?.toString() ?? "open";

    final (fg, bg) = _statusColours(status);

    return InkWell(
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => _TicketThread(ticket: t)),
        );

        // The reply may have moved it to "Being looked at".
        _load();
      },
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.line),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t["subject"]?.toString() ?? "Support ticket",
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                    ),
                  ),

                  const SizedBox(height: 4),

                  Text(
                    "${t["category"] ?? "General"} · "
                    "${_when(t["created_at"])}",
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.muted,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 10),

            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 9,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                SupportService.statusLabel(status),
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.confirmation_number_outlined,
              size: 56,
              color: Colors.grey.shade400,
            ),

            const SizedBox(height: 14),

            const Text(
              "No tickets yet",
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: AppTheme.ink,
              ),
            ),

            const SizedBox(height: 8),

            const Text(
              "If something goes wrong on a trip, raise a ticket and "
              "our team will answer here.",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: AppTheme.muted,
              ),
            ),
          ],
        ),
      ),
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
        const SnackBar(
          content: Text("Could not send. Check your connection."),
        ),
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
      appBar: AppBar(title: const Text("Ticket")),

      body: Column(
        children: [
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    children: [
                      Text(
                        widget.ticket["subject"]?.toString() ?? "",
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ink,
                        ),
                      ),

                      const SizedBox(height: 14),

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
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Text(
                            "This ticket is closed. Write below and it "
                            "reopens for the team.",
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.5,
                              color: Color(0xFF166534),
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
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppTheme.line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: replyController,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: "Write a message…",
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
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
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
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: mine ? const Color(0xFFF3F4F6) : const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(14),
        border: mine
            ? null
            : Border.all(color: const Color(0xFFDBEAFE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "$from · ${_when(at)}",
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: mine ? AppTheme.muted : const Color(0xFF1D4ED8),
            ),
          ),

          const SizedBox(height: 5),

          Text(
            body,
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.55,
              color: AppTheme.ink,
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

(Color, Color) _statusColours(String status) {
  switch (status) {
    case "in_progress":
      return (const Color(0xFFB45309), const Color(0xFFFEF3C7));
    case "resolved":
      return (const Color(0xFF166534), const Color(0xFFECFDF5));
    case "closed":
      return (const Color(0xFF475569), const Color(0xFFF1F5F9));
    default:
      return (const Color(0xFFDC2626), const Color(0xFFFEE2E2));
  }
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
    "Jan", "Feb", "Mar", "Apr", "May", "Jun",
    "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
  ];

  return "${parsed.day} ${months[parsed.month - 1]}";
}
