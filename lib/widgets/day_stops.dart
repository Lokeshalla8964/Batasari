import 'package:flutter/material.dart';

import '../models/day_plan_model.dart';
import '../services/day_plan_service.dart';
import '../services/launch_service.dart';
import '../theme/look.dart';

/// A day plan's stops in order: the time, what, where - with each place's
/// own website or WhatsApp (from Batasari's server, checked) and
/// directions (Lokesh, 19 Oct 2026).
class DayStopsTimeline extends StatelessWidget {
  const DayStopsTimeline({super.key, required this.stops, this.asked});

  final List<DayStop> stops;

  /// The stops someone asked to join, marked; null for none marked.
  final Set<String>? asked;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < stops.length; i++) ...[
          if (i > 0)
            Builder(
              builder: (_) {
                final travel = StopTravel.between(stops[i - 1], stops[i]);
                return Padding(
                  padding: const EdgeInsets.only(left: 76, top: 2, bottom: 2),
                  child: Text(
                    travel.minutes > 0 ? "↓ ${travel.label}" : "↓",
                    style: TextStyle(fontSize: 11.5, color: l.soft),
                  ),
                );
              },
            ),
          _StopRow(
            index: i,
            stop: stops[i],
            marked: asked?.contains(stops[i].id),
          ),
        ],
      ],
    );
  }
}

class _StopRow extends StatelessWidget {
  const _StopRow({required this.index, required this.stop, this.marked});

  final int index;
  final DayStop stop;
  final bool? marked;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 64,
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            // "10:30 AM" on one line, whatever the phone's text size.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                stop.startTime ?? "",
                maxLines: 1,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: l.ink,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: CircleAvatar(
            radius: 11,
            backgroundColor: marked == false ? l.raised : l.navy,
            child: Text(
              "${index + 1}",
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: marked == false ? l.soft : l.onNavy,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: l.card(radius: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(stop.activity, style: LookText.heading(16.5)),
                if (stop.placeName != null) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Icon(Icons.place_outlined, size: 14, color: l.soft),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          stop.placeName!,
                          style: TextStyle(fontSize: 12.5, color: l.soft),
                        ),
                      ),
                    ],
                  ),
                ],
                if (marked == false)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      "Not this stop",
                      style: TextStyle(fontSize: 11.5, color: l.faint),
                    ),
                  ),
                _StopLinks(stop: stop),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The place's own website and WhatsApp, and directions.
class _StopLinks extends StatelessWidget {
  const _StopLinks({required this.stop});

  final DayStop stop;

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    Widget pill(
      IconData icon,
      String label,
      Color fg,
      Color bg,
      VoidCallback onTap,
    ) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: fg),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final directions = stop.hasPlace
        ? pill(
            Icons.directions,
            "Directions",
            l.ink,
            l.raised,
            () => LaunchService.directionsTo(
              lat: stop.placeLat!,
              lng: stop.placeLng!,
            ),
          )
        : null;

    return FutureBuilder<({String? website, String? whatsapp})>(
      future: DayPlanService.linksFor(stop.placeRef),
      builder: (context, snap) {
        final website = snap.data?.website;
        final whatsapp = snap.data?.whatsapp;

        final pills = [
          if (website != null)
            pill(
              Icons.public,
              "Book on website",
              l.navy,
              l.wash,
              () => LaunchService.openBooking(website),
            ),
          if (whatsapp != null)
            pill(
              Icons.chat_outlined,
              "WhatsApp",
              const Color(0xFF13804A),
              const Color(0xFF13804A).withValues(alpha: l.isDark ? 0.22 : 0.10),
              () => LaunchService.openLink("https://wa.me/$whatsapp"),
            ),
          ?directions,
        ];

        if (pills.isEmpty) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(spacing: 6, runSpacing: 6, children: pills),
        );
      },
    );
  }
}

/// "Which stops will you come for?" (Lokesh: join the whole day, or
/// only some stops). Answers the stop ids picked - an empty list for the
/// whole day - or null when closed.
Future<List<String>?> pickStopsToJoin(
  BuildContext context, {
  required String organiser,
  required List<DayStop> stops,
  required String action,
}) {
  return showModalBottomSheet<List<String>?>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.look.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (_) =>
        _JoinStops(organiser: organiser, stops: stops, action: action),
  );
}

class _JoinStops extends StatefulWidget {
  const _JoinStops({
    required this.organiser,
    required this.stops,
    required this.action,
  });

  final String organiser;
  final List<DayStop> stops;

  /// "Ask to join" or "Join".
  final String action;

  @override
  State<_JoinStops> createState() => _JoinStopsState();
}

class _JoinStopsState extends State<_JoinStops> {
  late final Set<String> _picked = {
    for (final s in widget.stops)
      if (s.id != null) s.id!,
  };

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final all = _picked.length == widget.stops.length;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
            const SizedBox(height: 14),
            Text(
              "${widget.action} ${widget.organiser}'s day",
              style: LookText.heading(23),
            ),
            Text(
              "Which stops will you come for?",
              style: LookText.hint(size: 14, color: l.soft),
            ),
            const SizedBox(height: 6),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final s in widget.stops)
                    if (s.id != null)
                      CheckboxListTile(
                        value: _picked.contains(s.id),
                        onChanged: (on) => setState(
                          () => on == true
                              ? _picked.add(s.id!)
                              : _picked.remove(s.id),
                        ),
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                        title: Text(s.activity, style: LookText.heading(16)),
                        subtitle: Text(
                          [
                            s.startTime,
                            s.placeName,
                          ].whereType<String>().join(" · "),
                        ),
                      ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.shield_outlined, size: 15, color: l.soft),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      "${widget.organiser} sees which stops you picked.",
                      style: TextStyle(fontSize: 12, color: l.soft),
                    ),
                  ),
                ],
              ),
            ),
            ElevatedButton(
              onPressed: _picked.isEmpty
                  ? null
                  : () => Navigator.pop(
                      context,
                      all ? const <String>[] : _picked.toList(),
                    ),
              child: Text(
                all
                    ? "${widget.action} the whole day"
                    : "${widget.action} ${_picked.length} ${_picked.length == 1 ? "stop" : "stops"}",
              ),
            ),
          ],
        ),
      ),
    );
  }
}
