import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/launch_service.dart';
import '../../services/rider_help_service.dart';
import '../../services/verified_gate.dart';
import '../../theme/look.dart';
import '../../widgets/block_person.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';
import 'rider_help_parts.dart';

/// Help a rider (Lokesh's notebook, 4 Dec 2026): riders near you who
/// are stuck, from an alert or the Bikers tab.
///
/// Before you say yes: what's wrong, about how far and which way, and
/// their note - never who it is or the spot. The first rider to tap "I
/// can help" goes, and the rest are told help is on the way. Going: the
/// rider's name and photo, Directions to the spot, the chat, and "I'm
/// here" - or "I can't come", which asks riders near them again.
class HelpRiderScreen extends StatefulWidget {
  const HelpRiderScreen({super.key, this.requestId});

  /// The one an alert was about: shown first.
  final String? requestId;

  @override
  State<HelpRiderScreen> createState() => _HelpRiderScreenState();
}

class _HelpRiderScreenState extends State<HelpRiderScreen> {
  List<HelpAlert>? _alerts;
  bool _working = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    RiderHelpService.changed.addListener(_load);
  }

  @override
  void dispose() {
    _poll?.cancel();
    RiderHelpService.changed.removeListener(_load);
    super.dispose();
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _load() async {
    try {
      final alerts = await RiderHelpService.forMe();
      if (!mounted) return;
      setState(() => _alerts = alerts);
    } catch (e) {
      debugPrint("HelpRiderScreen: $e");
      if (mounted && _alerts == null) setState(() => _alerts = const []);
    }

    // Going to someone: every 5 seconds (their spot, the chat).
    // Otherwise every 15, to see if someone else said yes.
    _poll?.cancel();
    if (!mounted) return;
    final going = (_alerts ?? const []).any((a) => a.mine);
    _poll = Timer(Duration(seconds: going ? 5 : 15), _load);
  }

  Future<void> _do(Future<void> Function() action, {String? done}) async {
    setState(() => _working = true);
    try {
      await action();
      await _load();
      if (done != null) _say(done);
    } on PostgrestException catch (e) {
      if (!mounted) return;
      if (!await VerifiedGate.handleConnectError(context, e)) _say(e.message);
    } catch (_) {
      _say("That didn't go through. Check your connection and try again.");
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _offer(HelpAlert a) async {
    setState(() => _working = true);
    try {
      final state = await RiderHelpService.offer(a.id);
      await _load();
      _say(switch (state) {
        "going" => "Thank you! They can see you're coming. The spot is below.",
        "taken" => "Another rider said yes first - thanks for being there.",
        _ => "Not needed any more - the rider has sorted it out.",
      });
    } on PostgrestException catch (e) {
      if (!mounted) return;
      if (!await VerifiedGate.handleConnectError(context, e)) _say(e.message);
    } catch (_) {
      _say("That didn't go through. Check your connection and try again.");
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _cantCome(HelpAlert a) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text("Can't come?"),
        content: const Text(
          "They're told, and riders near them are asked again.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text("Keep going"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text("I can't come"),
          ),
        ],
      ),
    );

    if (yes == true && mounted) {
      await _do(
        () => RiderHelpService.release(a.id),
        done: "They've been told. Thanks for trying.",
      );
    }
  }

  Future<bool> _send(HelpAlert a, String text) async {
    try {
      await RiderHelpService.send(a.id, text);
      await _load();
      return true;
    } on PostgrestException catch (e) {
      _say(e.message);
    } catch (_) {
      _say("Not sent. Check your connection and try again.");
    }
    return false;
  }

  /// The one an alert was about first, then the newest.
  List<HelpAlert> get _shown {
    final all = _alerts ?? const <HelpAlert>[];
    final first = all.where((a) => a.id == widget.requestId);
    return [...first, ...all.where((a) => a.id != widget.requestId)];
  }

  @override
  Widget build(BuildContext context) {
    final alerts = _alerts;

    return Scaffold(
      appBar: const LookBar(),
      body: alerts == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                children: [
                  const LookPageTitle(
                    "Help a rider",
                    hint:
                        "Riders near you who are stuck. The first to say "
                        "yes goes.",
                    padding: EdgeInsets.zero,
                  ),
                  const SizedBox(height: 20),
                  if (alerts.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 40),
                      child: LookEmpty(
                        icon: Icons.two_wheeler_rounded,
                        title: "No rider near you needs help now",
                        hint:
                            "While you're on a ride, you'll get an alert "
                            "when one does.",
                      ),
                    ),
                  for (final a in _shown)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _card(context, a),
                    ),
                ],
              ),
            ),
    );
  }

  String _where(HelpAlert a) {
    final far = a.distanceM;
    if (far == null) return "Near you";
    final way = a.way;
    return "About ${helpDistance(far)}${way != null ? " $way" : ""} of you";
  }

  Widget _card(BuildContext context, HelpAlert a) {
    final asker = a.asker;

    return switch (a.state) {
      "ask" => _askCard(context, a),
      "going" || "there" when asker != null => _goingCard(context, a, asker),
      _ => _doneCard(context, a),
    };
  }

  Widget _askCard(BuildContext context, HelpAlert a) {
    final l = context.look;
    final trouble = a.problem == HelpProblem.trouble;
    final colour = trouble ? l.danger : l.accent;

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
                  color: colour.withValues(alpha: l.isDark ? 0.2 : 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(problemIcon(a.problem), color: colour),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "A rider ${problemNeeds(a.problem)}",
                      style: LookText.heading(19, color: l.ink, height: 1.2),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      "${_where(a)} · ${helpAgo(a.alertedAt)}",
                      style: TextStyle(fontSize: 13, color: l.soft),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (a.note != null) ...[
            const SizedBox(height: 12),
            HelpQuote(a.note!),
          ],
          const SizedBox(height: 12),
          const HelpNote(
            icon: Icons.verified_user_outlined,
            text:
                "A Verified rider. You'll see who they are and where, once "
                "you say yes.",
          ),
          const SizedBox(height: 14),
          // Two answers side by side, like Accept and Decline on a
          // request (Lokesh, 4 Dec 2026: not a faint "Not this time"
          // under the button).
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _working ? null : () => _offer(a),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.near_me_rounded, size: 20),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text("I can help"),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: _working
                      ? null
                      : () => _do(
                          () => RiderHelpService.decline(a.id),
                          done:
                              "Okay. Other riders near them have the alert "
                              "too.",
                        ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text("Can't help now"),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _goingCard(BuildContext context, HelpAlert a, HelpPerson asker) {
    final there = a.state == "there";
    final lat = a.lat;
    final lng = a.lng;
    final spotAt = a.spotAt;

    return LookCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HelpPersonRow(
            person: asker,
            title: there
                ? "You're with ${asker.name}"
                : "${asker.name} ${problemNeeds(a.problem)}",
            subtitle: there
                ? "Thank you for going."
                : [
                    _where(a),
                    if (spotAt != null) "Spot from ${helpAgo(spotAt)}",
                  ].join("\n"),
            trailing: PopupMenuButton<String>(
              tooltip: "More",
              icon: const Icon(Icons.more_vert),
              onSelected: (choice) async {
                if (choice == "report") {
                  await reportPerson(
                    context,
                    userId: asker.id,
                    name: asker.name,
                    where: "Rider help - asked for help",
                  );
                } else if (choice == "block") {
                  if (await confirmAndBlock(
                    context,
                    userId: asker.id,
                    name: asker.name,
                  )) {
                    await _load();
                  }
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: "report",
                  child: Text("Report ${asker.name}"),
                ),
                PopupMenuItem(
                  value: "block",
                  child: Text("Block ${asker.name}"),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (a.note != null) ...[
                  const SizedBox(height: 12),
                  HelpQuote(a.note!),
                ],
                const SizedBox(height: 14),
                if (there)
                  ElevatedButton(
                    onPressed: _working
                        ? null
                        : () => _do(
                            () => RiderHelpService.finish(a.id),
                            done: "All sorted - thank you for helping!",
                          ),
                    child: const Text("All sorted"),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: lat == null || lng == null
                              ? null
                              : () => LaunchService.directionsTo(
                                  lat: lat,
                                  lng: lng,
                                ),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          icon: const Icon(Icons.directions, size: 20),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text("Directions"),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _working
                              ? null
                              : () => _do(() => RiderHelpService.here(a.id)),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text("I'm here"),
                          ),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 18),
                HelpChat(
                  messages: a.messages,
                  otherName: asker.name,
                  onSend: (text) => _send(a, text),
                  quickLines: there
                      ? const []
                      : const [
                          "On my way",
                          "About 10 minutes away",
                          "Which side of the road?",
                        ],
                ),
                if (!there) ...[
                  const SizedBox(height: 12),
                  const HelpNote(
                    icon: Icons.shield_outlined,
                    text:
                        "Meet where it's open and lit. If anything feels "
                        "wrong, leave, and tap I can't come.",
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: _working ? null : () => _cantCome(a),
                    child: const Text("I can't come"),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _doneCard(BuildContext context, HelpAlert a) {
    final l = context.look;

    final (icon, colour, text) = switch (a.state) {
      "taken" => (
        Icons.check_circle_outline,
        l.success,
        "Another rider is going to help them. Thanks for being there.",
      ),
      "done" => (
        Icons.favorite_border,
        l.success,
        "All sorted - thank you for helping!",
      ),
      _ => switch (a.why) {
        "released" => (
          Icons.info_outline,
          l.soft,
          "You said you can't come. Riders near them are being asked again.",
        ),
        "sent_back" => (
          Icons.info_outline,
          l.soft,
          "The rider sent you back - thanks for going.",
        ),
        "late" => (
          Icons.info_outline,
          l.soft,
          "You hadn't reached them in 15 minutes, so riders near them are "
              "being asked again. Thanks for trying.",
        ),
        _ => (
          Icons.info_outline,
          l.soft,
          "Not needed any more - the rider has sorted it out.",
        ),
      },
    };

    return LookCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: colour),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: TextStyle(fontSize: 14, height: 1.45, color: l.ink),
                ),
                const SizedBox(height: 4),
                Text(
                  "${a.problem.label} · ${helpAgo(a.alertedAt)}",
                  style: TextStyle(fontSize: 12.5, color: l.soft),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
