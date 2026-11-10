import 'package:flutter/material.dart';

import '../services/launch_service.dart';
import '../services/tirumala_live_service.dart';
import '../theme/look.dart';
import 'look_widgets.dart';

/// "Darshan tickets": Free, ₹300 and ₹500 in one place, on the Tirupati
/// page under Tirumala live - Lokesh's sketch, 10 Nov 2026.
///
/// A card each, with a light on top: green available, red finished, grey
/// not open yet - each with its word, so it reads without colour too -
/// and no light where TTD hasn't said. Free (SSD tokens) is live: the
/// slot running, tokens left, and the hours in the queue without one -
/// Live in green with a green dot, Hours in orange with an orange dot.
/// TTD shows ₹300 and Srivani tickets left only after login, so their
/// cards say only what TTD's monthly notice says: grey until the sale,
/// then "Sale opened" with no light.
///
/// TTD's terms (Lokesh, 10 Nov 2026): credit Tirumala Tirupati
/// Devasthanams, show its information as it is - never a guess like "on
/// sale now" - never sell it, and say we're not a booking agent.
class DarshanTickets extends StatelessWidget {
  const DarshanTickets({
    super.key,
    required this.live,
    this.pulse,
    this.padding = EdgeInsets.zero,
  });

  final TirumalaLive live;

  /// The card's breathing animation, for the Live dot.
  final Animation<double>? pulse;

  final EdgeInsets padding;

  static const _bookUrl = "https://ttdevasthanams.ap.gov.in";

  static const _ssdFresh = Duration(hours: 3);
  static const _bulletinFresh = Duration(hours: 36);

  /// What each card shows, worked out once.
  static TicketView freeView(TirumalaLive live, DateTime now) {
    final s = live.ssd;
    final ssd =
        s != null && s.readAt != null && now.difference(s.readAt!) < _ssdFresh
        ? s
        : null;
    final q = live.queue;
    final queue =
        q != null &&
            q.postedAt != null &&
            now.difference(q.postedAt!) < _bulletinFresh &&
            q.freeDarshanHours != null
        ? q
        : null;

    final hours = queue == null
        ? "–"
        : queue.freeDarshanHoursTo != null
        ? "${_number(queue.freeDarshanHours!)}–${_number(queue.freeDarshanHoursTo!)}"
        : "~${_number(queue.freeDarshanHours!)}";
    final queueLine = queue == null
        ? ""
        : " Without a token, the queue is about ${hours.replaceFirst("~", "")} hours.";
    final left = ssd?.ticketsLeft;
    final day = ssd?.date == null ? "" : _day(ssd!.date!);

    // The schedule is on the same TTD page: read lately means the page was.
    final scheduleRead = live.schedule?.readAt;
    final pageRead =
        scheduleRead != null && now.difference(scheduleRead) < _ssdFresh;

    final TicketLight light;
    final String label, foot;
    if (ssd != null && left != null && left > 0) {
      light = TicketLight.green;
      label = "Available";
      foot =
          "Tokens for $day are being given now - free at TTD's counters in "
          "Tirupati, first come first served.";
    } else if (ssd != null && left != null) {
      light = TicketLight.red;
      label = "Finished";
      foot =
          "Tokens for $day are over.$queueLine Free at TTD's counters in Tirupati.";
    } else if (ssd != null) {
      light = TicketLight.grey;
      label = "Not open yet";
      foot = ssd.note ?? "TTD isn't showing SSD tokens right now.$queueLine";
    } else if (pageRead) {
      // TTD's page was read just now and has no SSD box (at night, or a
      // festival): say just that - no light, no guess.
      light = TicketLight.none;
      label = "Not shown now";
      foot = "TTD isn't showing SSD tokens on tirumala.org right now.$queueLine";
    } else {
      light = TicketLight.none;
      label = "See TTD's site";
      foot =
          "SSD token details aren't showing here right now - see "
          "tirumala.org.$queueLine";
    }

    return TicketView(
      light: light,
      label: label,
      price: "Free",
      name: "Sarva Darshan",
      sub: "Free SSD token",
      cols: [
        TicketCol(
          "Live",
          ssd?.slot == null ? "–" : "Slot ${ssd!.slot}",
          kind: ColKind.live,
        ),
        TicketCol(
          "Tokens left",
          left == null ? "–" : _count(left),
          kind: left == 0 ? ColKind.out : ColKind.plain,
        ),
        TicketCol("Hours", hours, kind: ColKind.hours),
      ],
      foot: foot,
    );
  }

