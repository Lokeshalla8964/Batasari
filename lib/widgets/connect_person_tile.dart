import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/profile_basics.dart';
import '../screens/profile/traveller_profile_screen.dart';
import '../services/connect_service.dart';
import '../services/verified_gate.dart';
import 'network_photo.dart';
import '../theme/look.dart';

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

String _day(DateTime d) => "${d.day} ${_months[d.month - 1]}";

/// "12–15 Nov", "30 Nov – 2 Dec", "from 12 Nov", "until 15 Nov", or ""
/// without dates.
String headingDates(DateTime? from, DateTime? until) {
  if (from != null && until != null) {
    if (from.year == until.year && from.month == until.month) {
      return from.day == until.day
          ? _day(from)
          : "${from.day}–${until.day} ${_months[until.month - 1]}";
    }
    return "${_day(from)} – ${_day(until)}";
  }
  if (from != null) return "from ${_day(from)}";
  if (until != null) return "until ${_day(until)}";
  return "";
}

/// "Going to Goa · 12–15 Nov", or null when they haven't said.
String? headingLine(String? place, DateTime? from, DateTime? until) {
  if (place == null || place.trim().isEmpty) return null;
  final dates = headingDates(from, until);
  return "Going to ${place.trim()}${dates.isEmpty ? "" : " · $dates"}";
}

String _first(String name) => name.trim().split(RegExp(r"\s+")).first;

/// Does what someone's Connect button says - ask, accept, or cancel -
/// and returns how you're connected afterwards (unchanged when it
/// didn't happen; the reason is shown).
Future<ConnectState> connectTap(
  BuildContext context,
  ConnectPerson person,
) async {
  final first = _first(person.name);

  switch (person.link) {
    case ConnectState.none:
      if (!await VerifiedGate.ensureVerified(context) || !context.mounted) {
        return person.link;
      }
      return _run(
        context,
        () => ConnectService.request(person.id),
        person.link,
        done: (s) => s == ConnectState.connected
            ? "You're connected with $first."
            : "Request sent. $first can accept or decline.",
      );

    case ConnectState.received:
      if (!await VerifiedGate.ensureVerified(context) || !context.mounted) {
        return person.link;
      }
      return _run(
        context,
        () => ConnectService.respond(person.id, accept: true),
        person.link,
        done: (_) => "You're connected with $first.",
      );

    case ConnectState.sent:
      final sure = await _confirm(
        context,
        "Cancel your request to $first?",
        "Cancel request",
      );
      if (!sure || !context.mounted) return person.link;
      return _run(context, () => ConnectService.remove(person.id), person.link);

    case ConnectState.connected:
      return person.link;
  }
}

/// Declines a request someone sent. They aren't told; they just can't
/// ask again for a month.
Future<ConnectState> declineTap(BuildContext context, ConnectPerson person) {
  return _run(
    context,
    () => ConnectService.respond(person.id, accept: false),
    person.link,
  );
}

/// Removes a connection, after asking.
Future<ConnectState> removeTap(
  BuildContext context,
  ConnectPerson person,
) async {
  final first = _first(person.name);
  final sure = await _confirm(
    context,
    "Remove $first from your connections? They aren't told.",
    "Remove",
  );
  if (!sure || !context.mounted) return person.link;

  return _run(context, () => ConnectService.remove(person.id), person.link);
}

Future<ConnectState> _run(
  BuildContext context,
  Future<ConnectState> Function() action,
  ConnectState before, {
  String Function(ConnectState)? done,
}) async {
  try {
    final after = await action();

    if (done != null && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(done(after))));
    }

    return after;
  } on ConnectException catch (e) {
    if (!context.mounted) return before;

    final cause = e.cause;
    if (cause is PostgrestException &&
        await VerifiedGate.handleConnectError(context, cause)) {
      return before;
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }

    return before;
  }
}

Future<bool> _confirm(BuildContext context, String text, String yes) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      content: Text(text),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text("Keep"),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          style: TextButton.styleFrom(foregroundColor: context.look.danger),
          child: Text(yes),
        ),
      ],
    ),
  );

  return ok == true;
}

/// A traveller's photo with a green dot when they're online now.
class ConnectAvatar extends StatelessWidget {
  const ConnectAvatar({super.key, required this.person, this.radius = 26});

  final ConnectPerson person;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final initials = person.name
        .trim()
        .split(RegExp(r"\s+"))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();

