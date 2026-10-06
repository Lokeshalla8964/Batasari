import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/squad_model.dart';
import '../../services/squad_service.dart';
import '../../services/support_service.dart';
import 'squad_expenses_screen.dart';
import 'trip_recap_screen.dart';
import '../../widgets/block_person.dart';
import '../../theme/glass_theme.dart';

/// Everything about one squad: who is in it, how to get people in,
/// and how to get out.
///
/// The screen this replaces showed "Hyderabad", "10 Aug 2026", "1 / 20"
/// and "Weekend trip to Hyderabad. Everyone is welcome!" for every
/// group, whatever it was actually for; listed members from a hardcoded
/// file; and answered "Report Group" with "Report submitted
/// successfully" while submitting nothing. Every value here now comes
/// from the squad itself, and the report files a real support ticket.
///
/// Pops with true when the caller's squad is gone (left or deleted), so
/// the chat behind it can close too.
class SquadInfoScreen extends StatefulWidget {
  const SquadInfoScreen({
    super.key,
    required this.squad,
    this.members = const [],
  });

  final Squad squad;
  final List<SquadMember> members;

  @override
  State<SquadInfoScreen> createState() => _SquadInfoScreenState();
}

class _SquadInfoScreenState extends State<SquadInfoScreen> {
  late Squad _squad = widget.squad;
  late List<SquadMember> _members = widget.members;
  bool _busy = false;

  bool get _isOwner => _squad.ownerId == SquadService.myUserId;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final results = await Future.wait([
      SquadService.members(_squad.id),
      SquadService.byId(_squad.id),
    ]);

    if (!mounted) return;