  static TicketView saleView(TirumalaQuota? quota, bool srivani, DateTime now) {
    final at = srivani ? quota?.srivani : quota?.sed300;
    final price = srivani ? "₹500" : "₹300";
    final name = srivani ? "VIP Break Darshan" : "Special Entry Darshan";
    final sub = srivani ? "Srivani Trust · ₹10,000 donation" : "Booked online";

    TicketView view(
      TicketLight light,
      String label,
      List<TicketCol> cols,
      String foot,
    ) => TicketView(
      light: light,
      label: label,
      price: price,
      name: name,
      sub: sub,
      cols: cols,
      foot: foot,
    );

    // TTD's notice says when a sale opens - never how many tickets are
    // left (that's only after login on TTD's site). So the card says what
    // the notice says and nothing more: no "on sale now", no light we
    // can't know.
    if (quota == null || at == null || _monthOver(quota, now)) {
      return view(
        TicketLight.none,
        "See TTD's site",
        const [
          TicketCol("Next sale", "–"),
          TicketCol("For", "–"),
          TicketCol("Book", "Online"),
        ],
        "TTD announces each month's sale date on TTD News. It shows here "
            "once TTD posts it.",
      );
    }

    final forMonth = _month(quota.year, quota.month);
    final india = _india(at);
    final day = "${india.day} ${_months[india.month - 1]}";
    if (now.isBefore(at)) {
      return view(TicketLight.grey, "Not open yet", [
        TicketCol("Next sale", day),
        TicketCol("For", forMonth),
        const TicketCol("Book", "Online"),
      ], "Goes on sale ${_when(at)} on TTD's site.");
    }

    return view(
      TicketLight.none,
      "Sale opened",
      [
        TicketCol("Opened", day),
        TicketCol("For", forMonth),
        const TicketCol("Left", "See TTD"),
      ],
      "${_monthsFull[quota.month - 1]}'s tickets went on sale ${_when(at)}, "
          "as per TTD's notice. See how many are left on TTD's site.",
    );
  }

  /// Whether the month of TTD's notice has ended, in India.
  static bool _monthOver(TirumalaQuota quota, DateTime now) => !now.isBefore(
    DateTime.utc(
      quota.year,
      quota.month + 1,
    ).subtract(const Duration(hours: 5, minutes: 30)),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final now = DateTime.now();
    final views = [
      freeView(live, now),
      saleView(live.quota, false, now),
      saleView(live.quota, true, now),
    ];

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LookSection(
            title: "Darshan tickets",
            hint: "Free, ₹300 and ₹500 - all in one place.",
            padding: EdgeInsets.only(top: 24),
          ),
          for (final v in views)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _TicketCard(view: v, pulse: pulse),
            ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 16,
            runSpacing: 6,
            children: [
              _legend(context, TicketLight.green, "Available"),
              _legend(context, TicketLight.red, "Finished"),
              _legend(context, TicketLight.grey, "Not open yet"),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () => LaunchService.openLink(_bookUrl),
            style: FilledButton.styleFrom(
              backgroundColor: l.navy,
              foregroundColor: l.onNavy,
              minimumSize: const Size(0, 48),
              shape: const StadiumBorder(),
            ),
            icon: const Icon(Icons.confirmation_number_outlined, size: 18),
            label: const Text("Book on TTD's site"),
          ),
          const SizedBox(height: 10),
          Text(
            "Source: Tirumala Tirupati Devasthanams (TTD) - free tokens live "
            "from tirumala.org; ₹300 and ₹500 sale dates from TTD's monthly "
            "notice on TTD News. Tickets left for ₹300 and ₹500 show on "
            "TTD's site after you log in. Batasari is not part of TTD and is "
            "not a booking agent - book only on TTD's official site or app.",
            style: TextStyle(
              fontFamily: LookText.text,
              fontSize: 12,
              height: 1.4,
              color: l.faint,
            ),
          ),
        ],
      ),
    );
  }

  Widget _legend(BuildContext context, TicketLight light, String text) {
    final l = context.look;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: lightColour(l, light),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          text,
          style: TextStyle(
            fontFamily: LookText.text,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: l.soft,
          ),
        ),
      ],
    );
  }

  // ---- words and numbers ----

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
  static const _monthsFull = [
    "January",
    "February",
    "March",
    "April",
    "May",
    "June",
    "July",
    "August",
    "September",
    "October",
    "November",
    "December",
  ];
  static const _weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];

  static String _month(int year, int month) => "${_months[month - 1]} $year";

  static DateTime _india(DateTime t) =>
      t.toUtc().add(const Duration(hours: 5, minutes: 30));

  /// "Tue 10 Nov".
  static String _day(DateTime d) =>
      "${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}";

  /// An instant in India time: "Sat 24 Oct, 10:00 am".
  static String _when(DateTime at) {
    final i = _india(at);
    final hour = i.hour % 12 == 0 ? 12 : i.hour % 12;
    final minute = i.minute.toString().padLeft(2, "0");
    return "${_day(i)}, $hour:$minute ${i.hour < 12 ? "am" : "pm"}";
  }

  static String _number(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  /// 78228 -> "78,228"; 123456 -> "1,23,456".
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
}

