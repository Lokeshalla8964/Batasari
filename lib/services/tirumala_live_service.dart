import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

/// Tirumala's live status, as the backend last read it from TTD's own
/// pages (backend/tirumala-live.js): the SSD token box on tirumala.org,
/// and the morning bulletin on TTD News.
///
/// Every part may be missing - TTD down, or a bulletin worded in a way
/// the backend could not read - and the card shows only what is there.
class TirumalaLive {
  const TirumalaLive({
    this.ssd,
    this.queue,
    this.yesterday,
    this.schedule,
    this.quota,
    this.ssdSource,
    this.bulletinSource,
  });

  final TirumalaSsd? ssd;
  final TirumalaQueue? queue;
  final TirumalaYesterday? yesterday;

  /// Today's darshan and seva timings, from TTD's day schedule.
  final TirumalaSchedule? schedule;

  /// When ₹300 and Srivani (₹500) tickets go on sale, from TTD's
  /// monthly notice.
  final TirumalaQuota? quota;

  /// Where each part came from, for "TTD site".
  final String? ssdSource;
  final String? bulletinSource;

  bool get isEmpty =>
      ssd == null && queue == null && yesterday == null && schedule == null;

  factory TirumalaLive.fromJson(Map<String, dynamic> json) {
    final sources = _map(json["sources"]);

    return TirumalaLive(
      ssd: TirumalaSsd.fromJson(_map(json["ssd"])),
      queue: TirumalaQueue.fromJson(_map(json["queue"])),
      yesterday: TirumalaYesterday.fromJson(_map(json["yesterday"])),
      schedule: TirumalaSchedule.fromJson(_map(json["schedule"])),
      quota: TirumalaQuota.fromJson(_map(json["quota"])),
      ssdSource: _string(sources?["ssd"]),
      bulletinSource: _string(sources?["bulletin"]),
    );
  }
}

/// The Slotted Sarva Darshan box: the slot being issued now, the day
/// its tokens are for, and how many are left.
class TirumalaSsd {
  const TirumalaSsd({
    this.slot,
    this.date,
    this.ticketsLeft,
    this.note,
    this.readAt,
  });

  final String? slot;
  final DateTime? date;
  final int? ticketsLeft;

  /// TTD's own line under the numbers.
  final String? note;

  /// When the backend read it from tirumala.org.
  final DateTime? readAt;

  static TirumalaSsd? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;

    return TirumalaSsd(
      slot: _string(json["slot"]),
      date: _day(json["date"]),
      ticketsLeft: _int(json["ticketsLeft"]),
      note: _string(json["note"]),
      readAt: _time(json["readAt"]),
    );
  }
}

/// Today's queue, from TTD's morning bulletin: the waiting compartments
/// (or where the line has reached) and the hours for free darshan
/// without an SSD token.
class TirumalaQueue {
  const TirumalaQueue({
    this.date,
    this.compartments,
    this.queueNote,
    this.freeDarshanHours,
    this.freeDarshanHoursTo,
    this.postedAt,
  });

  final DateTime? date;
  final int? compartments;

  /// "Outside line at Krishna Teja guest house" - when the queue has
  /// gone past the compartments.
  final String? queueNote;

  final double? freeDarshanHours;

  /// The far end when TTD gives a range: "12 to 14 Hrs".
  final double? freeDarshanHoursTo;

  /// When TTD posted the bulletin.
  final DateTime? postedAt;

  static TirumalaQueue? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;

    return TirumalaQueue(
      date: _day(json["date"]),
      compartments: _int(json["compartments"]),
      queueNote: _string(json["queueNote"]),
      freeDarshanHours: _double(json["freeDarshanHours"]),
      freeDarshanHoursTo: _double(json["freeDarshanHoursTo"]),
      postedAt: _time(json["postedAt"]),
    );
  }
}

/// Yesterday's totals from the same bulletin.
class TirumalaYesterday {
  const TirumalaYesterday({
    this.date,
    this.pilgrims,
    this.tonsures,
    this.hundiCrore,
  });

  final DateTime? date;
  final int? pilgrims;
  final int? tonsures;
  final double? hundiCrore;

  static TirumalaYesterday? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;

    return TirumalaYesterday(
      date: _day(json["date"]),
      pilgrims: _int(json["pilgrims"]),
      tonsures: _int(json["tonsures"]),
      hundiCrore: _double(json["hundiCrore"]),
    );
  }
}

