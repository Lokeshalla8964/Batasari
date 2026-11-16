import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/squad_model.dart';
import '../../services/squad_service.dart';
import '../../services/support_service.dart';
import 'squad_expenses_screen.dart';
import 'trip_recap_screen.dart';
import '../../widgets/block_person.dart';
import '../../theme/look.dart';
import '../../theme/place_colours.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';
import '../../widgets/place_image.dart';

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
              backgroundColor: context.look.danger,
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
    final l = context.look;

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
      backgroundColor: l.canvas,
      appBar: const LookBar(),
      body: AbsorbPointer(
        absorbing: _busy,
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
            children: [
              if (_squad.isDirect)
                const LookPageTitle("Conversation", padding: EdgeInsets.zero)
              else
                _hero(),

              if (details.isNotEmpty) ...[
                const SizedBox(height: 16),
                LookCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      for (var i = 0; i < details.length; i++) ...[
                        if (i > 0) const SizedBox(height: 16),
                        LookFact(
                          icon: details[i].$1,
                          label: details[i].$2,
                          value: details[i].$3,
                        ),
                      ],
                    ],
                  ),
                ),
              ],

              if (!_squad.isDirect) ...[
                // -------------------------------------------------
                // INVITE
                // -------------------------------------------------
                const LookSection(
                  title: "Invite friends",
                  padding: EdgeInsets.only(top: 30),
                ),
                const SizedBox(height: 14),
                LookCard(
                  padding: const EdgeInsets.fromLTRB(18, 16, 12, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const CapsLabel("Invite code"),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              _squad.inviteCode,
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 5,
                                color: l.ink,
                              ),
                            ),
                          ),
                          LookRoundButton(
                            icon: Icons.copy_rounded,
                            tooltip: "Copy",
                            onPressed: _copyCode,
                          ),
                          const SizedBox(width: 6),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ElevatedButton.icon(
                          onPressed: _shareInvite,
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                          ),
                          icon: const Icon(Icons.share, size: 18),
                          label: const Text("Share invite"),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                LookRowGroup(
                  children: [
                    LookRow(
                      icon: Icons.currency_rupee,
                      title: "Split costs",
                      subtitle: "Who paid, who owes whom",
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SquadExpensesScreen(squad: _squad),
                        ),
                      ),
                    ),
                    LookRow(
                      icon: Icons.auto_awesome,
                      title: "Trip recap",
                      subtitle: "A card to share after the trip",
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => TripRecapScreen(squad: _squad),
                        ),
                      ),
                    ),
                  ],
                ),
              ],

              // -------------------------------------------------
              // MEMBERS
              // -------------------------------------------------
              LookSection(
                title: _squad.isDirect ? "People" : "Members",
                hint: _squad.isDirect
                    ? null
                    : "${_members.length} of ${_squad.maxMembers}",
                padding: const EdgeInsets.only(top: 30),
              ),
              const SizedBox(height: 14),

              LookCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    if (_members.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          "Loading members…",
                          style: TextStyle(color: l.soft),
                        ),
                      ),
                    for (var i = 0; i < _members.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          indent: 70,
                          endIndent: 16,
                          color: l.rule,
                        ),
                      _memberRow(_members[i]),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 22),

              LookRowGroup(
                children: [
                  if (!_isOwner || _squad.isDirect)
                    LookRow(
                      icon: Icons.exit_to_app,
                      title: _squad.isDirect
                          ? "Leave conversation"
                          : "Leave squad",
                      danger: true,
                      onTap: _leave,
                    ),
                  if (_isOwner && !_squad.isDirect)
                    LookRow(
                      icon: Icons.delete_outline,
                      title: "Delete squad",
                      danger: true,
                      onTap: _delete,
                    ),
                  LookRow(
                    icon: Icons.flag_outlined,
                    iconColor: l.soft,
                    title: _squad.isDirect
                        ? "Report conversation"
                        : "Report squad",
                    onTap: _report,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The squad's place photo melting into the place's colour, with its
  /// name, who can join, and Rename for the organiser.
  Widget _hero() {
    final place = _squad.destination ?? _squad.name;
    final colour = placeColour(PlaceImage.guideFor(place)?.name ?? place);

    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: ColoredBox(
        color: colour,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 150,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PlaceImage(place: place, height: 150),
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0.45, 1],
                          colors: [colour.withValues(alpha: 0), colour],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CapsLabel(
                    _squad.isPublic
                        ? (_squad.isOpenToJoin
                              ? "Public · anyone can join"
                              : "Public · invite only")
                        : "Private · invite only",
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Flexible(
                        child: Semantics(
                          header: true,
                          child: Text(
                            _squad.name,
                            style: LookText.heading(
                              30,
                              color: Colors.white,
                              height: 1.05,
                            ),
                          ),
                        ),
                      ),
                      if (_isOwner)
                        IconButton(
                          tooltip: "Rename",
                          onPressed: _rename,
                          icon: const Icon(
                            Icons.edit,
                            size: 19,
                            color: Colors.white,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _memberRow(SquadMember m) {
    final l = context.look;
    final you = m.userId == SquadService.myUserId;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
      child: Row(
        children: [
          LookAvatar(name: m.displayName, photo: m.imageUrl, radius: 20),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        you ? "${m.displayName} (you)" : m.displayName,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: l.ink,
                        ),
                      ),
                    ),
                    if (m.isPremium) ...[
                      const SizedBox(width: 6),
                      const _PremiumBadge(),
                    ],
                  ],
                ),
                if (m.isOwner && !_squad.isDirect) ...[
                  const SizedBox(height: 2),
                  Text(
                    "Organiser",
                    style: TextStyle(fontSize: 13, color: l.soft),
                  ),
                ],
              ],
            ),
          ),
          if (you)
            (m.isOwner && !_squad.isDirect
                ? Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Icon(Icons.star, color: l.gold),
                  )
                : const SizedBox.shrink())
          else
            PopupMenuButton<String>(
              tooltip: "More",
              icon: m.isOwner && !_squad.isDirect
                  ? Icon(Icons.star, color: l.gold)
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
                PopupMenuItem(value: "report", child: Text("Report")),
                PopupMenuItem(value: "block", child: Text("Block")),
              ],
            ),
        ],
      ),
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
        color: context.look.gold,
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Text(
        "PREMIUM",
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: Colors.white,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
