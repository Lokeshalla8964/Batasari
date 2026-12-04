import 'package:flutter/material.dart';

import '../../services/connect_service.dart';
import '../../services/request_inbox.dart';
import '../../widgets/block_person.dart';
import '../../widgets/connect_person_tile.dart';
import '../../widgets/request_card.dart';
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

  /// People asking to connect, with what the request card shows about
  /// them - photo, age, languages, About (Lokesh's notebook, 4 Dec 2026:
  /// accept "by this type" of card, Accept | Decline, Report and Block).
  /// Empty on an older server: the plain rows stand in.
  List<IncomingRequest> _asked = const [];

  /// The card being answered, and a sentence on one that didn't go
  /// through.
  String? _busy;
  final Map<String, String> _errors = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);

    try {
      final (all, waiting) = await (
        ConnectService.mine(),
        RequestInbox.waiting(includeLater: true),
      ).wait;
      if (mounted) {
        setState(() {
          _all = all;
          _asked = [
            for (final r in waiting)
              if (!r.isTrip) r,
          ];
        });
      }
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

  void _say(String text) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _answer(IncomingRequest request, bool accept) async {
    setState(() {
      _busy = request.key;
      _errors.remove(request.key);
    });

    final problem = await RequestInbox.answer(request, accept: accept);
    if (!mounted) return;

    setState(() => _busy = null);

    if (problem != null) {
      setState(() => _errors[request.key] = problem);
      return;
    }

    if (accept) _say("You're connected with ${request.name}.");
    await _load();
  }

  Future<void> _notInterested(IncomingRequest request) async {
    if (!await confirmNotInterested(context, request.name) || !mounted) {
      return;
    }

    setState(() => _busy = request.key);
    final problem = await RequestInbox.notInterested(request);
    if (!mounted) return;
    setState(() => _busy = null);

    if (problem != null) {
      setState(() => _errors[request.key] = problem);
      return;
    }

    await _load();
  }

  Future<void> _block(IncomingRequest request) async {
    final blocked = await confirmAndBlock(
      context,
      userId: request.userId,
      name: request.name,
    );

    if (blocked && mounted) await _load();
  }

  Widget _askedCard(IncomingRequest r) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: DecoratedBox(
        decoration: context.look.card(radius: 22),
        // The card ends at its buttons here; on the pop-up, See all and
        // Later come under them.
        child: Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: RequestCard(
            request: r,
            busy: _busy == r.key,
            error: _errors[r.key],
            onAccept: () => _answer(r, true),
            onDecline: () => _answer(r, false),
            onNotInterested: () => _notInterested(r),
            onReport: () => reportPerson(
              context,
              userId: r.userId,
              name: r.name,
              where: "request to connect",
            ),
            onBlock: () => _block(r),
          ),
        ),
      ),
    );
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

    // The cards when the server sends who's asking; the plain rows when
    // it can't (an older server), so a request never goes missing.
    final askedCount = _asked.isNotEmpty ? _asked.length : received.length;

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
                  loading ? "Requests" : "Requests ($askedCount)",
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
                          if (askedCount == 0 && sent.isEmpty)
                            _empty(
                              Icons.mark_email_unread_outlined,
                              "No requests",
                              "When someone asks to connect, you'll see it here - "
                                  "and get a notification.",
                            ),
                          if (_asked.isNotEmpty) ...[
                            _heading("Asked you"),
                            for (final r in _asked) _askedCard(r),
                          ] else if (received.isNotEmpty) ...[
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
                              first: askedCount == 0,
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
