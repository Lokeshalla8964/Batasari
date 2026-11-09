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
    this.ssdSource,
    this.bulletinSource,
  });

  final TirumalaSsd? ssd;
  final TirumalaQueue? queue;
  final TirumalaYesterday? yesterday;

  /// Where each part came from, for "TTD site".
  final String? ssdSource;
  final String? bulletinSource;

  bool get isEmpty => ssd == null && queue == null && yesterday == null;

  factory TirumalaLive.fromJson(Map<String, dynamic> json) {
    final sources = _map(json["sources"]);

    return TirumalaLive(
      ssd: TirumalaSsd.fromJson(_map(json["ssd"])),
      queue: TirumalaQueue.fromJson(_map(json["queue"])),
      yesterday: TirumalaYesterday.fromJson(_map(json["yesterday"])),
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
DateTime? _time(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
