import 'package:flutter/material.dart';

import '../models/profile_basics.dart';
import '../services/request_inbox.dart';
import 'network_photo.dart';
import '../theme/look.dart';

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

/// Asks before turning [name] down quietly. True to go ahead.
Future<bool> confirmNotInterested(BuildContext context, String name) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text("Not interested?"),
      content: Text(
        "We'll turn this down quietly - $name isn't told. "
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

  return ok == true;
}

/// Someone asking to connect, or to join your trip: who they are -
/// photo, name, Verified tick, age, gender, city, languages and About -
/// with Accept and Decline, and a ⋮ menu: Not interested, Report, Block.
///
/// The same card floats up when a request arrives (RequestPopup) and
/// stands in Connect > Requests (Lokesh's notebook, 4 Dec 2026: "in
/// connect, while requesting to other person, we accept by this type" -
/// Accept | Decline, with Report and Block).
class RequestCard extends StatelessWidget {
  const RequestCard({
    super.key,
    required this.request,
    required this.onAccept,
    required this.onDecline,
    required this.onNotInterested,
    required this.onReport,
    required this.onBlock,
    this.onClose,
    this.busy = false,
    this.error,
  });

  final IncomingRequest request;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final VoidCallback onNotInterested;
  final VoidCallback onReport;
  final VoidCallback onBlock;

  /// The ✕ in the corner, on the pop-up only.
  final VoidCallback? onClose;

  /// Being answered: the buttons wait.
  final bool busy;

  /// A sentence when an answer didn't go through.
  final String? error;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final error = this.error;
    final facts = [
      if (r.age != null) "${r.age}",
      ?Gender.label(r.gender),
      ?r.homeCity,
    ].join(" · ");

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
                color: context.look.navy,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  r.isTrip
                      ? "Wants to join your ${r.isPlan ? "plan" : "trip"}"
                      : "Wants to connect with you",
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: context.look.navy,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: "More",
                icon: Icon(Icons.more_vert, color: context.look.ink),
                onSelected: (choice) => switch (choice) {
                  "quiet" => onNotInterested(),
                  "report" => onReport(),
                  _ => onBlock(),
                },
                itemBuilder: (_) => [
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
                    value: "report",
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.flag_outlined),
                      title: Text("Report"),
                      subtitle: Text(
                        "Tell our team. They aren't told who reported them.",
                      ),
                    ),
                  ),
                  PopupMenuItem(
                    value: "block",
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.block, color: context.look.danger),
                      title: Text(
                        "Block",
                        style: TextStyle(color: context.look.danger),
                      ),
                      subtitle: Text("They can't see you or contact you."),
                    ),
                  ),
                ],
              ),
              if (onClose != null)
                IconButton(
                  tooltip: "Close",
                  onPressed: busy ? null : onClose,
                  icon: const Icon(Icons.close),
                ),
            ],
          ),

          if (r.isTrip && r.trip != null)
            Padding(
              padding: const EdgeInsets.only(right: 12, bottom: 2),
              child: Row(
                children: [
                  Icon(
                    Icons.place_outlined,
                    size: 16,
                    color: context.look.soft,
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
                      style: TextStyle(
                        fontSize: 13.5,
                        color: context.look.soft,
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
                        style: LookText.heading(24, color: context.look.ink),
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
                    style: TextStyle(fontSize: 14.5, color: context.look.soft),
                  ),
                ],
                if (r.languages != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.translate, size: 16, color: context.look.navy),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          r.languages!,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: context.look.ink,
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
                      color: context.look.wash,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "About",
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: context.look.soft,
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
                    style: TextStyle(color: context.look.danger, fontSize: 13),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: ElevatedButton.icon(
                          onPressed: busy ? null : onAccept,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: context.look.brand,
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
                          onPressed: busy ? null : onDecline,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: context.look.ink,
                            side: BorderSide(color: context.look.rule),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(Icons.close, size: 18),
                          label: const Text(
                            "Decline",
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
}
