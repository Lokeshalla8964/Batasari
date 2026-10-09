import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/squad_model.dart';
import '../../services/squad_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/join_squad_sheet.dart';
import '../groups/create_group_screen.dart';
import '../groups/squad_chat_screen.dart';
import '../notifications/notifications_screen.dart';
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
        title: const Text(
          "Chats",
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 26),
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
          PopupMenuButton<String>(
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(Icons.group_add),
        label: const Text("Create squad"),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(15, 12, 15, 10),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                hintText: "Search chats",
                prefixIcon: const Icon(Icons.search),
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                borderRadius: BorderRadius.circular(30),
              ),
              child: TabBar(
                controller: _tabs,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                indicator: BoxDecoration(
                  color: AppTheme.primary,
                  borderRadius: BorderRadius.circular(30),
                ),
                labelColor: Colors.white,
                unselectedLabelColor: AppTheme.ink,
                tabs: const [
                  Tab(text: "Squads"),
                  Tab(text: "Discover"),
                  Tab(text: "Personal"),
                ],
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
        padding: const EdgeInsets.only(bottom: 90),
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
        padding: const EdgeInsets.only(bottom: 90),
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
        padding: const EdgeInsets.only(bottom: 90),
        itemCount: directs.length,
        itemBuilder: (_, i) {
          final s = directs[i];
          final name = _directNames[s.id] ?? "…";

          return _tile(
            leading: CircleAvatar(
              radius: 24,
              backgroundColor: AppTheme.primaryWash,
              child: Text(
                name.isEmpty ? "?" : name[0].toUpperCase(),
                style: const TextStyle(
                  color: AppTheme.primary,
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
          ? ElevatedButton(
              onPressed: () => _joinOpen(s),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              child: const Text("Join"),
            )
          : const Tooltip(
              message: "Ask the organiser for the invite code",
              child: Icon(Icons.lock_outline, color: AppTheme.muted),
            );
    }

    return _tile(
      leading: CircleAvatar(
        radius: 24,
        backgroundColor: AppTheme.primaryWash,
        // A group, private or not - "Private" is in the line below. A
        // lock here read as a chat you couldn't open (Lokesh, 10 Oct
        // 2026).
        child: const Icon(Icons.groups, color: AppTheme.primary),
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
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 15, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.line),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        leading: leading,
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: subtitle.isEmpty
            ? null
            : Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
              ),
        trailing: trailing,
        onTap: onTap,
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
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 60, 32, 32),
            child: Column(
              children: [
                Icon(icon, size: 50, color: Colors.grey.shade400),
                const SizedBox(height: 14),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: Colors.grey.shade600,
                  ),
                ),
                if (action != null) ...[const SizedBox(height: 10), action],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
