import 'dart:math' as math;

/// One stop of a day plan (supabase/v13_day_plans.sql): "Lunch at Hotel
/// Shadab, 12:30 PM". Words and a place only - the place's website or
/// WhatsApp always comes from Batasari's server, never from the plan.
class DayStop {
  /// Null until the stop is saved.
  final String? id;

  /// One of CompanionTrip.activities, or the organiser's own words
  /// ("Snow World").
  final String activity;

  final String? placeName;
  final double? placeLat;
  final double? placeLng;

  /// The place on the map ("node/123") or on Wikidata ("wikidata/Q1"),
  /// for its checked links.
  final String? placeRef;

  /// "9:00 AM".
  final String? startTime;

  /// On the day: when I reached it (or ticked it), and whether by hand.
  final DateTime? reachedAt;
  final bool byHand;

  /// On the day: everyone on the plan who has reached it.
  final List<StopReach> reached;

  const DayStop({
    this.id,
    required this.activity,
    this.placeName,
    this.placeLat,
    this.placeLng,
    this.placeRef,
    this.startTime,
    this.reachedAt,
    this.byHand = false,
    this.reached = const [],
  });

  bool get hasPlace => placeLat != null && placeLng != null;
  bool get ticked => reachedAt != null;

  /// What a list shows: the place, or the activity when there's none.
  String get where =>
      placeName?.trim().isNotEmpty == true ? placeName! : activity;

  DayStop copyWith({
    String? activity,
    String? placeName,
    double? placeLat,
    double? placeLng,
    String? placeRef,
    String? startTime,
    bool clearPlace = false,
    DateTime? reachedAt,
    bool clearReached = false,
    bool? byHand,
    List<StopReach>? reached,
  }) {
    return DayStop(
      id: id,
      activity: activity ?? this.activity,
      placeName: clearPlace ? null : placeName ?? this.placeName,
      placeLat: clearPlace ? null : placeLat ?? this.placeLat,
      placeLng: clearPlace ? null : placeLng ?? this.placeLng,
      placeRef: clearPlace ? null : placeRef ?? this.placeRef,
      startTime: startTime ?? this.startTime,
      reachedAt: clearReached ? null : reachedAt ?? this.reachedAt,
      byHand: byHand ?? this.byHand,
      reached: reached ?? this.reached,
    );
  }

  /// What save_day_plan_stops() takes.
  Map<String, dynamic> toSave() => {
    "id": ?id,
    "activity": activity.trim(),
    "place_name": placeName?.trim(),
    "place_lat": placeLat,
    "place_lng": placeLng,
    "place_ref": placeRef,
    "start_time": startTime,
  };

  factory DayStop.fromJson(Map<String, dynamic> json) {
    double? asDouble(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse("${v ?? ""}");

    return DayStop(
      id: json["id"]?.toString(),
      activity: json["activity"]?.toString() ?? "",
      placeName: json["place_name"]?.toString(),
      placeLat: asDouble(json["place_lat"]),
      placeLng: asDouble(json["place_lng"]),
      placeRef: json["place_ref"]?.toString(),
      startTime: json["start_time"]?.toString(),
      reachedAt: DateTime.tryParse(
        json["reached_at"]?.toString() ?? "",
      )?.toLocal(),
      byHand: json["by_hand"] == true,
    );
  }
}

/// Someone on the plan who has reached a stop - a first name and photo,
/// never where they are.
class StopReach {
  final String userId;
  final String name;
  final String? avatarUrl;
  final DateTime reachedAt;

  const StopReach({
    required this.userId,
    required this.name,
    this.avatarUrl,
    required this.reachedAt,
  });

  factory StopReach.fromJson(Map<String, dynamic> json) => StopReach(
    userId: json["user_id"]?.toString() ?? "",
    name: json["name"]?.toString() ?? "Traveller",
    avatarUrl: json["avatar_url"]?.toString(),
    reachedAt:
        DateTime.tryParse(json["reached_at"]?.toString() ?? "")?.toLocal() ??
        DateTime.now(),
  );
}

/// A day plan I'm in, as Home's Today card shows it (my_day_plans).
class MyDayPlan {
  final String id;
  final String city;
  final String? title;
  final DateTime date;
  final bool isPrivate;
  final String? withWho;
  final bool mine;

