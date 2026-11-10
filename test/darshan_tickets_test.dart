import 'package:flutter_test/flutter_test.dart';

import 'package:batasari/services/tirumala_live_service.dart';
import 'package:batasari/widgets/darshan_tickets.dart';

/// The Darshan tickets cards say only what TTD says (TTD's terms, Lokesh,
/// 10 Nov 2026): never "on sale now" for ₹300 or ₹500 - TTD shows tickets
/// left only after login - and no light where TTD hasn't said.
void main() {
  // TTD's real notice of 17 Oct 2026: January 2027's ₹300 tickets on sale
  // Sat 24 Oct at 10 am India time, Srivani on Fri 23 Oct at 11 am.
  final sed300 = DateTime.utc(2026, 10, 24, 4, 30);
  final srivani = DateTime.utc(2026, 10, 23, 5, 30);
  final january = TirumalaQuota(
    year: 2027,
    month: 1,
    sed300: sed300,
    srivani: srivani,
  );

  group("₹300 and ₹500", () {
    test("before the sale: grey, Not open yet, with TTD's date", () {
      final v = DarshanTickets.saleView(
        january,
        false,
        DateTime.utc(2026, 10, 20),
      );

      expect(v.light, TicketLight.grey);
      expect(v.label, "Not open yet");
      expect(v.cols.first.value, "24 Oct");
      expect(v.cols[1].value, "Jan 2027");
      expect(v.foot, contains("Goes on sale Sat 24 Oct, 10:00 am"));
    });

    test("once the sale opens: Sale opened, no light, never on sale now", () {
      for (final now in [
        sed300.add(const Duration(minutes: 1)),
        sed300.add(const Duration(days: 10)),
      ]) {
        final v = DarshanTickets.saleView(january, false, now);

        expect(v.light, TicketLight.none);
        expect(v.label, "Sale opened");
        expect(v.cols.map((c) => "${c.label}: ${c.value}"), [
          "Opened: 24 Oct",
          "For: Jan 2027",
          "Left: See TTD",
        ]);
        expect(v.foot, contains("as per TTD's notice"));
        expect("${v.label} ${v.foot}".toLowerCase(), isNot(contains("now")));
      }
    });

    test("Srivani reads its own date", () {
      final v = DarshanTickets.saleView(
        january,
        true,
        DateTime.utc(2026, 11, 10),
      );

      expect(v.price, "₹500");
      expect(v.label, "Sale opened");
      expect(v.cols.first.value, "23 Oct");
    });

    test("no notice, or its month is over: no light, see TTD's site", () {
      final none = DarshanTickets.saleView(null, false, DateTime.utc(2026, 11));
      // 1 Feb 2027, 00:00 in India - January is over.
      final over = DarshanTickets.saleView(
        january,
        false,
        DateTime.utc(2027, 1, 31, 18, 30),
      );
      final lastDay = DarshanTickets.saleView(
        january,
        false,
        DateTime.utc(2027, 1, 31, 18, 29),
      );

      for (final v in [none, over]) {
        expect(v.light, TicketLight.none);
        expect(v.label, "See TTD's site");
        expect(v.cols.first.value, "–");
      }
      expect(lastDay.label, "Sale opened");
    });
  });

  group("Free (SSD tokens)", () {
    final now = DateTime.utc(2026, 11, 10, 18);
    final fresh = now.subtract(const Duration(minutes: 2));
    TirumalaLive live({TirumalaSsd? ssd, DateTime? pageReadAt}) =>
        TirumalaLive(
          ssd: ssd,
          schedule: pageReadAt == null
              ? null
              : TirumalaSchedule(items: const [], readAt: pageReadAt),
        );

    test("TTD's count: green with tokens left, red at none", () {
      final open = DarshanTickets.freeView(
        live(
          ssd: TirumalaSsd(
            slot: "1",
            date: DateTime(2026, 11, 11),
            ticketsLeft: 1200,
            readAt: fresh,
          ),
        ),
        now,
      );
      final over = DarshanTickets.freeView(
        live(
          ssd: TirumalaSsd(
            slot: "1",
            date: DateTime(2026, 11, 11),
            ticketsLeft: 0,
            readAt: fresh,
          ),
        ),
        now,
      );

      expect(open.light, TicketLight.green);
      expect(open.label, "Available");
      expect(over.light, TicketLight.red);
      expect(over.label, "Finished");
    });

    test("TTD's page read just now, but no SSD box: says just that", () {
      final v = DarshanTickets.freeView(live(pageReadAt: fresh), now);

      expect(v.light, TicketLight.none);
      expect(v.label, "Not shown now");
      expect(v.foot, startsWith("TTD isn't showing SSD tokens"));
    });

    test("nothing read lately: no light, no guess", () {
      for (final l in [
        live(),
        live(
          ssd: TirumalaSsd(
            ticketsLeft: 500,
            readAt: now.subtract(const Duration(hours: 4)),
          ),
          pageReadAt: now.subtract(const Duration(hours: 4)),
        ),
      ]) {
        final v = DarshanTickets.freeView(l, now);

        expect(v.light, TicketLight.none);
        expect(v.label, "See TTD's site");
      }
    });
  });
}
