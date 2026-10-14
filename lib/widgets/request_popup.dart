import 'package:flutter/material.dart';

import '../models/profile_basics.dart';
import '../screens/chat/connections_screen.dart';
import '../screens/explore/companion_trip_detail_screen.dart';
import '../services/request_inbox.dart';
import '../theme/app_theme.dart';
import 'block_person.dart';
import 'network_photo.dart';

const _weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
const _months = [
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

/// "Sat 17 Oct".
String _day(DateTime d) =>
    "${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}";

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
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Not interested?"),
        content: Text(
          "We'll turn this down quietly - ${request.name} isn't told. "
          "You won't get any requests from them for 30 days.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Not interested"),
          ),
        ],
      ),
    );

    if (ok != true || !mounted) return;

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
            color: Colors.white,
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

  Widget _card(IncomingRequest r) {
    final facts = [
      if (r.age != null) "${r.age}",
      ?Gender.label(r.gender),
      ?r.homeCity,
    ].join(" · ");
    final busy = _busy == r.key;
    final error = _errors[r.key];

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 8, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                r.isTrip ? Icons.luggage_outlined : Icons.person_add_alt_1,
                size: 19,
                color: AppTheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  r.isTrip
                      ? "Wants to join your ${r.isPlan ? "plan" : "trip"}"
                      : "Wants to connect with you",
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primary,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: "More",
                icon: const Icon(Icons.more_vert, color: AppTheme.ink),
                onSelected: (choice) =>
                    choice == "quiet" ? _notInterested(r) : _block(r),
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: "quiet",
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.visibility_off_outlined),
                      title: Text("Not interested"),
                      subtitle: Text(
                        "Turn it down quietly. No requests from them for 30 days.",
                      ),
                    ),
                  ),
                  PopupMenuItem(
                    value: "block",
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.block, color: AppTheme.danger),
                      title: Text(
                        "Block",
                        style: TextStyle(color: AppTheme.danger),
                      ),
                      subtitle: Text("They can't see you or contact you."),
                    ),
                  ),
                ],
              ),
              IconButton(
                tooltip: "Close",
                onPressed: busy ? null : _closeAll,
                icon: const Icon(Icons.close),
              ),
            ],
          ),

          if (r.isTrip && r.trip != null)
            Padding(
              padding: const EdgeInsets.only(right: 12, bottom: 2),
              child: Row(
                children: [
                  const Icon(
                    Icons.place_outlined,
                    size: 16,
                    color: AppTheme.muted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      [
                        r.trip!,
                        if (r.tripDate != null) _day(r.tripDate!),
                      ].join(" · "),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppTheme.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 14),

          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Column(
              children: [
                NetworkPhoto(
                  url: r.photo,
                  width: 88,
                  height: 88,
                  radius: 44,
                  fallbackIcon: Icons.person_outline,
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        r.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ink,
                        ),
                      ),
                    ),
                    if (r.verified) ...[
                      const SizedBox(width: 5),
                      const Icon(Icons.verified, size: 19, color: Colors.green),
                    ],
                  ],
                ),
                if (facts.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    facts,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14.5,
                      color: AppTheme.muted,
                    ),
                  ),
                ],
                if (r.languages != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.translate,
                        size: 16,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          r.languages!,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppTheme.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (r.about != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryWash,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "About",
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.muted,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          r.about!,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                ],
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    error,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppTheme.danger,
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: ElevatedButton.icon(
                          onPressed: busy ? null : () => _answer(r, true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: busy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.check, size: 18),
                          label: const Text(
                            "Accept",
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: OutlinedButton.icon(
                          onPressed: busy ? null : () => _answer(r, false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.ink,
                            side: BorderSide(color: Colors.grey.shade400),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(Icons.close, size: 18),
                          label: const Text(
                            "Reject",
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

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
                          ? AppTheme.primary
                          : Colors.grey.shade300,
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
