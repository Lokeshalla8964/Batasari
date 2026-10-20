import 'package:flutter/material.dart';

import '../../services/connect_service.dart';
import '../../services/day_plan_service.dart';
import '../../services/share_service.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';

/// Inviting people to a private day plan (Lokesh, 19-20 Oct 2026): the
/// plan's link to send on WhatsApp or anywhere - whoever opens it asks
/// to join and needs the Verified tick - and the organiser's own
/// connections, who join straight away.
Future<void> showPlanInvites(
  BuildContext context, {
  required String tripId,
  required String title,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.look.canvas,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (_) => _PlanInvites(tripId: tripId, title: title),
  );
}

class _PlanInvites extends StatefulWidget {
  const _PlanInvites({required this.tripId, required this.title});

  final String tripId;
  final String title;

  @override
  State<_PlanInvites> createState() => _PlanInvitesState();
}

class _PlanInvitesState extends State<_PlanInvites> {
  List<ConnectPerson>? _people;
  Set<String> _invited = const {};
  final Set<String> _picked = {};
  String? _code;
  bool _sending = false;
  String? _note;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final (people, invited, code) = await (
      ConnectService.mine().catchError((Object _) => <ConnectPerson>[]),
      DayPlanService.invited(widget.tripId),
      DayPlanService.inviteCodeOf(widget.tripId),
    ).wait;

    if (!mounted) return;

    setState(() {
      _people = [
        for (final p in people)
          if (p.link == ConnectState.connected) p,
      ];
      _invited = invited;
      _code = code;
    });
  }

  Future<void> _shareLink() async {
    final code = _code;
    if (code == null) return;

    await ShareService.shareText(
      "Join my day out on Batasari - ${widget.title}:\n${DayPlanService.linkFor(code)}",
    );
  }

  Future<void> _invite() async {
    if (_picked.isEmpty || _sending) return;

    setState(() {
      _sending = true;
      _note = null;
    });

    final n = await DayPlanService.invite(widget.tripId, _picked.toList());

    if (!mounted) return;

    setState(() {
      _sending = false;
      if (n == null) {
        _note = "Couldn't send the invites. Check your connection.";
      } else {
        _invited = {..._invited, ..._picked};
        _picked.clear();
        _note = n == 1
            ? "Invited - they can join straight away."
            : "Invited $n people - they can join straight away.";
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final people = _people;

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 42,
              height: 5,
              decoration: BoxDecoration(
                color: l.rule,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 2),
            child: Text("Invite people", style: LookText.heading(26)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(
              "Only the people you invite can see this plan.",
              style: LookText.hint(size: 14, color: l.soft),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: OutlinedButton.icon(
              onPressed: _code == null ? null : _shareLink,
              icon: const Icon(Icons.ios_share, size: 18),
              label: const Text("Share the invite link"),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: Text(
              "Anyone you send it to - on WhatsApp too - can ask to join. "
              "They need the Verified tick, and you accept them.",
              style: TextStyle(fontSize: 12, height: 1.4, color: l.soft),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
            child: Text("From your connections", style: LookText.heading(18)),
          ),
          Expanded(
            child: people == null
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : people.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      "No connections yet. Connect with people in Connect, or "
                      "share the link.",
                      style: TextStyle(color: l.soft),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      for (final p in people)
                        CheckboxListTile(
                          value:
                              _invited.contains(p.id) || _picked.contains(p.id),
                          onChanged: _invited.contains(p.id)
                              ? null
                              : (on) => setState(
                                  () => on == true
                                      ? _picked.add(p.id)
                                      : _picked.remove(p.id),
                                ),
                          secondary: LookAvatar(
                            name: p.name,
                            photo: p.photo,
                            radius: 18,
                          ),
                          title: Text(p.name),
                          subtitle: Text(
                            _invited.contains(p.id)
                                ? "Invited"
                                : p.homeCity ?? "Your connection",
                          ),
                          controlAffinity: ListTileControlAffinity.trailing,
                        ),
                    ],
                  ),
          ),
          if (_note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Text(
                _note!,
                style: TextStyle(fontSize: 12.5, color: l.soft),
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text("Done"),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _picked.isEmpty || _sending ? null : _invite,
                      child: Text(
                        _picked.isEmpty ? "Invite" : "Invite ${_picked.length}",
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