/// TTD's "Day Schedules" for one day (Lokesh, 10 Nov 2026): the sevas
/// and darshan hours in the temple's order - Suprabhatam before dawn
/// first, Ekanta Seva after midnight last. Times are India time, "HH:mm".
class TirumalaSchedule {
  const TirumalaSchedule({
    required this.items,
    this.date,
    this.weekday,
    this.readAt,
  });

  final DateTime? date;
  final String? weekday;
  final List<TirumalaSlot> items;

  /// When the backend read it from tirumala.org.
  final DateTime? readAt;

  static TirumalaSchedule? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;

    final items = <TirumalaSlot>[];
    for (final entry in (json["items"] as List? ?? const [])) {
      final slot = TirumalaSlot.fromJson(_map(entry));
      if (slot != null) items.add(slot);
    }
    if (items.isEmpty) return null;

    return TirumalaSchedule(
      items: items,
      date: _day(json["date"]),
      weekday: _string(json["weekday"]),
      readAt: _time(json["readAt"]),
    );
  }
}

/// TTD's monthly quota notice (Lokesh, 10 Nov 2026): when the ₹300
/// Special Entry Darshan and the Srivani (₹500 VIP break) tickets for a
/// month go on sale. TTD shows tickets left for them only after login.
class TirumalaQuota {
  const TirumalaQuota({
    required this.year,
    required this.month,
    this.sed300,
    this.srivani,
    this.link,
  });

  /// The month the tickets are for: January 2027 -> 2027, 1.
  final int year;
  final int month;

  /// When they go on sale - an instant; India time is 5:30 ahead of UTC.
  final DateTime? sed300;
  final DateTime? srivani;

  final String? link;

  static TirumalaQuota? fromJson(Map<String, dynamic>? json) {
    final m = RegExp(
      r"^(\d{4})-(\d{2})$",
    ).firstMatch(_string(json?["forMonth"]) ?? "");
    if (m == null) return null;

    final link = _string(json?["link"]);

    return TirumalaQuota(
      year: int.parse(m[1]!),
      month: int.parse(m[2]!),
      sed300: _time(json?["sed300"]),
      srivani: _time(json?["srivani"]),
      link: link != null && link.startsWith("https://news.tirumala.org/")
          ? link
          : null,
    );
  }
}

/// One line of the day: "07:00"-"19:00" Darshanam.
class TirumalaSlot {
  const TirumalaSlot({
    required this.from,
    required this.name,
    this.to,
    this.closed = false,
  });

  /// "HH:mm", India time.
  final String from;
  final String? to;
  final String name;

  /// Pilgrims don't attend it: TTD's "(Ekantam)", and Ekanta Seva.
  final bool closed;

  bool get isDarshan => name.toLowerCase().startsWith("darshan");

  static final _hhmm = RegExp(r"^\d{2}:\d{2}$");

  static TirumalaSlot? fromJson(Map<String, dynamic>? json) {
    final from = _string(json?["from"]);
    final name = _string(json?["name"]);
    if (from == null || name == null || !_hhmm.hasMatch(from)) return null;

    final to = _string(json?["to"]);

    return TirumalaSlot(
      from: from,
      to: to != null && _hhmm.hasMatch(to) ? to : null,
      name: name,
      closed: json?["closed"] == true,
    );
  }
}

class TirumalaLiveService {
  const TirumalaLiveService._();

  /// The backend's latest reading. Null when it cannot be reached or
  /// says nothing usable - the card then keeps what it last showed.
  static Future<TirumalaLive?> fetch() async {
    try {
      final response = await http
          .get(Uri.parse("${ApiConfig.baseUrl}/api/tirumala/live"))
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        return null;
      }

      final data = jsonDecode(response.body);

      if (data is! Map<String, dynamic> || data["success"] != true) {
        return null;
      }

      return TirumalaLive.fromJson(data);
    } catch (e) {
      debugPrint("TirumalaLiveService: could not load - $e");

      return null;
    }
  }
}

Map<String, dynamic>? _map(Object? v) => v is Map<String, dynamic> ? v : null;

String? _string(Object? v) =>
    v is String && v.trim().isNotEmpty ? v.trim() : null;

int? _int(Object? v) => v is num ? v.toInt() : null;

double? _double(Object? v) => v is num ? v.toDouble() : null;

/// "2026-11-10" -> that day, local.
DateTime? _day(Object? v) {
  if (v is! String) return null;

  final d = DateTime.tryParse(v);

  return d == null ? null : DateTime(d.year, d.month, d.day);
}

/// An ISO time in UTC -> local time.
DateTime? _time(Object? v) =>
    v is String ? DateTime.tryParse(v)?.toLocal() : null;
