import 'package:flutter/material.dart';

import '../screens/chat/connections_screen.dart';
import '../screens/explore/companion_trip_detail_screen.dart';
import '../services/request_inbox.dart';
import 'block_person.dart';
import 'request_card.dart';
import '../theme/look.dart';

/// A waiting request floats up as a card in the middle of the screen,
/// with the page dimmed behind it (Lokesh's list, item 2): who is
/// asking - photo, name, Verified tick, age, gender, city, languages and
/// About - and Accept or Reject. Swipe sideways for the next one. The ⋮
/// menu has Not interested (turned down quietly; no requests of any
/// kind from them for 30 days) and Block.
///
/// Later puts off the card on screen; the ✕ puts off all of them. Either
/// way they never float up again - they wait in Connect > Requests, or
/// on the trip's page.
class RequestPopup extends StatefulWidget {
  const RequestPopup({super.key, required this.requests});

  final List<IncomingRequest> requests;

  /// Open now; the next check waits until it's closed.
  static bool showing = false;

  /// The app tour sets this while it runs, so the two never overlap.
  static final ValueNotifier<bool> paused = ValueNotifier(false);

  static DateTime? _lastCheck;

  /// Looks for waiting requests and shows the card when there are any.
  /// Checks at most every [gap], and only when [context]'s screen is the
  /// one on top - never over another page, a dialog or the tour.
  static Future<void> check(
    BuildContext context, {
    Duration gap = const Duration(seconds: 20),
  }) async {
    if (showing || paused.value) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;

    final now = DateTime.now();
    final last = _lastCheck;
    if (last != null && now.difference(last) < gap) return;
    _lastCheck = now;

    final requests = await RequestInbox.waiting();
    if (requests.isEmpty || !context.mounted) return;
    if (showing || paused.value) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;

    await _present(context, requests);
  }

  /// From a tapped notification: every waiting request, the one it was
  /// about first - even one put off with Later.
  static Future<void> openFor(BuildContext context, {String? key}) async {
    if (showing) return;

    final requests = await RequestInbox.waiting(includeLater: true);
    if (requests.isEmpty || !context.mounted || showing) return;

    final first = requests.where((r) => r.key == key);
    await _present(context, [...first, ...requests.where((r) => r.key != key)]);
  }

  static Future<void> _present(
    BuildContext context,
    List<IncomingRequest> requests,
  ) async {
    showing = true;
    try {
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: false,
        barrierLabel: "Requests",
        barrierColor: Colors.black.withValues(alpha: 0.55),
        transitionDuration: const Duration(milliseconds: 220),
        transitionBuilder: (context, animation, _, child) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween(begin: 0.96, end: 1.0).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            ),
            child: child,
          ),
        ),
        pageBuilder: (_, _, _) => RequestPopup(requests: requests),
      );
    } finally {
      showing = false;
    }
  }

  @override
  State<RequestPopup> createState() => _RequestPopupState();
}

class _RequestPopupState extends State<RequestPopup> {
  late final List<IncomingRequest> _requests = [...widget.requests];
  final _pages = PageController();
  int _page = 0;

  /// The card being answered, so its buttons wait.
  String? _busy;

  /// A sentence on the card when an answer didn't go through.
  final Map<String, String> _errors = {};

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  IncomingRequest get _current =>
      _requests[_page.clamp(0, _requests.length - 1)];

  /// Takes [request] off the stack; closes when none are left.
  void _remove(IncomingRequest request, {String? userIdToo}) {
    setState(() {
      _requests.removeWhere(
        (r) =>
            r.key == request.key ||
            (userIdToo != null && r.userId == userIdToo),
      );
      if (_page >= _requests.length) _page = _requests.length - 1;
    });

    if (_requests.isEmpty) {
      Navigator.pop(context);
      return;
    }

    if (_pages.hasClients) {
      _pages.jumpToPage(_page.clamp(0, _requests.length - 1));
    }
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

    if (accept) {
      _say(
        request.isTrip
            ? "${request.name} is in - say hi in the squad chat."
            : "You're connected with ${request.name}.",
      );
    }

    _remove(request);
  }

  Future<void> _notInterested(IncomingRequest request) async {
    final ok = await confirmNotInterested(context, request.name);

    if (!ok || !mounted) return;

    setState(() => _busy = request.key);
    final problem = await RequestInbox.notInterested(request);
    if (!mounted) return;
    setState(() => _busy = null);

    if (problem != null) {
      setState(() => _errors[request.key] = problem);
      return;
    }

    _remove(request, userIdToo: request.userId);
  }

  Future<void> _report(IncomingRequest request) => reportPerson(
    context,
    userId: request.userId,
    name: request.name,
    where: request.isTrip
        ? "request to join ${request.trip ?? "a trip"}"
        : "request to connect",
  );

  Future<void> _block(IncomingRequest request) async {
    final blocked = await confirmAndBlock(
      context,
      userId: request.userId,
      name: request.name,
    );

    if (blocked && mounted) _remove(request, userIdToo: request.userId);
  }

  /// Later: this card never floats up again.
  Future<void> _later() async {
    final request = _current;
    await RequestInbox.later([request]);
    if (mounted) _remove(request);
  }

  /// ✕: none of these float up again.
  Future<void> _closeAll() async {
    await RequestInbox.later(_requests);
    if (mounted) Navigator.pop(context);
  }

  /// See all: the full list, where they wait anyway.
  Future<void> _seeAll() async {
    final request = _current;
    final navigator = Navigator.of(context);

    await RequestInbox.later(_requests);
    navigator.pop();

    navigator.push(
      MaterialPageRoute(
        builder: (_) => request.isTrip && request.tripId != null
            ? CompanionTripDetailScreen(tripId: request.tripId!)
            : const ConnectionsScreen(requestsFirst: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final height = MediaQuery.sizeOf(context).height;

    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: width < 440 ? width - 32 : 400,
            maxHeight: height - 64,
          ),
          child: Material(
            color: context.look.surface,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: _requests.length == 1
                      ? SingleChildScrollView(child: _card(_requests.first))
                      : SizedBox(
                          height: 440,
                          child: PageView.builder(
                            controller: _pages,
                            itemCount: _requests.length,
                            onPageChanged: (i) => setState(() => _page = i),
                            itemBuilder: (_, i) => SingleChildScrollView(
                              child: _card(_requests[i]),
                            ),
                          ),
                        ),
                ),
                _footer(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(IncomingRequest r) => RequestCard(
    request: r,
    busy: _busy == r.key,
    error: _errors[r.key],
    onAccept: () => _answer(r, true),
    onDecline: () => _answer(r, false),
    onNotInterested: () => _notInterested(r),
    onReport: () => _report(r),
    onBlock: () => _block(r),
    onClose: _closeAll,
  );

  Widget _footer() {
    final many = _requests.length > 1;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      child: Column(
        children: [
          if (many)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _requests.length && i < 8; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _page ? 18 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: i == _page
                          ? context.look.navy
                          : context.look.faint,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
              ],
            ),
          Row(
            children: [
              TextButton(
                onPressed: _seeAll,
                child: Text(
                  many
                      ? "${_page + 1} of ${_requests.length} · See all"
                      : "See all",
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: _busy != null ? null : _later,
                child: const Text(
                  "Later",
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
