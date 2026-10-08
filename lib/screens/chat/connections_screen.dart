import 'package:flutter/material.dart';

import '../../services/connect_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/connect_person_tile.dart';

/// Your connections - how many, and who - and the requests: ones people
/// sent you to accept or decline, and yours still waiting.
class ConnectionsScreen extends StatefulWidget {
  const ConnectionsScreen({super.key, this.requestsFirst = false});

  /// Opens on Requests rather than Connections.
  final bool requestsFirst;

  @override
  State<ConnectionsScreen> createState() => _ConnectionsScreenState();
}

class _ConnectionsScreenState extends State<ConnectionsScreen> {
  /// Null while loading.
  List<ConnectPerson>? _all;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);

    try {
      final all = await ConnectService.mine();
      if (mounted) setState(() => _all = all);
    } catch (_) {
      if (mounted) {
        setState(() {
          _all = const [];
          _error = "Couldn't load your connections. Pull down to try again.";
        });
      }
    }
  }

  void _changed(ConnectPerson person) {
    setState(() {
      final all = [...?_all];
      final i = all.indexWhere((p) => p.id == person.id);

      if (person.link == ConnectState.none) {
        if (i >= 0) all.removeAt(i);
      } else if (i >= 0) {
        all[i] = person;
      }

      _all = all;
    });
  }

  List<ConnectPerson> _where(ConnectState link) =>
      (_all ?? const []).where((p) => p.link == link).toList();

  Widget _list(List<Widget> children) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                _error!,
                style: const TextStyle(color: AppTheme.danger),
              ),
            ),
          ...children,
        ],
      ),
    );
  }

  Widget _empty(IconData icon, String title, String body) {
    return Padding(
      padding: const EdgeInsets.only(top: 40),
      child: Column(
        children: [
          Icon(icon, size: 52, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              height: 1.45,
              color: AppTheme.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10, top: 4),
    child: Text(
      text,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final connected = _where(ConnectState.connected);
    final received = _where(ConnectState.received);
    final sent = _where(ConnectState.sent);
    final loading = _all == null;

    return DefaultTabController(
      length: 2,
      initialIndex: widget.requestsFirst ? 1 : 0,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F8FC),
        appBar: AppBar(
          title: const Text("My connections"),
          bottom: TabBar(
            tabs: [
              Tab(
                text: loading
                    ? "Connections"
                    : "Connections (${connected.length})",
              ),
              Tab(text: loading ? "Requests" : "Requests (${received.length})"),
            ],
          ),
        ),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _list([
                    if (connected.isEmpty)
                      _empty(
                        Icons.people_outline,
                        "No connections yet",
                        "Find travellers going your way in Connect and tap "
                            "Connect. Once they accept, they're here.",
                      )
                    else ...[
                      _heading(
                        connected.length == 1
                            ? "1 connection"
                            : "${connected.length} connections",
                      ),
                      for (final p in connected)
                        ConnectPersonTile(
                          key: ValueKey("c-${p.id}"),
                          person: p,
                          onChanged: _changed,
                        ),
                    ],
                  ]),
                  _list([
                    if (received.isEmpty && sent.isEmpty)
                      _empty(
                        Icons.mark_email_unread_outlined,
                        "No requests",
                        "When someone asks to connect, you'll see it here - "
                            "and get a notification.",
                      ),
                    if (received.isNotEmpty) ...[
                      _heading("Asked you"),
                      for (final p in received)
                        ConnectPersonTile(
                          key: ValueKey("r-${p.id}"),
                          person: p,
                          showDecline: true,
                          onChanged: _changed,
                        ),
                    ],
                    if (sent.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _heading("You asked - waiting for a reply"),
                      for (final p in sent)
                        ConnectPersonTile(
                          key: ValueKey("s-${p.id}"),
                          person: p,
                          onChanged: _changed,
                        ),
                    ],
                  ]),
                ],
              ),
      ),
    );
  }
}
