import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/squad_model.dart';
import '../../services/squad_service.dart';
import '../../widgets/join_squad_sheet.dart';
import '../groups/create_group_screen.dart';
import '../groups/squad_chat_screen.dart';
import '../notifications/notifications_screen.dart';
import '../../widgets/glass/glass.dart';
import '../../services/verified_gate.dart';

/// Every conversation the traveller is part of.
///
///   Squads    the trip groups they are in
///   Discover  public squads they could join
///   Personal  one-to-one conversations
///
/// All three used to read an in-memory list that emptied whenever the
/// app closed, so a group created yesterday was simply gone, and the
/// Personal tab could never show anything at all. Everything here is
/// now read from Supabase, and a direct message is a two-person squad -
/// one chat system, not two.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  final TextEditingController _search = TextEditingController();

  List<Squad> _mine = const [];
  List<Squad> _public = const [];
  bool _loading = true;

  /// The other person in each direct conversation, by squad id -
  /// fetched once per conversation, since a direct squad's title is
  /// whoever you are talking to.
  final Map<String, String> _directNames = {};

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final results = await Future.wait([
      SquadService.mySquads(),
      SquadService.publicSquads(),
    ]);

    if (!mounted) return;

    setState(() {
      _mine = results[0];
      _public = results[1];
      _loading = false;
    });

    for (final s in _mine.where((s) => s.isDirect)) {
      if (_directNames.containsKey(s.id)) continue;

      SquadService.members(s.id).then((members) {
        if (!mounted) return;

        final other = members.where((m) => m.userId != SquadService.myUserId);

        setState(() {
          _directNames[s.id] = other.isEmpty
              ? "Conversation"
              : other.first.displayName;
        });
      });
    }
  }

  bool _matches(String text) {
    final q = _search.text.trim().toLowerCase();

    return q.isEmpty || text.toLowerCase().contains(q);
  }

  Future<void> _open(Squad squad) async {
    await SquadChatScreen.open(context, squad);

    if (mounted) _load();
  }

  Future<void> _create() async {
    if (!await VerifiedGate.ensureVerified(context) || !mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreateGroupScreen()),
    );

    if (mounted) _load();
  }

  Future<void> _joinWithCode() async {
    if (!await VerifiedGate.ensureVerified(context) || !mounted) return;

    final id = await JoinSquadSheet.show(context);

    if (id == null || !mounted) return;

    final squad = await SquadService.byId(id);

    await _load();

    if (squad != null && mounted) {
      _tabs.animateTo(0);
      _open(squad);
    }
  }

  Future<void> _joinOpen(Squad squad) async {
    if (!await VerifiedGate.ensureVerified(context) || !mounted) return;

    try {
      await SquadService.joinOpen(squad.id);
      await _load();

      if (mounted) _open(squad);
    } on PostgrestException catch (e) {
      if (!mounted || await VerifiedGate.handleConnectError(context, e)) {
        return;
      }
      _snack(e.message);
    } catch (_) {
      _snack("Could not join. Try again.");
    }
  }

  void _snack(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          "Chats",
          style: GlassTheme.heading(26, color: context.glass.ink),
        ),
        actions: [
          IconButton(
            tooltip: "Notifications",
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NotificationsScreen()),
            ),
            icon: const Icon(Icons.notifications_none),
          ),
          GlassMenu<String>(
            onSelected: (value) {
              if (value == "join") _joinWithCode();
              if (value == "create") _create();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: "join", child: Text("Join with code")),
              PopupMenuItem(value: "create", child: Text("Create a squad")),
            ],
          ),
        ],
      ),
      floatingActionButton: Padding(
        // Lifted above the floating tab bar, which this page runs on
        // under; the safe area below it is already allowed for.
        padding: EdgeInsets.only(
          bottom:
              (MediaQuery.paddingOf(context).bottom -
                      MediaQuery.viewPaddingOf(context).bottom)
                  .clamp(0.0, double.infinity),
        ),
        child: GlassButton.icon(
          onPressed: _create,
          icon: const Icon(Icons.group_add),
          label: const Text("Create squad"),
        ),
      ),
      body: Column(
        children: [
          Rise(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: TextField(
                controller: _search,
                decoration: InputDecoration(
                  hintText: "Search chats",
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: context.glass.glass,
                  contentPadding: const EdgeInsets.symmetric(vertical: 17),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: BorderSide(color: context.glass.glassLine),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: BorderSide(color: context.glass.glassLine),
                  ),
                ),
              ),
            ),
          ),
          // The same three tabs on a glass track, driven by the same
          // controller.
          Rise(
            index: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SlidingSegment(
                controller: _tabs,
                labels: const ["Squads", "Discover", "Personal"],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
                    controller: _tabs,
                    children: [_squadsTab(), _discoverTab(), _personalTab()],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _squadsTab() {
    final squads = _mine
        .where((s) => !s.isDirect)
        .where((s) => _matches("${s.name} ${s.destination ?? ""}"))
        .toList();

    if (squads.isEmpty) {
      return _empty(
        icon: Icons.groups_outlined,
        title: "No squads yet",
        body:
            "Create one for your next trip, join a friend's with their "
            "invite code, or join a trip in Connect - accepted trips "
            "become a squad automatically.",
        action: TextButton(
          onPressed: _joinWithCode,
          child: const Text("Join with code"),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: EdgeInsets.only(
          top: 4,
          bottom: 90 + MediaQuery.paddingOf(context).bottom,
        ),
        itemCount: squads.length,
        itemBuilder: (_, i) => _squadTile(squads[i], mine: true),
      ),
    );
  }

  Widget _discoverTab() {
    final myIds = _mine.map((s) => s.id).toSet();
    final squads = _public
        .where((s) => _matches("${s.name} ${s.destination ?? ""}"))
        .toList();

    if (squads.isEmpty) {
      return _empty(
        icon: Icons.travel_explore,
        title: "No public squads yet",
        body:
            "Public squads anyone can see will show up here. Create one "
            "and it will be the first.",
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: EdgeInsets.only(
          top: 4,
          bottom: 90 + MediaQuery.paddingOf(context).bottom,
        ),
        itemCount: squads.length,
        itemBuilder: (_, i) =>
            _squadTile(squads[i], mine: myIds.contains(squads[i].id)),
      ),
    );
  }

  Widget _personalTab() {
    final directs = _mine
        .where((s) => s.isDirect)
        .where((s) => _matches(_directNames[s.id] ?? ""))
        .toList();

    if (directs.isEmpty) {
      return _empty(
        icon: Icons.forum_outlined,
        title: "No conversations yet",
        body:
            "Open a traveller's profile from Connect and tap Message to "
            "start one.",
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: EdgeInsets.only(
          top: 4,
          bottom: 90 + MediaQuery.paddingOf(context).bottom,
        ),
        itemCount: directs.length,
        itemBuilder: (_, i) {
          final s = directs[i];
          final name = _directNames[s.id] ?? "…";

          return _tile(
            leading: CircleAvatar(
              radius: 24,
              backgroundColor: context.glass.skyWash,
              child: Text(
                name.isEmpty ? "?" : name[0].toUpperCase(),
                style: TextStyle(
                  color: context.glass.sky,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            title: name,
            subtitle: "Direct message",
            onTap: () => _open(s),
          );
        },
      ),
    );
  }

  String? _dateLabel(Squad s) {
    final d = s.startDate;

    if (d == null) return null;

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

    return "${d.day} ${months[d.month - 1]}";
  }

  Widget _squadTile(Squad s, {required bool mine}) {
    final parts = [
      if (s.destination != null) s.destination!,
      if (_dateLabel(s) != null) _dateLabel(s)!,
      if (!mine) (s.isOpenToJoin ? "Open to join" : "Invite only"),
      if (mine && !s.isPublic) "Private",
    ];

    Widget? trailing;

    if (!mine) {
      trailing = s.isOpenToJoin
          ? GlassButton(
              onPressed: () => _joinOpen(s),
              tone: GlassTone.navy,
              small: true,
              child: const Text("Join"),
            )
          : Tooltip(
              message: "Ask the organiser for the invite code",
              child: Icon(Icons.lock_outline, color: context.glass.ink2),
            );
    }

    return _tile(
      leading: CircleAvatar(
        radius: 24,
        backgroundColor: context.glass.skyWash,
        child: Icon(
          s.isPublic ? Icons.groups : Icons.lock,
          color: context.glass.sky,
        ),
      ),
      title: s.name,
      subtitle: parts.join(" · "),
      trailing: trailing ?? const Icon(Icons.chevron_right),
      onTap: mine
          ? () => _open(s)
          : (s.isOpenToJoin ? () => _joinOpen(s) : null),
    );
  }

  Widget _tile({
    required Widget leading,
    required String title,
    required String subtitle,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
      child: PressScale(
        enabled: onTap != null,
        child: GlassSurface(
          radius: 22,
          soft: true,
          child: Material(
            type: MaterialType.transparency,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 4,
              ),
              leading: leading,
              title: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GlassTheme.heading(17, color: context.glass.ink),
              ),
              subtitle: subtitle.isEmpty
                  ? null
                  : Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.glass.ink2,
                      ),
                    ),
              trailing: trailing,
              onTap: onTap,
            ),
          ),
        ),
      ),
    );
  }

  Widget _empty({
    required IconData icon,
    required String title,
    required String body,
    Widget? action,
  }) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.only(
          top: 28,
          bottom: 90 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          GlassEmpty(icon: icon, title: title, body: body, action: action),
        ],
      ),
    );
  }
}
