import 'dart:async';

import 'package:flutter/material.dart';

import '../services/launch_service.dart';
import '../services/temple_music.dart';
import '../services/tirumala_live_service.dart';
import '../theme/look.dart';
import 'look_widgets.dart';

/// "Tirumala live", on the home page and on trips to Tirupati: the SSD
/// tokens being issued now, today's wait for free darshan, and
/// yesterday's totals - straight from TTD's website, read by the
/// backend (backend/tirumala-live.js).
///
/// Lokesh, 9 Nov 2026: filled in by the backend itself, with nobody
/// typing it in, and refreshed every 30-60 seconds. It asks every 45
/// seconds while the app is open, keeps the last good answer when a
/// refresh fails, and draws nothing until there is something to show.
/// A reading too old to be called live is left out, never shown as now.
class TirumalaLiveCard extends StatefulWidget {
  const TirumalaLiveCard({super.key});

  @override
  State<TirumalaLiveCard> createState() => _TirumalaLiveCardState();
}

class _TirumalaLiveCardState extends State<TirumalaLiveCard>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static const _every = Duration(seconds: 45);

  // How old each part may be and still be shown. The SSD box is read
  // every 2 minutes, so 3 hours old means TTD has been down a while;
  // the bulletin comes once a day, about 8 am.
  static const _ssdFresh = Duration(hours: 3);
  static const _bulletinFresh = Duration(hours: 36);

  /// Shared by every card, so the home page and a trip opened from it
  /// show the same reading at once, with no blank moment.
  static TirumalaLive? _shared;

  TirumalaLive? _live = _shared;

  /// The last refresh failed: the dot goes grey, the reading stays.
  bool _failed = false;

  bool _loading = false;
  Timer? _timer;

  /// The full list of today's timings is open.
  bool _allTimings = false;

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _startTimer();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // A steady dot for people who turn animations off.
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
      _pulse.value = 1;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // No asking while the app is in the background; a fresh look the
    // moment it comes back.
    if (state == AppLifecycleState.resumed) {
      _load();
      _startTimer();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(_every, (_) => _load());
  }

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;

    final got = await TirumalaLiveService.fetch();

    _loading = false;
    if (!mounted) return;

    setState(() {
      if (got != null && !got.isEmpty) {
        _live = got;
        _shared = got;
        _failed = false;
      } else {
        _failed = true;
      }
    });
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final live = _live;

    if (live == null) {
      return const SizedBox.shrink();
    }

    final now = DateTime.now();
    final ssd = _freshSsd(live.ssd, now);
    final queue = _freshQueue(live.queue, now);
    final yesterday = _freshYesterday(live.yesterday, now);
    final schedule = _freshSchedule(live.schedule, now);

    final blocks = <Widget>[
      if (ssd != null) _ssdBlock(ssd, now),
      if (queue != null) _queueBlock(queue, now),
      if (yesterday != null) _yesterdayBlock(yesterday, now),
      if (schedule != null) _scheduleBlock(schedule),
    ];

    if (blocks.isEmpty) {
      return const SizedBox.shrink();
    }

    final l = context.look;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LookSection(
          title: "Tirumala live",
          hint: "Straight from TTD's website, kept up to date.",
          action: "TTD site",
          onAction: () => LaunchService.openLink(
            live.ssdSource ?? "https://www.tirumala.org/",
          ),
        ),
        _musicRow(),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: LookCard(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < blocks.length; i++) ...[
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Container(height: 1, color: l.rule),
                    ),
                  blocks[i],
                ],
                const SizedBox(height: 14),
                Text(
                  "Source: TTD - tirumala.org and TTD News. Numbers can "
                  "change by the time you get there.",
                  style: _small(l.faint),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// The running SSD slot, the day it is for, and the tickets left.
  Widget _ssdBlock(TirumalaSsd ssd, DateTime now) {
    final l = context.look;
    final left = ssd.ticketsLeft;
    final readAt = ssd.readAt;
    final date = ssd.date;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _labelRow(
          "SSD tokens",
          trailing: readAt == null ? null : "Updated ${_when(readAt, now)}",
          live: true,
        ),
        const SizedBox(height: 8),
        Text(
          ssd.slot != null ? "Slot ${ssd.slot} running" : "SSD tokens",
          style: LookText.heading(22, color: l.ink),
        ),
        if (date != null) ...[
          const SizedBox(height: 3),
          Text("Tokens for ${_dayFrom(date, now)}", style: _body(l.soft)),
        ],
        if (left != null) ...[
          const SizedBox(height: 6),
          Text(
            left == 0
                ? "No tickets left for that day"
                : "${_count(left)} tickets left",
            style: TextStyle(
              fontFamily: LookText.text,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: left == 0 ? l.danger : l.success,
            ),
          ),
        ],
        // The numbers are missing - tokens stopped for a festival, say:
        // TTD's own line says why.
        if (ssd.slot == null && date == null && ssd.note != null) ...[
          const SizedBox(height: 6),
          Text(ssd.note!, style: _body(l.soft)),
        ],
      ],
    );
  }

  /// Today's wait for free darshan, and where the queue has reached.
  Widget _queueBlock(TirumalaQueue q, DateTime now) {
    final l = context.look;
    final hours = q.freeDarshanHours;
    final to = q.freeDarshanHoursTo;
    final postedAt = q.postedAt;
    final date = q.date;

    final where =
        q.queueNote ??
        (q.compartments != null ? "${q.compartments} compartments full" : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _labelRow(
          "Free darshan · ${date == null || _sameDay(date, now) ? "today" : _day(date)}",
          trailing: postedAt == null ? null : "TTD, ${_when(postedAt, now)}",
        ),
        const SizedBox(height: 8),
        if (hours != null) ...[
          Text(
            to != null
                ? "About ${_number(hours)}-${_number(to)} hours"
                : "About ${_number(hours)} ${hours == 1 ? "hour" : "hours"}",
            style: LookText.heading(22, color: l.ink),
          ),
          const SizedBox(height: 3),
          Text("Wait without an SSD token", style: _body(l.soft)),
        ],
        if (where != null) ...[
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(Icons.place_outlined, size: 17, color: l.ink),
              ),
              const SizedBox(width: 6),
              Expanded(child: Text(where, style: _body(l.ink))),
            ],
          ),
        ],
      ],
    );
  }

  /// Yesterday's pilgrims, tonsures and hundi.
  Widget _yesterdayBlock(TirumalaYesterday y, DateTime now) {
    final l = context.look;
    final date = y.date;
    final wasYesterday =
        date == null || _sameDay(date, now.subtract(const Duration(days: 1)));

    final stats = <(String, String)>[
      if (y.pilgrims != null) (_count(y.pilgrims!), "pilgrims"),
      if (y.tonsures != null) (_count(y.tonsures!), "tonsures"),
      if (y.hundiCrore != null) (_rupees(y.hundiCrore!), "hundi"),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _labelRow(wasYesterday ? "Yesterday" : _day(date)),
        const SizedBox(height: 8),
        if (stats.isEmpty)
          Text("No totals yet.", style: _body(l.soft))
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (value, label) in stats)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(value, style: LookText.heading(18, color: l.ink)),
                      const SizedBox(height: 2),
                      Text(label, style: _small(l.soft)),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }

  // ============================================================
  // MUSIC AND SVBC (Lokesh, 10 Nov 2026)
  // ============================================================

  // TTD's own channel, as svbcttd.com links it: songs and chants in
  // Telugu, Tamil and Kannada - theirs to play, so we link to them.
  static const _svbcRadio = "https://www.mslivecdn.com/svbcradio/";
  static const _svbcYouTube = "https://www.youtube.com/user/svbcttd";

  Widget _musicRow() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ValueListenableBuilder<bool>(
            valueListenable: TempleMusic.playing,
            builder: (context, on, _) => _pill(
              icon: on ? Icons.pause_rounded : Icons.music_note_rounded,
              label: on ? "Pause temple music" : "Play temple music",
              selected: on,
              toggle: true,
              onTap: TempleMusic.toggle,
            ),
          ),
          _pill(
            icon: Icons.radio_rounded,
            label: "SVBC Radio",
            external: true,
            onTap: () => LaunchService.openLink(_svbcRadio),
          ),
          _pill(
            icon: Icons.smart_display_outlined,
            label: "SVBC on YouTube",
            external: true,
            onTap: () => LaunchService.openLink(_svbcYouTube),
          ),
        ],
      ),
    );
  }

  Widget _pill({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool selected = false,
    bool toggle = false,
    bool external = false,
  }) {
    final l = context.look;
    final fg = selected ? l.onNavy : l.ink;

    return Semantics(
      button: true,
      toggled: toggle ? selected : null,
      child: Material(
        color: selected ? l.navy : l.surface,
        shape: StadiumBorder(
          side: BorderSide(color: selected ? l.navy : l.rule),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: fg),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: LookText.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
                if (external) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.north_east_rounded, size: 14, color: l.soft),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // TODAY'S TIMINGS (Lokesh, 10 Nov 2026)
  // ============================================================

  /// What is on now and next at a glance; the whole day on a tap.
  Widget _scheduleBlock(TirumalaSchedule s) {
    final l = context.look;
    final india = _indiaNow();
    final nowM = _dayMinutes(
      "${india.hour.toString().padLeft(2, "0")}:"
      "${india.minute.toString().padLeft(2, "0")}",
    );
    final today = DateTime(india.year, india.month, india.day);
    final date = s.date;

    // Before 2 am it is still the previous day's schedule at the temple.
    final live =
        date != null &&
        (_sameDay(date, today) ||
            (nowM >= 1440 &&
                _sameDay(date, today.subtract(const Duration(days: 1)))));

    final current = <TirumalaSlot>[];
    TirumalaSlot? next;
    if (live) {
      for (final slot in s.items) {
        if (_isNow(slot, nowM)) {
          current.add(slot);
        } else if (nowM < _dayMinutes(slot.from) && next == null) {
          next = slot;
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _labelRow(
          "Today's timings",
          trailing: date == null
              ? s.weekday
              : live
              ? _day(date)
              : "TTD's list for ${_day(date)}",
        ),
        const SizedBox(height: 10),
        for (final slot in current) _slotLine(slot, now: true),
        if (next != null) _slotLine(next, next: true),
        if (live && current.isEmpty && next == null)
          Text("Today's sevas are over.", style: _body(l.soft)),
        if (_allTimings) ...[
          const SizedBox(height: 4),
          Container(height: 1, color: l.rule),
          const SizedBox(height: 10),
          for (final slot in s.items)
            _slotLine(
              slot,
              now: live && current.contains(slot),
              done: live && _isDone(slot, nowM),
            ),
        ],
        TextButton(
          onPressed: () => setState(() => _allTimings = !_allTimings),
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: const Size(0, 36),
            foregroundColor: l.ink,
          ),
          child: Text(
            _allTimings ? "Hide the full list" : "All of today's timings",
            style: TextStyle(
              fontFamily: LookText.text,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.underline,
              decorationColor: l.ink,
            ),
          ),
        ),
        Text(
          "From TTD's daily schedule, in India time. Sevas are for "
          "seva-ticket holders; Darshanam is when pilgrims in the queue get "
          "darshan.",
          style: _small(l.soft),
        ),
      ],
    );
  }

  /// One line of the day: its time, its name, and Now, Next or Closed
  /// to pilgrims.
  Widget _slotLine(
    TirumalaSlot slot, {
    bool now = false,
    bool next = false,
    bool done = false,
  }) {
    final l = context.look;

    final tags = <(String, Color, Color)>[
      if (now) ("Now", l.success, Colors.white),
      if (next) ("Next", l.wash, l.navy),
      if (slot.closed) ("Closed to pilgrims", l.raised, l.soft),
    ];

    return Opacity(
      opacity: done ? 0.45 : 1,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: now
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
            : EdgeInsets.zero,
        decoration: now
            ? BoxDecoration(
                color: l.success.withValues(alpha: l.isDark ? 0.16 : 0.10),
                borderRadius: BorderRadius.circular(12),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_slotTime(slot), style: _small(l.soft)),
            const SizedBox(height: 2),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  slot.name,
                  style: TextStyle(
                    fontFamily: LookText.text,
                    fontSize: 14.5,
                    height: 1.35,
                    fontWeight: slot.isDarshan
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: slot.closed ? l.soft : l.ink,
                  ),
                ),
                for (final (text, bg, fg) in tags)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      text,
                      style: TextStyle(
                        fontFamily: LookText.text,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _labelRow(String label, {String? trailing, bool live = false}) {
    final l = context.look;

    return Row(
      children: [
        if (live) ...[_dot(), const SizedBox(width: 8)],
        Expanded(child: CapsLabel(label)),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          Text(trailing, style: _small(l.soft)),
        ],
      ],
    );
  }

  /// The live dot: green and breathing; grey when the last refresh
  /// failed and the reading on screen is the one before.
  Widget _dot() {
    final l = context.look;

    return FadeTransition(
      opacity: Tween<double>(begin: 0.35, end: 1).animate(_pulse),
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: _failed ? l.faint : l.success,
          shape: BoxShape.circle,
        ),
      ),
    );
  }

  // ============================================================
  // WHAT IS FRESH ENOUGH TO SHOW
  // ============================================================

  TirumalaSsd? _freshSsd(TirumalaSsd? s, DateTime now) {
    final at = s?.readAt;
    return at != null && now.difference(at) < _ssdFresh ? s : null;
  }

  TirumalaQueue? _freshQueue(TirumalaQueue? q, DateTime now) {
    final at = q?.postedAt;
    return at != null && now.difference(at) < _bulletinFresh ? q : null;
  }

  TirumalaSchedule? _freshSchedule(TirumalaSchedule? s, DateTime now) {
    final at = s?.readAt;
    return at != null && now.difference(at) < _bulletinFresh ? s : null;
  }

  /// India time now, wherever the phone is: TTD's times are India time.
  static DateTime _indiaNow() =>
      DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));

  /// Minutes into the temple's day: 02:30 first, past midnight last.
  static int _dayMinutes(String hhmm) {
    final parts = hhmm.split(":");
    final m = int.parse(parts[0]) * 60 + int.parse(parts[1]);
    return m < 120 ? m + 1440 : m;
  }

  static int _endMinutes(TirumalaSlot slot) {
    final to = slot.to;
    return to == null ? _dayMinutes(slot.from) + 15 : _dayMinutes(to);
  }

  static bool _isNow(TirumalaSlot slot, int nowM) =>
      nowM >= _dayMinutes(slot.from) && nowM < _endMinutes(slot);

  static bool _isDone(TirumalaSlot slot, int nowM) => nowM >= _endMinutes(slot);

  /// "19:00" -> "7:00 pm".
  static String _clock12(String hhmm) {
    final parts = hhmm.split(":");
    final h = int.parse(parts[0]);
    return "${h % 12 == 0 ? 12 : h % 12}:${parts[1]} ${h < 12 ? "am" : "pm"}";
  }

  static String _slotTime(TirumalaSlot s) {
    final to = s.to;
    return to == null
        ? _clock12(s.from)
        : "${_clock12(s.from)} – ${_clock12(to)}";
  }

  TirumalaYesterday? _freshYesterday(TirumalaYesterday? y, DateTime now) {
    final date = y?.date;
    return date != null && now.difference(date) < const Duration(days: 3)
        ? y
        : null;
  }

  // ============================================================
  // WORDS AND NUMBERS
  // ============================================================

  TextStyle _body(Color color) => TextStyle(
    fontFamily: LookText.text,
    fontSize: 14,
    height: 1.35,
    color: color,
  );

  TextStyle _small(Color color) => TextStyle(
    fontFamily: LookText.text,
    fontSize: 12,
    height: 1.35,
    color: color,
  );

  static const _weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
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

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// "Tue 10 Nov".
  static String _day(DateTime d) =>
      "${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}";

  /// "today", "tomorrow, Tue 10 Nov", or "Tue 10 Nov".
  static String _dayFrom(DateTime d, DateTime now) {
    if (_sameDay(d, now)) return "today";
    if (_sameDay(d, now.add(const Duration(days: 1)))) {
      return "tomorrow, ${_day(d)}";
    }
    return _day(d);
  }

  /// "10:20 pm" today, "Sun 9 Nov, 10:20 pm" on another day.
  static String _when(DateTime t, DateTime now) {
    final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final clock =
        "$hour:${t.minute.toString().padLeft(2, "0")} ${t.hour < 12 ? "am" : "pm"}";
    return _sameDay(t, now) ? clock : "${_day(t)}, $clock";
  }

  /// 78228 -> "78,228"; 123456 -> "1,23,456" (Indian grouping).
  static String _count(int n) {
    final digits = n.abs().toString();
    if (digits.length <= 3) return n < 0 ? "-$digits" : digits;

    final last = digits.substring(digits.length - 3);
    var rest = digits.substring(0, digits.length - 3);
    final groups = <String>[];

    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);

    return "${n < 0 ? "-" : ""}${groups.join(",")},$last";
  }

  /// 15.0 -> "15", 4.5 -> "4.5".
  static String _number(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  /// Crores: 4.01 -> "₹4.01 Cr"; under a crore in lakhs: 0.955 -> "₹95.5 L".
  static String _rupees(double crore) => crore >= 1
      ? "₹${crore.toStringAsFixed(2)} Cr"
      : "₹${_number(double.parse((crore * 100).toStringAsFixed(1)))} L";
}