    return SizedBox.square(
      dimension: radius * 2,
      child: Stack(
        children: [
          person.photo != null
              ? NetworkPhoto(
                  url: person.photo,
                  height: radius * 2,
                  width: radius * 2,
                  radius: radius,
                  fallbackIcon: Icons.person,
                )
              : CircleAvatar(
                  radius: radius,
                  backgroundColor: context.look.wash,
                  foregroundColor: context.look.navy,
                  child: Text(
                    initials.isEmpty ? "?" : initials,
                    style: TextStyle(
                      fontSize: radius * 0.7,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
          if (person.online)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: radius * 0.55,
                height: radius * 0.55,
                decoration: BoxDecoration(
                  color: context.look.success,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One traveller in Connect, My connections or Requests: who they are,
/// where they're going, and the button for how you're connected.
class ConnectPersonTile extends StatefulWidget {
  const ConnectPersonTile({
    super.key,
    required this.person,
    this.onChanged,
    this.showDecline = false,
  });

  final ConnectPerson person;

  /// After a request, an accept, a cancel or a removal.
  final ValueChanged<ConnectPerson>? onChanged;

  /// In Requests: Decline next to Accept.
  final bool showDecline;

  @override
  State<ConnectPersonTile> createState() => _ConnectPersonTileState();
}

class _ConnectPersonTileState extends State<ConnectPersonTile> {
  late ConnectPerson _person = widget.person;
  bool _busy = false;

  @override
  void didUpdateWidget(ConnectPersonTile old) {
    super.didUpdateWidget(old);
    if (widget.person != old.person) _person = widget.person;
  }

  Future<void> _act(
    Future<ConnectState> Function(BuildContext, ConnectPerson) action,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);

    final after = await action(context, _person);

    if (!mounted) return;

    setState(() => _busy = false);

    if (after != _person.link) {
      setState(() => _person = _person.withLink(after));
      widget.onChanged?.call(_person);
    }
  }

  Future<void> _open() async {
    final after = await Navigator.push<ConnectState>(
      context,
      MaterialPageRoute(
        builder: (_) => TravellerProfileScreen(
          traveller: _person.card,
          connectState: _person.link,
        ),
      ),
    );

    if (!mounted || after == null || after == _person.link) return;

    setState(() => _person = _person.withLink(after));
    widget.onChanged?.call(_person);
  }

  Future<void> _connectedMenu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text("View profile"),
              onTap: () => Navigator.pop(sheetContext, "profile"),
            ),
            ListTile(
              leading: Icon(
                Icons.person_remove_outlined,
                color: context.look.danger,
              ),
              title: Text(
                "Remove connection",
                style: TextStyle(color: context.look.danger),
              ),
              onTap: () => Navigator.pop(sheetContext, "remove"),
            ),
          ],
        ),
      ),
    );

    if (!mounted) return;
    if (choice == "profile") await _open();
    if (choice == "remove") await _act(removeTap);
  }

  Widget _button() {
    if (_busy) {
      return const SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }

    final small = ButtonStyle(
      visualDensity: VisualDensity.compact,
      padding: WidgetStateProperty.all(
        const EdgeInsets.symmetric(horizontal: 12),
      ),
    );

    switch (_person.link) {
      case ConnectState.none:
        return FilledButton(
          onPressed: () => _act(connectTap),
          style: small.merge(
            FilledButton.styleFrom(backgroundColor: context.look.brand),
          ),
          child: const Text("Connect"),
        );
      case ConnectState.sent:
        return OutlinedButton(
          onPressed: () => _act(connectTap),
          style: small,
          child: const Text("Requested"),
        );
      case ConnectState.received:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            FilledButton(
              onPressed: () => _act(connectTap),
              style: small.merge(
                FilledButton.styleFrom(backgroundColor: context.look.success),
              ),
              child: const Text("Accept"),
            ),
            if (widget.showDecline)
              TextButton(
                onPressed: () => _act(declineTap),
                style: small,
                child: const Text("Decline"),
              ),
          ],
        );
      case ConnectState.connected:
        return OutlinedButton.icon(
          onPressed: _connectedMenu,
          style: small.merge(
            OutlinedButton.styleFrom(
              foregroundColor: context.look.success,
              side: BorderSide(color: context.look.success),
            ),
          ),
          icon: const Icon(Icons.check, size: 16),
          label: const Text("Connected"),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _person;
    final going = headingLine(p.headingTo, p.headingFrom, p.headingUntil);
    final where = [
      ?Gender.label(p.gender),
      ?p.homeCity,
      if (p.online) "Online now",
    ].join(" · ");

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: context.look.surface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _open,
          child: Ink(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: context.look.rule),
            ),
            child: Row(
              children: [
                ConnectAvatar(person: p),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              p.age == null ? p.name : "${p.name}, ${p.age}",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: context.look.ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.verified,
                            size: 16,
                            color: Colors.green,
                          ),
                        ],
                      ),
                      if (where.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          where,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: p.online
                                ? context.look.success
                                : context.look.soft,
                          ),
                        ),
                      ],
                      if (going != null) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              Icons.flight_takeoff,
                              size: 14,
                              color: context.look.navy,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                going,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: context.look.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _button(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
