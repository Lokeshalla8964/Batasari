import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/day_plan_model.dart';
import '../screens/explore/companion_trip_detail_screen.dart';
import '../services/companion_trip_service.dart';
import '../services/day_plan_service.dart';
import '../services/day_plan_ticker.dart';
import '../services/launch_service.dart';
import '../services/nearby_service.dart' show metresBetween;
import '../services/user_location.dart';
import '../theme/look.dart';

/// Home's Today card (Lokesh, 19-20 Oct 2026): on the day of a plan -
/// mine or one I joined - its stops as tick boxes. A stop ticks itself
/// when I get there (DayPlanTicker) and I can tick or untick any by
/// hand; the next stop says how far it is, with directions, and the
/// whole day opens on the map. Plans in the coming week show small
/// below.
class TodayPlans extends StatefulWidget {
  const TodayPlans({super.key});

  /// Home asks for a reload when pulled down.
  static final ValueNotifier<int> reload = ValueNotifier(0);

  @override
  State<TodayPlans> createState() => _TodayPlansState();
}

class _TodayPlansState extends State<TodayPlans> with WidgetsBindingObserver {
  List<MyDayPlan> _plans = const [];

  @override
  void initState() {
    super.initState();
    _load();
    TodayPlans.reload.addListener(_load);
    DayPlanTicker.ticked.addListener(_load);
    UserLocation.position.addListener(_moved);
    WidgetsBinding.instance.addObserver(this);
  }