  /// Me and everyone who joined.
  final int going;
  final List<DayStop> stops;

  const MyDayPlan({
    required this.id,
    required this.city,
    this.title,
    required this.date,
    this.isPrivate = false,
    this.withWho,
    this.mine = false,
    this.going = 1,
    this.stops = const [],
  });

  int get done => stops.where((s) => s.ticked).length;

  /// The first stop not yet reached; null when the day is done.
  DayStop? get next {
    for (final s in stops) {
      if (!s.ticked) return s;
    }
    return null;
  }

  MyDayPlan withStops(List<DayStop> stops) => MyDayPlan(
    id: id,
    city: city,
    title: title,
    date: date,
    isPrivate: isPrivate,
    withWho: withWho,
    mine: mine,
    going: going,
    stops: stops,
  );

  factory MyDayPlan.fromJson(Map<String, dynamic> json) => MyDayPlan(
    id: json["id"]?.toString() ?? "",
    city: json["city"]?.toString() ?? "",
    title: json["notes"]?.toString(),
    date:
        DateTime.tryParse(json["trip_date"]?.toString() ?? "") ??
        DateTime.now(),
    isPrivate: json["visibility"] == "private",
    withWho: json["with_who"]?.toString(),
    mine: json["mine"] == true,
    going: json["going"] is num ? (json["going"] as num).toInt() : 1,
    stops: [
      for (final s in (json["stops"] as List? ?? const []))
        DayStop.fromJson(Map<String, dynamic>.from(s as Map)),
    ],
  );
}

/// Getting from one stop to the next, roughly: the straight line, a
/// third longer by road, at city speed. Good enough to say "about 20 min"
/// and to notice a plan that leaves no time.
class StopTravel {
  final int metres;
  final int minutes;

  const StopTravel(this.metres, this.minutes);

  static StopTravel between(DayStop a, DayStop b) {
    if (!a.hasPlace || !b.hasPlace) return const StopTravel(0, 0);

    final straight = _metres(
      a.placeLat!,
      a.placeLng!,
      b.placeLat!,
      b.placeLng!,
    );
    final road = (straight * 1.3).round();

    // 22 km/h through a city, and never less than 5 minutes.
    return StopTravel(road, math.max(5, (road / 1000 / 22 * 60).round()));
  }

  String get label {
    final km = metres / 1000;
    final distance = km < 1
        ? "$metres m"
        : "${km.toStringAsFixed(km < 10 ? 1 : 0)} km";
    return "$minutes min · $distance";
  }

  static int _metres(double lat1, double lng1, double lat2, double lng2) {
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(lat2 - lat1);
    final dLng = rad(lng2 - lng1);
    final h =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(lat1)) *
            math.cos(rad(lat2)) *
            math.pow(math.sin(dLng / 2), 2);
    return (2 * 6371000 * math.asin(math.sqrt(h))).round();
  }
}

/// "9:00 AM" as minutes after midnight, or null.
int? minutesOfDay(String? time) {
  final m = RegExp(
    r"^\s*(\d{1,2}):(\d{2})\s*([AaPp][Mm])\s*$",
  ).firstMatch(time ?? "");
  if (m == null) return null;

  var hour = int.parse(m.group(1)!) % 12;
  if (m.group(3)!.toUpperCase() == "PM") hour += 12;

  return hour * 60 + int.parse(m.group(2)!);
}

/// Minutes after midnight as "9:00 AM".
String timeOfDay(int minutes) {
  final m = minutes.clamp(0, 24 * 60 - 1);
  final hour = m ~/ 60;
  final h12 = hour % 12 == 0 ? 12 : hour % 12;

  return "$h12:${(m % 60).toString().padLeft(2, "0")} ${hour < 12 ? "AM" : "PM"}";
}
