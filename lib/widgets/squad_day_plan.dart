import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/companion_trip_model.dart';
import '../models/day_plan_model.dart';
import '../services/companion_trip_service.dart';
import '../services/day_plan_service.dart';
import '../services/day_plan_ticker.dart';
import '../services/launch_service.dart';
import '../theme/look.dart';
import 'look_page.dart';

/// A day plan's squad on the day (Lokesh, 19-20 Oct 2026): "Today's
/// plan" above the chat - who has reached each stop. A stop ticks for
/// the group when the first person gets there, with the faces of
/// everyone who has; tapping a stop ticks or unticks me. Only "reached"
/// is shared, never anyone's position.
class SquadDayPlanCard extends StatefulWidget {
  const SquadDayPlanCard({
    super.key,
    required this.tripId,
    required this.members,
    required this.reachedLines,
    required this.onRunningLate,
  });

  final String tripId;

  /// How many are in the squad, for "All 3 here".
  final int members;

  /// Counts the chat's "reached" lines: a new one means fresh ticks.
  final ValueListenable<int> reachedLines;

  /// Puts a "running late" line in the message box, to send or change.
  final ValueChanged<String> onRunningLate;

  @override
  State<SquadDayPlanCard> createState() => _SquadDayPlanCardState();
}

typedef _Ticks = ({
  String stopId,
  DateTime? mine,
  bool byHand,
  List<StopReach> reached,
});

class _SquadDayPlanCardState extends State<SquadDayPlanCard> {
  /// Two buttons side by side on a phone, each on one line.
  static const _tight = EdgeInsets.symmetric(horizontal: 12, vertical: 12);

  CompanionTrip? _trip;
  Map<String, _Ticks> _ticks = const {};
  bool _open = true;

  @override
  void initState() {
    super.initState();
    _loadTrip();
    widget.reachedLines.addListener(_loadTicks);
  }

  @override
  void dispose() {
    widget.reachedLines.removeListener(_loadTicks);
    super.dispose();
  }

  Future<void> _loadTrip() async {
    final trip = await CompanionTripService.get(widget.tripId);
    final today = CompanionTripService.todayInIndia;

    if (!mounted ||
        trip == null ||
        !trip.hasStops ||
        trip.tripDate.year != today.year ||
        trip.tripDate.month != today.month ||
        trip.tripDate.day != today.day) {
      return;
    }

    setState(() => _trip = trip);
    await _loadTicks();
  }

  Future<void> _loadTicks() async {
    if (_trip == null) return;

    final ticks = await DayPlanService.ticks(widget.tripId);

    if (!mounted || ticks == null) return;

    setState(() => _ticks = {for (final t in ticks) t.stopId: t});
  }

  Future<void> _tick(DayStop stop) async {
    final id = stop.id;
    if (id == null) return;

    final on = _ticks[id]?.mine == null;
    if (!on) DayPlanTicker.untickedByHand(id);

    final ok = await DayPlanService.setTick(id, on, byHand: true);

    if (!mounted) return;

    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Couldn't save that. Check your connection."),
        ),
      );
      return;
    }

    // Home's Today card shows my ticks too.
    DayPlanTicker.ticked.value++;
    await _loadTicks();
  }

  @override
  Widget build(BuildContext context) {
    final trip = _trip;
    if (trip == null) return const SizedBox.shrink();

    final l = context.look;
    final stops = trip.stops;
    bool reached(DayStop s) => _ticks[s.id]?.reached.isNotEmpty ?? false;

    // Now: the furthest stop anyone has reached. Next: the first one
    // after it nobody has.
    final now = stops.lastIndexWhere(reached);
    final nextAt = stops.indexWhere((s) => !reached(s), now + 1);
    final next = nextAt < 0 ? null : stops[nextAt];
    final toGo = stops.where((s) => !reached(s)).length;

    // With the keyboard up the chat needs the room: just the heading.
    final open = _open && MediaQuery.viewInsetsOf(context).bottom == 0;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      decoration: l.card(radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 10, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text("Today's plan", style: LookText.heading(19)),
                  ),
                  Text(
                    toGo == 0 ? "ALL DONE" : "$toGo OF ${stops.length} TO GO",
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w700,
                      color: toGo == 0 ? l.success : l.soft,
                    ),
                  ),
                  Icon(
                    open ? Icons.expand_less : Icons.expand_more,
                    color: l.soft,
                  ),
                ],
              ),
            ),
          ),
          if (open) ...[
            ConstrainedBox(
              // Long days scroll inside the card, so the chat stays.
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.34,
              ),
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: stops.length,
                separatorBuilder: (_, _) => Divider(height: 1, color: l.rule),
                itemBuilder: (_, i) => _row(
                  stops[i],
                  isNow: i == now && next != null,
                  isNext: identical(stops[i], next),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: [
                  Icon(Icons.shield_outlined, size: 14, color: l.navy),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      "Only \"reached\" is shared - never anyone's live "
                      "location.",
                      style: TextStyle(fontSize: 11.5, color: l.soft),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              child: Row(
                children: [
                  if (next != null)
                    Expanded(
                      flex: 2,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(padding: _tight),
                        onPressed: () => widget.onRunningLate(
                          "Running late for ${next.activity.toLowerCase()} - "
                          "I'll be there soon.",
                        ),
                        child: const Text("Running late", maxLines: 1),
                      ),
                    ),
                  if (next != null && next.hasPlace) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: FilledButton(
                        style: FilledButton.styleFrom(padding: _tight),
                        onPressed: () => LaunchService.directionsTo(
                          lat: next.placeLat!,
                          lng: next.placeLng!,
                        ),
                        child: Text(
                          "Directions to ${next.activity.toLowerCase()}",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(DayStop s, {required bool isNow, required bool isNext}) {
    final l = context.look;
    final who = _ticks[s.id]?.reached ?? const <StopReach>[];
    final done = who.isNotEmpty;

    final Widget line;
    if (done) {
      final all = widget.members > 1 && who.length >= widget.members;
      line = Row(
        children: [
          Text(
            all ? "All ${who.length} here " : "Reached ",
            style: TextStyle(fontSize: 11.5, color: l.soft),
          ),
          for (final p in who.take(6))
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: LookAvatar(name: p.name, photo: p.avatarUrl, radius: 9),
            ),
        ],
      );
    } else {
      line = Text(
        [?s.placeName, if (isNext) "next"].join(" · "),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11.5, color: l.soft),
      );
    }

    return InkWell(
      onTap: () => _tick(s),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? l.success : Colors.transparent,
                border: done ? null : Border.all(color: l.faint, width: 1.6),
              ),
              child: done
                  ? const Icon(Icons.check, size: 14, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          s.activity,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: done && !isNow ? l.soft : l.ink,
                          ),
                        ),
                      ),
                      if (isNow) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: l.accent,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            "NOW",
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: l.onAccent,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  line,
                ],
              ),
            ),
            if (s.startTime != null)
              Text(
                s.startTime!,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: l.soft,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
