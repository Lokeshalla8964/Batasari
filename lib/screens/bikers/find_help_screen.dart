import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../routing/app_routes.dart';
import '../../services/auth_service.dart';
import '../../services/live_location_service.dart';
import '../../services/rider_help_service.dart';
import '../../services/verified_gate.dart';
import '../../theme/look.dart';
import '../../widgets/block_person.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';
import '../../widgets/trip_safety.dart';
import 'ride_card.dart';
import 'rider_help_parts.dart';

/// Find help (Lokesh's notebook, 4 Dec 2026): a rider stuck on a ride
/// picks what's wrong - Petrol, Repair or Trouble - and sees the pumps,
/// repair shops, or police and hospitals near them, with Directions and
/// Call. They can ask Verified riders within 10 km who help others: the
/// first to say yes comes, and they can chat until it's sorted.
///
/// Trouble puts Call 112 and the emergency-contacts message first. All
/// of it but asking riders works signed out: help near you is never
/// behind an account.
class FindHelpScreen extends StatefulWidget {
  const FindHelpScreen({super.key, this.problem});

  /// Chosen already - "ask again" after a request ended.
  final HelpProblem? problem;

  @override
  State<FindHelpScreen> createState() => _FindHelpScreenState();
}

class _FindHelpScreenState extends State<FindHelpScreen> {
  HelpProblem? _problem;
  MyHelpRequest? _request;
  (double, double)? _here;
  String? _whyNoLocation;
  bool _locating = true;
  bool _asking = false;
  bool _working = false;
  final _note = TextEditingController();
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _problem = widget.problem;
    _locate();
    if (AuthService.isSignedIn) _load();
    RiderHelpService.changed.addListener(_load);
  }

  @override
  void dispose() {
    _poll?.cancel();
    RiderHelpService.changed.removeListener(_load);
    _note.dispose();
    super.dispose();
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    final (at, problem) = await LiveLocationService.here();
    if (!mounted) return;

    setState(() {
      _locating = false;
      if (at != null) _here = (at.latitude, at.longitude);
      _whyNoLocation = at == null ? problem : null;
    });
  }

  Future<void> _load() async {
    try {
      final request = await RiderHelpService.mine();
      if (!mounted) return;

      setState(() {
        _request = request;
        if (request != null && (request.isActive || _problem == null)) {
          _problem = request.problem;
        }
      });
    } catch (e) {
      debugPrint("FindHelpScreen: $e");
    }

    // While it's on: every 10 seconds asking, every 5 once someone's
    // coming - the chat and how far they are.
    _poll?.cancel();
    final request = _request;
    if (mounted && request != null && request.isActive) {
      _poll = Timer(
        Duration(seconds: request.status == "open" ? 10 : 5),
        _load,
      );
    }
  }

  Future<void> _ask() async {
    final problem = _problem;
    if (problem == null) return;

    if (!AuthService.isSignedIn) {
      Navigator.pushNamed(context, AppRoutes.login);
      return;
    }

    if (!await VerifiedGate.ensureVerified(context) || !mounted) return;

    if (_here == null) await _locate();
    final here = _here;
    if (here == null) {
      _say(
        _whyNoLocation ?? "Couldn't get your location. Try again in the open.",
      );
      return;
    }

    setState(() => _asking = true);

    try {
      final result = await RiderHelpService.ask(
        problem,
        lat: here.$1,
        lng: here.$2,
        note: _note.text,
      );
      _note.clear();
      await _load();
      if (result.existing) _say("You're already asking - here it is.");
    } on PostgrestException catch (e) {
      if (!mounted) return;
      if (!await VerifiedGate.handleConnectError(context, e)) _say(e.message);
    } catch (_) {
      _say(
        "Couldn't ask. Check your connection and try again - and call 112 "
        "if you're unsafe.",
      );
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  /// Runs [action], then looks again.
  Future<void> _do(Future<void> Function() action, {String? done}) async {
    setState(() => _working = true);
    try {
      await action();
      await _load();
      if (done != null) _say(done);
    } on PostgrestException catch (e) {
      _say(e.message);
    } catch (_) {
      _say("That didn't go through. Check your connection and try again.");
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<bool> _send(MyHelpRequest r, String text) async {
    try {
      await RiderHelpService.send(r.id, text);
      await _load();
      return true;
    } on PostgrestException catch (e) {
      _say(e.message);
    } catch (_) {
      _say("Not sent. Check your connection and try again.");
    }
    return false;
  }

  Future<void> _sendBack(MyHelpRequest r, HelpPerson helper) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text("Send ${helper.name} back?"),
        content: const Text(
          "They're told they're not needed, and riders near you are asked "
          "again.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text("Send back"),
          ),
        ],
      ),
    );

    if (yes == true && mounted) {
      await _do(
        () => RiderHelpService.sendBack(r.id),
        done: "${helper.name} has been told. Asking other riders near you.",
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = _request;
    final active = request != null && request.isActive;
    final problem = active ? request.problem : _problem;

    return Scaffold(
      appBar: const LookBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
        children: [
          const LookPageTitle(
            "Find help",
            hint: "Stuck on a ride? What's near you, and riders who can come.",
            padding: EdgeInsets.zero,
          ),
          const SizedBox(height: 20),

          if (active)
            _requestCard(context, request)
          else ...[
            if (request != null) ...[
              _ended(context, request),
              const SizedBox(height: 18),
            ],
            const CapsLabel("What's wrong?"),
            const SizedBox(height: 10),
            ProblemTiles(
              chosen: _problem,
              onChoose: (p) => setState(() => _problem = p),
            ),
          ],

          if (problem == HelpProblem.trouble) ...[
            const SizedBox(height: 16),
            HelpEmergencyBox(
              onMessageContacts: () => SosSheet.alertContacts(context),
            ),
          ],

          if (problem == null)
            Padding(
              padding: const EdgeInsets.only(top: 18),
              child: HelpNote(
                icon: Icons.touch_app_outlined,
                text:
                    "Pick one: you'll see what's near you, and you can ask "
                    "Verified riders within 10 km to come.",
              ),
            )
          else ...[
            _placesOrWhy(context, problem),
            if (!active) _askCard(context, problem),
          ],
        ],
      ),
    );
  }

  Widget _placesOrWhy(BuildContext context, HelpProblem problem) {
    final here = _here;

    if (here != null) {
      return HelpPlaces(problem: problem, lat: here.$1, lng: here.$2);
    }

    if (_locating) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HelpNote(
            icon: Icons.location_off_outlined,
            text:
                "${_whyNoLocation ?? "Couldn't get your location."} It's "
                "needed to show what's near you and to ask riders.",
          ),
          TextButton.icon(
            onPressed: _locate,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text("Try again"),
          ),
        ],
      ),
    );
  }

  Widget _askCard(BuildContext context, HelpProblem problem) {
    final l = context.look;
    final only = RiderHelpService.home.value?.onlyGroup;

    return LookCard(
      margin: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.groups_rounded, color: l.navy),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  "Ask riders near you",
                  style: LookText.heading(19, color: l.ink, height: 1.2),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            "Verified riders within 10 km who help others get an alert. "
            "The first to say yes comes to you - only they see where you "
            "are.",
            style: TextStyle(fontSize: 13, height: 1.45, color: l.soft),
          ),
          if (only != null) ...[
            const SizedBox(height: 10),
            HelpNote(
              icon: Icons.shield_outlined,
              text: switch (only) {
                "woman" =>
                  "Only women riders are asked - your choice in Connect.",
                "man" => "Only men riders are asked - your choice in Connect.",
                _ => "Only riders in your Connect group are asked.",
              },
            ),
          ],
          if (AuthService.isSignedIn) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLength: 140,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: "Anything they should know? (optional)",
                hintText: switch (problem) {
                  HelpProblem.petrol => "e.g. Need 1 litre - Pulsar 150",
                  HelpProblem.repair => "e.g. Rear tyre puncture, tubeless",
                  HelpProblem.trouble => "e.g. Fell near the toll gate",
                },
                isDense: true,
              ),
            ),
            const SizedBox(height: 4),
          ] else
            const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _asking ? null : _ask,
            icon: _asking
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.campaign_rounded, size: 20),
            label: Text(
              AuthService.isSignedIn
                  ? "Ask riders near me"
                  : "Sign in to ask riders",
            ),
          ),
        ],
      ),
    );
  }

  /// A request that ended in the last half hour.
  Widget _ended(BuildContext context, MyHelpRequest r) {
    final l = context.look;
    final helper = r.helper;

    return switch (r.status) {
      "done" => HelpNote(
        icon: Icons.check_circle_outline,
        color: l.success,
        text: helper != null
            ? "Sorted, with ${helper.name}'s help. Ride safe!"
            : "Sorted. Ride safe!",
      ),
      "expired" => HelpNote(
        icon: Icons.info_outline,
        color: l.gold,
        text:
            "No rider could come within the hour. Try the places below, "
            "or ask again.",
      ),
      _ => HelpNote(
        icon: Icons.info_outline,
        text: "You closed your request. Ask again any time.",
      ),
    };
  }

  Widget _requestCard(BuildContext context, MyHelpRequest r) {
    final helper = r.helper;
    if (helper == null || r.status == "open") return _openCard(context, r);
    return _helperCard(context, r, helper);
  }

  Widget _openCard(BuildContext context, MyHelpRequest r) {
    final l = context.look;
    final only = RiderHelpService.home.value?.onlyGroup;

    return LookCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: l.accent.withValues(alpha: l.isDark ? 0.2 : 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.campaign_rounded, color: l.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Asking riders near you",
                      style: LookText.heading(20, color: l.ink, height: 1.2),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      "${r.problem.label} · asked ${helpAgo(r.openedAt)}",
                      style: TextStyle(fontSize: 13, color: l.soft),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            r.alerted > 0
                ? "${r.alerted} Verified ${r.alerted == 1 ? "rider" : "riders"} "
                      "within 10 km ${r.alerted == 1 ? "has" : "have"} your "
                      "alert. The first to say yes comes to you, and you'll "
                      "see who."
                : "No riders who help others are on a ride near you right "
                      "now. For the next hour, anyone who starts a ride "
                      "within 10 km gets your alert.",
            style: TextStyle(fontSize: 14, height: 1.45, color: l.ink),
          ),
          if (only != null) ...[
            const SizedBox(height: 8),
            Text(
              only == "woman"
                  ? "Only women riders are asked."
                  : only == "man"
                  ? "Only men riders are asked."
                  : "Only riders in your Connect group are asked.",
              style: TextStyle(fontSize: 12.5, color: l.soft),
            ),
          ],
          if (r.note != null) ...[
            const SizedBox(height: 12),
            HelpQuote(r.note!),
          ],
          const SizedBox(height: 12),
          HelpNote(
            icon: Icons.notifications_active_outlined,
            text:
                "You'll get a notification the moment someone says yes. "
                "Your spot stays right for them while you wait.",
          ),
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: _working
                ? null
                : () => _do(
                    () => RiderHelpService.finish(r.id, sorted: false),
                    done: "Closed. Glad you're sorted.",
                  ),
            child: const Text("I don't need help now"),
          ),
        ],
      ),
    );
  }

  Widget _helperCard(BuildContext context, MyHelpRequest r, HelpPerson h) {
    final there = r.status == "arrived";
    final far = h.distanceM;
    final seen = h.seenAt;

    final subtitle = there
        ? "Reached you ${helpAgo(h.arrivedAt ?? DateTime.now())}"
        : far != null && seen != null
        ? "About ${helpDistance(far)} away\nUpdated ${helpAgo(seen)}"
        : "On the way\nSaid yes ${helpAgo(h.assignedAt ?? r.openedAt)}";

    return LookCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HelpPersonRow(
            person: h,
            title: there ? "${h.name} is here" : "${h.name} is coming",
            subtitle: subtitle,
            trailing: PopupMenuButton<String>(
              tooltip: "More",
              icon: const Icon(Icons.more_vert),
              onSelected: (choice) async {
                switch (choice) {
                  case "back":
                    await _sendBack(r, h);
                  case "report":
                    await reportPerson(
                      context,
                      userId: h.id,
                      name: h.name,
                      where: "Rider help - came to help",
                    );
                  case "block":
                    if (await confirmAndBlock(
                      context,
                      userId: h.id,
                      name: h.name,
                    )) {
                      await _load();
                    }
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: "back",
                  child: Text("Send ${h.name} back"),
                ),
                PopupMenuItem(value: "report", child: Text("Report ${h.name}")),
                PopupMenuItem(value: "block", child: Text("Block ${h.name}")),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 14),
                if (there)
                  ElevatedButton(
                    onPressed: _working
                        ? null
                        : () => _do(
                            () => RiderHelpService.finish(r.id),
                            done: "Sorted. Ride safe!",
                          ),
                    child: Text("I'm sorted - thanks, ${h.name}"),
                  )
                else
                  ElevatedButton.icon(
                    onPressed: _working
                        ? null
                        : () => _do(() => RiderHelpService.here(r.id)),
                    icon: const Icon(Icons.how_to_reg_rounded, size: 20),
                    label: Text("${h.name} is here"),
                  ),
                const SizedBox(height: 18),
                HelpChat(
                  messages: r.messages,
                  otherName: h.name,
                  onSend: (text) => _send(r, text),
                  quickLines: there
                      ? const []
                      : const ["I'm by the main road", "Where are you now?"],
                ),
                if (!there) ...[
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: _working
                        ? null
                        : () => _do(
                            () => RiderHelpService.finish(r.id, sorted: false),
                            done: "${h.name} has been told. Ride safe!",
                          ),
                    child: const Text("I don't need help now"),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