    setState(() {
      _members = results[0] as List<SquadMember>;
      _squad = (results[1] as Squad?) ?? _squad;
    });
  }

  void _snack(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  String _date(DateTime d) {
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

    return "${d.day} ${months[d.month - 1]} ${d.year}";
  }

  String? get _dates {
    final start = _squad.startDate;
    final end = _squad.endDate;

    if (start == null) return null;
    if (end == null || end == start) return _date(start);

    return "${_date(start)} – ${_date(end)}";
  }

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: _squad.inviteCode));
    _snack("Invite code copied");
  }

  Future<void> _shareInvite() async {
    final where = _squad.destination != null ? " to ${_squad.destination}" : "";

    await Share.share(
      "Join my Batasari squad \"${_squad.name}\"$where.\n\n"
      "Open Batasari → Chats → Join with code, and enter: "
      "${_squad.inviteCode}\n\n"
      "https://app.batasariapp.com",
    );
  }

  Future<void> _rename() async {
    final controller = TextEditingController(text: _squad.name);

    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Rename squad"),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 60,
          decoration: const InputDecoration(labelText: "Squad name"),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text("Save"),
          ),
        ],
      ),
    );

    controller.dispose();

    if (name == null || name.trim().isEmpty || !mounted) return;

    try {
      await SquadService.rename(_squad.id, name);
      await _refresh();
    } catch (_) {
      _snack("Could not rename the squad.");
    }
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: context.glass.danger,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(action),
          ),
        ],
      ),
    );

    return ok == true;
  }

  Future<void> _leave() async {
    final ok = await _confirm(
      _squad.isDirect ? "Leave conversation?" : "Leave squad?",
      "You will stop seeing its messages. Expenses you paid for stay on "
          "the squad's balance.",
      "Leave",
    );

    if (!ok || !mounted) return;

    setState(() => _busy = true);

    try {
      await SquadService.leave(_squad.id);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      _snack("Could not leave. Try again.");
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await _confirm(
      "Delete squad?",
      "This removes the squad, its chat and its expenses for everyone. "
          "It cannot be undone.",
      "Delete",
    );

    if (!ok || !mounted) return;

    setState(() => _busy = true);

    try {
      await SquadService.delete(_squad.id);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      _snack("Could not delete the squad.");
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Files a real support ticket. The old button said "submitted" and
  /// sent nothing, which is worse than no button: someone reporting
  /// harassment believed it had been heard.
  Future<void> _report() async {
    final controller = TextEditingController();

    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Report this squad"),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 4,
          decoration: const InputDecoration(
            hintText: "What happened? Our team reads every report.",
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text("Send report"),
          ),
        ],
      ),
    );

    controller.dispose();

    if (reason == null || reason.trim().isEmpty || !mounted) return;

    final ticket = await SupportService.raise(
      subject: "Squad report: ${_squad.name}",
      body: "Squad id: ${_squad.id}\n\n${reason.trim()}",
      category: "safety",
    );

    _snack(
      ticket != null
          ? "Report sent. You can follow it in My Support Tickets."
          : "Could not send the report. Try again, or contact support.",
    );
  }

  @override
  Widget build(BuildContext context) {
    final details = <(IconData, String, String)>[
      if (_squad.fromCity != null || _squad.destination != null)
        (
          Icons.route,
          "Route",
          [_squad.fromCity, _squad.destination].whereType<String>().join(" → "),
        ),
      if (_dates != null) (Icons.calendar_month, "Dates", _dates!),
      if (!_squad.isDirect)
        (Icons.people, "Members", "${_members.length} of ${_squad.maxMembers}"),
      if (_squad.description != null && _squad.description!.trim().isNotEmpty)
        (Icons.notes, "About", _squad.description!.trim()),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(_squad.isDirect ? "Conversation" : "Squad info"),
      ),
      body: AbsorbPointer(
        absorbing: _busy,
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              Center(
                child: CircleAvatar(
                  radius: 40,
                  backgroundColor: context.glass.chip,
                  child: Icon(
                    _squad.isDirect ? Icons.person : Icons.groups,
                    size: 40,
                    color: context.glass.brand,
                  ),
                ),
              ),

              const SizedBox(height: 12),

              if (!_squad.isDirect)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        _squad.name,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          color: context.glass.ink,
                        ),
                      ),
                    ),
                    if (_isOwner)
                      IconButton(
                        tooltip: "Rename",
                        onPressed: _rename,
                        icon: Icon(
                          Icons.edit,
                          size: 18,
                          color: context.glass.brand,
                        ),
                      ),
                  ],
                ),

              if (!_squad.isDirect)
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: context.glass.chip,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _squad.isPublic
                          ? (_squad.isOpenToJoin
                                ? "Public · anyone can join"
                                : "Public · invite only")
                          : "Private · invite only",
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.glass.brand,
                      ),
                    ),
                  ),
                ),

              const SizedBox(height: 18),

              if (details.isNotEmpty)
                _card(
                  Column(
                    children: [
                      for (final d in details)
                        ListTile(
                          dense: true,
                          leading: Icon(d.$1, color: context.glass.brand),
                          title: Text(
                            d.$2,
                            style: TextStyle(
                              fontSize: 12,
                              color: context.glass.ink2,
                            ),
                          ),
                          subtitle: Text(
                            d.$3,
                            style: TextStyle(
                              fontSize: 14.5,
                              color: context.glass.ink,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

              if (!_squad.isDirect) ...[
                const SizedBox(height: 14),
                _card(
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Invite code",
                          style: TextStyle(
                            fontSize: 12,
                            color: context.glass.ink2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                _squad.inviteCode,
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 4,
                                  color: context.glass.ink,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: "Copy",
                              onPressed: _copyCode,
                              icon: const Icon(Icons.copy),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: _shareInvite,
                            icon: const Icon(Icons.share, size: 18),
                            label: const Text("Share invite"),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                _card(
                  Column(
                    children: [
                      ListTile(
                        leading: Icon(
                          Icons.currency_rupee,
                          color: context.glass.brand,
                        ),
                        title: const Text("Split costs"),
                        subtitle: const Text("Who paid, who owes whom"),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => SquadExpensesScreen(squad: _squad),
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(
                          Icons.auto_awesome,
                          color: context.glass.brand,
                        ),
                        title: const Text("Trip recap"),
                        subtitle: const Text("A card to share after the trip"),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => TripRecapScreen(squad: _squad),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 18),

              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  _squad.isDirect ? "People" : "Members (${_members.length})",
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: context.glass.ink,
                  ),
                ),
              ),

              _card(
                Column(
                  children: [
                    if (_members.isEmpty)
                      Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          "Loading members…",
                          style: TextStyle(color: context.glass.ink2),
                        ),
                      ),
                    for (final m in _members)
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: context.glass.chip,
                          backgroundImage:
                              (m.imageUrl != null && m.imageUrl!.isNotEmpty)
                              ? NetworkImage(m.imageUrl!)
                              : null,
                          child: (m.imageUrl == null || m.imageUrl!.isEmpty)
                              ? Text(
                                  m.initials,
                                  style: TextStyle(
                                    color: context.glass.brand,
                                    fontWeight: FontWeight.w700,
                                  ),
                                )
                              : null,
                        ),
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(
                                m.userId == SquadService.myUserId
                                    ? "${m.displayName} (you)"
                                    : m.displayName,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (m.isPremium) ...[
                              const SizedBox(width: 6),
                              const _PremiumBadge(),
                            ],
                          ],
                        ),
                        subtitle: m.isOwner && !_squad.isDirect
                            ? const Text("Organiser")
                            : null,
                        trailing: m.userId == SquadService.myUserId
                            ? (m.isOwner && !_squad.isDirect
                                  ? Icon(Icons.star, color: context.glass.gold)
                                  : null)
                            : PopupMenuButton<String>(
                                tooltip: "More",
                                icon: m.isOwner && !_squad.isDirect
                                    ? Icon(
                                        Icons.star,
                                        color: context.glass.gold,
                                      )
                                    : const Icon(Icons.more_vert),
                                onSelected: (value) => value == "report"
                                    ? reportPerson(
                                        context,
                                        userId: m.userId,
                                        name: m.displayName,
                                        where:
                                            "${_squad.isDirect ? "conversation" : "squad ${_squad.name}"} (${_squad.id})",
                                      )
                                    : confirmAndBlock(
                                        context,
                                        userId: m.userId,
                                        name: m.displayName,
                                      ),
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: "report",
                                    child: Text("Report"),
                                  ),
                                  PopupMenuItem(
                                    value: "block",
                                    child: Text("Block"),
                                  ),
                                ],
                              ),
                      ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              _card(
                Column(
                  children: [
                    if (!_isOwner || _squad.isDirect)
                      ListTile(
                        leading: Icon(
                          Icons.exit_to_app,
                          color: context.glass.danger,
                        ),
                        title: Text(
                          _squad.isDirect
                              ? "Leave conversation"
                              : "Leave squad",
                          style: TextStyle(color: context.glass.danger),
                        ),
                        onTap: _leave,
                      ),
                    if (_isOwner && !_squad.isDirect)
                      ListTile(
                        leading: Icon(
                          Icons.delete_outline,
                          color: context.glass.danger,
                        ),
                        title: Text(
                          "Delete squad",
                          style: TextStyle(color: context.glass.danger),
                        ),
                        onTap: _delete,
                      ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(
                        Icons.flag_outlined,
                        color: context.glass.ink2,
                      ),
                      title: Text(
                        _squad.isDirect
                            ? "Report conversation"
                            : "Report squad",
                      ),
                      onTap: _report,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _card(Widget child) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.glass.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _PremiumBadge extends StatelessWidget {
  const _PremiumBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: context.glass.gold,
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Text(
        "PREMIUM",
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w900,
          color: Colors.white,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
