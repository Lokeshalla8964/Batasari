import 'package:flutter/material.dart';

import '../../services/connect_service.dart';
import '../../widgets/connect_person_tile.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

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
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                _error!,
                style: TextStyle(color: context.look.danger),
              ),
            ),
          ...children,
        ],
      ),
    );
  }

  Widget _empty(IconData icon, String title, String body) {
    return LookEmpty(icon: icon, title: title, hint: body);
  }

  /// A part of the list, as a section: the first without a hairline.
  Widget _heading(String text, {bool first = true}) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: LookSection(
      title: text,
      rule: !first,
      size: 22,
      padding: EdgeInsets.only(top: first ? 18 : 16),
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
        backgroundColor: context.look.canvas,
        appBar: const LookBar(),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LookPageTitle(
              "My connections",
              padding: EdgeInsets.symmetric(horizontal: 20),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
              child: LookPillTabs(
                tabs: [
                  loading ? "Connections" : "Connections (${connected.length})",
                  loading ? "Requests" : "Requests (${received.length})",
                ],
              ),
            ),
            Expanded(
              child: loading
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
                                // Their card pops up (Lokesh, 22 Oct 2026).
                                openAsCard: true,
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
                            _heading(
                              "You asked - waiting for a reply",
                              first: received.isEmpty,
                            ),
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
          ],
        ),
      ),
    );
  }
}