/// Green available, red finished, grey not open yet - and none where TTD
/// hasn't said (₹300 and ₹500 after the sale opens).
enum TicketLight { green, red, grey, none }

enum ColKind { plain, live, hours, out }

class TicketCol {
  const TicketCol(this.label, this.value, {this.kind = ColKind.plain});

  final String label;
  final String value;
  final ColKind kind;
}

/// One darshan's card, worked out from the live reading.
class TicketView {
  const TicketView({
    required this.light,
    required this.label,
    required this.price,
    required this.name,
    required this.sub,
    required this.cols,
    required this.foot,
  });

  final TicketLight light;
  final String label;
  final String price;
  final String name;
  final String sub;
  final List<TicketCol> cols;
  final String foot;
}

Color lightColour(Look l, TicketLight light) => switch (light) {
  TicketLight.green => l.success,
  TicketLight.red => l.danger,
  TicketLight.grey => l.faint,
  TicketLight.none => l.rule,
};

/// Orange for Hours (Lokesh, 10 Nov 2026); lighter in dark.
Color _orange(Look l) =>
    l.isDark ? const Color(0xFFF2A65A) : const Color(0xFFC2620A);
const _orangeDot = Color(0xFFF28C28);

class _TicketCard extends StatelessWidget {
  const _TicketCard({required this.view, this.pulse});

  final TicketView view;
  final Animation<double>? pulse;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final light = lightColour(l, view.light);

    final (Color priceBg, Color priceFg) = switch (view.price) {
      "Free" => (
        l.success.withValues(alpha: l.isDark ? 0.18 : 0.10),
        l.success,
      ),
      "₹500" => (l.gold.withValues(alpha: l.isDark ? 0.18 : 0.12), l.gold),
      _ => (l.wash, l.navy),
    };

    return Semantics(
      container: true,
      label: "${view.name}: ${view.label}",
      child: DecoratedBox(
        decoration: l.card(radius: 22),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 5,
                child: ColoredBox(color: light),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 50,
                          height: 50,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: priceBg,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            view.price,
                            style: LookText.heading(
                              view.price == "Free" ? 14 : 17,
                              color: priceFg,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  view.name,
                                  style: TextStyle(
                                    fontFamily: LookText.text,
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    height: 1.2,
                                    color: l.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  view.sub,
                                  style: TextStyle(
                                    fontFamily: LookText.text,
                                    fontSize: 12.5,
                                    color: l.soft,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _statusPill(l, light),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      decoration: BoxDecoration(
                        color: l.canvas,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: IntrinsicHeight(
                        child: Row(
                          children: [
                            for (var i = 0; i < view.cols.length; i++) ...[
                              if (i > 0)
                                VerticalDivider(width: 1, color: l.rule),
                              Expanded(child: _col(l, view.cols[i])),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      view.foot,
                      style: TextStyle(
                        fontFamily: LookText.text,
                        fontSize: 12.5,
                        height: 1.4,
                        color: l.soft,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusPill(Look l, Color light) {
    final bg = switch (view.light) {
      TicketLight.green => l.success.withValues(alpha: l.isDark ? 0.18 : 0.10),
      TicketLight.red => l.danger.withValues(alpha: l.isDark ? 0.18 : 0.10),
      TicketLight.grey || TicketLight.none => l.raised,
    };
    final quiet =
        view.light == TicketLight.grey || view.light == TicketLight.none;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (view.light != TicketLight.none) ...[
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: light,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            view.label,
            style: TextStyle(
              fontFamily: LookText.text,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: quiet ? l.soft : light,
            ),
          ),
        ],
      ),
    );
  }

  Widget _col(Look l, TicketCol c) {
    final colour = switch (c.kind) {
      ColKind.live => l.success,
      ColKind.hours => _orange(l),
      ColKind.out => l.danger,
      ColKind.plain => l.ink,
    };
    final labelColour = switch (c.kind) {
      ColKind.live => l.success,
      ColKind.hours => _orange(l),
      _ => l.soft,
    };

    Widget dot(Color color, {bool breathe = false}) {
      final d = Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(color: color.withValues(alpha: 0.25), spreadRadius: 3),
          ],
        ),
      );
      final p = pulse;
      return breathe && p != null
          ? FadeTransition(
              opacity: Tween<double>(begin: 0.4, end: 1).animate(p),
              child: d,
            )
          : d;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (c.kind == ColKind.live) ...[
                dot(l.success, breathe: true),
                const SizedBox(width: 6),
              ],
              if (c.kind == ColKind.hours) ...[
                dot(_orangeDot),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  c.label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: LookText.caps(color: labelColour, size: 10),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            c.value,
            textAlign: TextAlign.center,
            style: LookText.heading(19, color: colour),
          ),
        ],
      ),
    );
  }
}