  // Back from the map app on the day: fresh ticks.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _plans.isNotEmpty) _load();
  }

  @override
  void dispose() {
    TodayPlans.reload.removeListener(_load);
    DayPlanTicker.ticked.removeListener(_load);
    UserLocation.position.removeListener(_moved);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _moved() {
    if (mounted && _plans.isNotEmpty) setState(() {});
  }

  Future<void> _load() async {
    final today = CompanionTripService.todayInIndia;
    final plans = await DayPlanService.mine(
      today,
      today.add(const Duration(days: 7)),
    );

    if (!mounted) return;

    setState(() => _plans = plans);
    DayPlanTicker.watch(plans);
  }

  bool _isToday(DateTime d) {
    final t = CompanionTripService.todayInIndia;
    return d.year == t.year && d.month == t.month && d.day == t.day;
  }

  Future<void> _tick(MyDayPlan plan, DayStop stop) async {
    final id = stop.id;
    if (id == null) return;

    final on = !stop.ticked;

    // At once on screen; put back if it couldn't be saved.
    void show(DayStop s) {
      setState(() {
        _plans = [
          for (final p in _plans)
            p.id == plan.id
                ? p.withStops([for (final x in p.stops) x.id == id ? s : x])
                : p,
        ];
      });
    }

    show(
      on
          ? stop.copyWith(reachedAt: DateTime.now(), byHand: true)
          : stop.copyWith(clearReached: true),
    );

    if (!on) DayPlanTicker.untickedByHand(id);

    final ok = await DayPlanService.setTick(id, on, byHand: true);

    if (!mounted) return;

    if (!ok) {
      show(stop);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Couldn't save that. Check your connection."),
        ),
      );
    } else {
      DayPlanTicker.watch(_plans);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_plans.isEmpty) return const SizedBox.shrink();

    final today = [
      for (final p in _plans)
        if (_isToday(p.date)) p,
    ];
    // Only days still to come: a plan from yesterday isn't "coming".
    final now = CompanionTripService.todayInIndia;
    final later = [
      for (final p in _plans)
        if (!_isToday(p.date) && p.date.isAfter(now)) p,
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final p in today) _todayCard(p),
          for (final p in later.take(2)) _laterCard(p),
        ],
      ),
    );
  }

  static const _days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
  static const _months = [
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

  static bool get _inBackgroundToo =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  String _date(DateTime d) =>
      "${_days[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}";

  String _withWho(MyDayPlan p) => switch (p.withWho) {
    "family" => "Private · Family",
    "friends" => "Private · Friends",
    "colleagues" => "Private · Colleagues",
    _ => p.isPrivate ? "Private" : "Public",
  };

  /// The day's name, or "A day out in" its city - a long note isn't a name
  /// (as CompanionTrip.headline).
  String _titleOf(MyDayPlan p) {
    final t = p.title?.trim() ?? "";
    return t.isNotEmpty && t.length <= 48 ? t : "A day out in ${p.city}";
  }

  void _open(MyDayPlan p) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => CompanionTripDetailScreen(tripId: p.id)),
  );

  Widget _todayCard(MyDayPlan plan) {
    final l = context.look;
    final next = plan.next;
    final here = UserLocation.position.value;
    final title = _titleOf(plan);
    final others = plan.going - 1;

    return Container(
      margin: const EdgeInsets.only(top: 10),
      clipBehavior: Clip.antiAlias,
      decoration: l.card(radius: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => _open(plan),
            child: Container(
              color: l.isDark ? l.raised : l.navy,
              padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          "TODAY · ${_date(plan.date).toUpperCase()}",
                          style: const TextStyle(
                            fontSize: 11.5,
                            letterSpacing: 1.4,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFFFD0C4),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              plan.isPrivate
                                  ? Icons.lock_outline
                                  : Icons.public,
                              size: 12,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _withWho(plan),
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(title, style: LookText.heading(22, color: Colors.white)),
                  const SizedBox(height: 2),
                  Text(
                    "${others > 0 ? "With $others ${others == 1 ? "other" : "others"} · " : ""}"
                    "${plan.done} of ${plan.stops.length} done",
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
            child: Column(
              children: [
                for (var i = 0; i < plan.stops.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: l.rule),
                  _stopRow(
                    plan,
                    plan.stops[i],
                    here: here,
                    isNext: plan.stops[i].id == next?.id,
                  ),
                ],
              ],
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: DayPlanTicker.following,
            builder: (context, following, _) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 6),
              child: Row(
                children: [
                  Icon(Icons.place_outlined, size: 14, color: l.navy),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      following && _inBackgroundToo
                          ? "Following your day: stops tick themselves when "
                                "you reach them, even with Batasari closed. "
                                "Tap a box to tick or untick it."
                          : "Stops tick themselves when you reach the place. "
                                "Tap a box to tick or untick it.",
                      style: TextStyle(fontSize: 11.5, color: l.soft),
                    ),
                  ),
                  // The notification can't have a button: stopping is here.
                  if (following && _inBackgroundToo)
                    TextButton(
                      onPressed: DayPlanTicker.stopForToday,
                      child: const Text("Stop for today"),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (next != null && next.hasPlace)
                  OutlinedButton.icon(
                    onPressed: () => LaunchService.directionsTo(
                      lat: next.placeLat!,
                      lng: next.placeLng!,
                    ),
                    icon: const Icon(Icons.directions, size: 18),
                    label: Text("Directions to ${next.activity.toLowerCase()}"),
                  ),
                if (plan.stops.where((s) => s.hasPlace).length >= 2)
                  FilledButton.icon(
                    onPressed: () => _dayOnMap(plan),
                    icon: const Icon(Icons.map_outlined, size: 18),
                    label: const Text("Day on map"),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The day's stops on Google Maps, in order, from where the traveller
  /// is (up to nine stops on the way).
  void _dayOnMap(MyDayPlan plan) {
    final placed = [
      for (final s in plan.stops)
        if (s.hasPlace && !s.ticked) s,
    ];
    final stops = placed.isEmpty
        ? [
            for (final s in plan.stops)
              if (s.hasPlace) s,
          ]
        : placed;
    if (stops.isEmpty) return;

    String at(DayStop s) => "${s.placeLat},${s.placeLng}";
    final last = stops.last;
    final via = stops.take(stops.length - 1).take(9).map(at).join("|");

    LaunchService.openLink(
      "https://www.google.com/maps/dir/?api=1&destination=${at(last)}"
      "${via.isEmpty ? "" : "&waypoints=${Uri.encodeComponent(via)}"}",
    );
  }

  Widget _stopRow(
    MyDayPlan plan,
    DayStop s, {
    ({double lat, double lng})? here,
    required bool isNext,
  }) {
    final l = context.look;
    final reached = s.reachedAt;
    final away = here != null && s.hasPlace
        ? metresBetween(here.lat, here.lng, s.placeLat!, s.placeLng!)
        : null;
    final hereNow = away != null && away <= DayPlanTicker.nearMetres;

    String? line;
    if (reached != null) {
      final t = TimeOfDay.fromDateTime(reached);
      final when =
          "${t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod}:${t.minute.toString().padLeft(2, "0")}";
      line = s.byHand ? "Ticked by you" : "Reached $when";
    } else if (isNext && away != null) {
      final km = away / 1000;
      line =
          "next, ${km < 1 ? "$away m" : "${km.toStringAsFixed(km < 10 ? 1 : 0)} km"} away";
    }

    return InkWell(
      onTap: () => _tick(plan, s),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: reached != null ? l.success : Colors.transparent,
                border: reached != null
                    ? null
                    : Border.all(color: l.faint, width: 1.6),
              ),
              child: reached != null
                  ? const Icon(Icons.check, size: 15, color: Colors.white)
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
                            color: reached != null && !hereNow ? l.soft : l.ink,
                            decoration: reached != null && !hereNow
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                      if (hereNow) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: l.success,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: const Text(
                            "YOU'RE HERE",
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    [?line, ?s.placeName].join(" · "),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: l.soft),
                  ),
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

  Widget _laterCard(MyDayPlan plan) {
    final l = context.look;
    final title = _titleOf(plan);

    return InkWell(
      onTap: () => _open(plan),
      borderRadius: BorderRadius.circular(22),
      child: Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: l.card(radius: 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "${_date(plan.date).toUpperCase()} · DAY OUT",
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 1.4,
                fontWeight: FontWeight.w700,
                color: l.accent,
              ),
            ),
            const SizedBox(height: 3),
            Text(title, style: LookText.heading(17)),
            const SizedBox(height: 3),
            Text(
              plan.stops.map((s) => s.activity).join(" → "),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: l.soft),
            ),
          ],
        ),
      ),
    );
  }
}
