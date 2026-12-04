import 'day_plan_model.dart';
import 'trip_estimate.dart';

/// A posted "I'm going here on this date, join me" trip.
///
/// Deliberately not the same model as TripPlan (trip_plan_model.dart):
/// that is a single-user local plan with no owner, no visibility, and
/// no join state. This is a real Supabase row other travellers browse
/// and request to join.
class CompanionTrip {
  final String id;
  final String creatorId;

  final String category;
  final String city;

  /// Null for Hidden Gems - that variant is a same-day outing with no
  /// separate destination, only [notes].
  final String? destination;

  final DateTime tripDate;

  /// Null for Hidden Gems, which is always same-day.
  final DateTime? returnDate;

  final String? notes;

  /// For a day plan: what they're doing - "Movie", "Shopping", "Roam
  /// the city"... (see [CompanionTrip.activities]). Null for trips.
  final String? activity;

  /// For a day plan: when to meet, e.g. "4:30 PM". Null if not set.
  final String? startTime;

  /// Display figures the poster entered. No payment is ever computed
  /// or moved from these - see [costPerPerson].
  final double transportCost;
  final double hotelCost;

  /// From Plan a trip (supabase/trip_cost_split.sql): what each person
  /// pays for themselves, one room for the stay (two to a room) and one
  /// car's fuel and tolls (four to a car) - so each person's figure
  /// moves as people join. All 0 on a trip posted without a plan, whose
  /// [transportCost] and [hotelCost] are what the organiser books for
  /// the group.
  final double costEach;
  final double roomCost;
  final double carCost;

  /// Who the person posting said the trip is open to: "anyone",
  /// "women_only" or "men_only".
  ///
  /// Their stated preference for their own trip, not a claim about
  /// anybody else and not enforced anywhere. Every join still goes
  /// through request-and-accept, so the poster sees who asked and
  /// decides. See supabase/companion_who_can_join.sql for why it is
  /// shaped this way rather than as a gender filter over profiles.
  final String whoCanJoin;

  final int spotsTotal;
  final int spotsFilled;
  final String status;

  final DateTime createdAt;

  /// "public" (anyone can find it) or "private" (only people invited,
  /// supabase/v13). Older plans are public.
  final String visibility;

  /// Until when a Premium member's boost keeps this trip at the top
  /// of the trip lists (v19). Null when it isn't boosted.
  final DateTime? boostedUntil;

  /// Who a private plan is with: "family", "friends", "colleagues" or
  /// "other".
  final String? withWho;

  /// A day plan's stops, in order - empty for a trip, or a day plan made
  /// before plans had many stops. Filled in separately
  /// (DayPlanService.stopsFor).
  final List<DayStop> stops;

  /// Filled in from a separate public_profile() RPC call, not a join -
  /// see CompanionTripService.browse. Null until that lookup runs.
  final String? creatorName;
  final String? creatorAvatarUrl;
  final bool creatorVerified;

  const CompanionTrip({
    required this.id,
    required this.creatorId,
    required this.category,
    required this.city,
    this.destination,
    required this.tripDate,
    this.returnDate,
    this.notes,
    this.activity,
    this.startTime,
    required this.transportCost,
    required this.hotelCost,
    this.costEach = 0,
    this.roomCost = 0,
    this.carCost = 0,
    this.whoCanJoin = "anyone",
    required this.spotsTotal,
    required this.spotsFilled,
    required this.status,
    required this.createdAt,
    this.visibility = "public",
    this.boostedUntil,
    this.withWho,
    this.stops = const [],
    this.creatorName,
    this.creatorAvatarUrl,
    this.creatorVerified = false,
  });

  bool get isPrivate => visibility == "private";

  /// Boosted right now.
  bool isBoosted(DateTime now) => boostedUntil != null && boostedUntil!.isAfter(now);

  /// A day out with its stops in order (supabase/v13).
  bool get hasStops => stops.isNotEmpty;

  /// "Temple -> Lunch -> Zoo": the day's stops as their activities.
  List<String> get chain => [for (final s in stops) s.activity];

  bool get isHiddenGems => category == "Hidden Gems";

  /// A day out in the poster's own city with new people - roaming,
  /// shopping, a movie - rather than a trip somewhere.
  bool get isCityPlan => category == cityPlansCategory;

  static const String cityPlansCategory = "City Plans";

  /// What a day plan can be. Must match the activity check on
  /// companion_trips (migration companion_city_plans, widened in supabase
  /// v11 for 1.0.7).
  static const List<String> activities = [
    "Roam the city",
    "Shopping",
    "Movie",
    "Food walk",
    "Cafe hopping",
    "Sports",
    "Event or concert",
    // 1.0.7 (Lokesh's list, item 19).
    "Hangout spot",
    "Park or lake",
    "Gym",
    "Morning ride or trek",
    "Go-karting",
    "Amusement or water park",
    "Bowling or gaming",
    "Local sightseeing",
    "Temple visit",
    "Museum",
    "Photo walk",
    // Day plans with many stops (supabase/v13).
    "Breakfast",
    "Lunch",
    "Dinner",
    "Zoo",
    "Caves",
    "Waterfall",
    "Boating",
    "Something else",
  ];

  /// The activities in groups, as Plan a day out shows them, so the
  /// longer list stays easy to scan. "Something else" comes after them.
  static const List<(String, List<String>)> activityGroups = [
    (
      "Fun",
      [
        "Movie",
        "Event or concert",
        "Go-karting",
        "Amusement or water park",
        "Bowling or gaming",
        "Boating",
      ],
    ),
    ("Food", ["Breakfast", "Lunch", "Dinner", "Food walk", "Cafe hopping"]),
    ("Chill", ["Hangout spot", "Park or lake", "Shopping"]),
    ("Active", ["Sports", "Gym", "Morning ride or trek"]),
    (
      "Explore",
      [
        "Roam the city",
        "Local sightseeing",
        "Temple visit",
        "Zoo",
        "Museum",
        "Caves",
        "Waterfall",
        "Photo walk",
      ],
    ),
  ];

  /// The one-line title for a trip or plan, used on cards and the
  /// detail screen alike.
  String get headline {
    // A day plan with many stops: its own name, or the day in its city.
    if (isCityPlan && hasStops) {
      final name = notes?.trim() ?? "";
      return name.isNotEmpty && name.length <= 48 ? name : "A day out in $city";
    }

    if (isCityPlan) {
      final what = (activity == null || activity == "Something else")
          ? "Day out"
          : activity!;
      return "$what in $city";
    }

    if (isHiddenGems) {
      return notes?.trim().isNotEmpty == true
          ? notes!.trim()
          : "Outing in $city";
    }

    return destination?.trim().isNotEmpty == true
        ? "$city → $destination"
        : city;
  }

  bool get isFull => spotsFilled >= spotsTotal || status == "full";

  /// The place this trip counts towards for Trending - its destination,
  /// or the city for day plans (as trending_places() counts them).
  String get trendPlace =>
      (category == "City Plans" ||
          category == "Hidden Gems" ||
          (destination?.trim().isEmpty ?? true))
      ? city
      : destination!;

  /// How many more people can join; 0 when it's full.
  int get canJoin =>
      isFull ? 0 : (spotsTotal - spotsFilled).clamp(0, spotsTotal);

  /// "1 going · 3 more can join", or "4 going · Full" - the organiser is
  /// one of those going, and both numbers move when the organiser accepts
  /// someone. It used to be "1/4 going", which beside a date written
  /// 10/10 read as a count of the same kind; testers asked for how many
  /// more can join rather than "spots" (Lokesh, 9 Oct 2026).
  String get goingLine {
    final going = spotsFilled + 1;

    return canJoin > 0
        ? "$going going · $canJoin more can join"
        : "$going going · Full";
  }

  /// The organiser and everyone accepted - the people splitting the
  /// cost. Never spotsFilled alone, which would divide by zero on a
  /// brand new trip with nobody joined yet.
  int get going => spotsFilled + 1;

  /// The trip's costs, split the same way Plan a trip works them out.
  /// Transport and hotel entered on the trip are booked for the group:
  /// shared, whatever the number.
  CostSplit get costSplit => CostSplit(
    each: costEach,
    room: roomCost,
    car: carCost,
    fixed: transportCost + hotelCost,
  );

  /// Costs worked out from a plan, which move as people join.
  bool get hasPlanCosts => costEach > 0 || roomCost > 0 || carCost > 0;

  /// What each person pays, with everyone now going.
  double get costPerPerson => costSplit.perPersonFor(going);

  /// What each would pay with one more - the figure for someone deciding
  /// whether to ask to join. A full trip has no room: what each pays now.
  double get costIfYouJoin =>
      costSplit.perPersonFor(canJoin > 0 ? going + 1 : going);

  /// Each person's part of what's shared, with everyone now going -
  /// what they settle with the organiser, who books the shared things.
  /// Never their own ticket or food.
  double get sharePerPerson => costSplit.shareFor(going);

  factory CompanionTrip.fromJson(Map<String, dynamic> json) {
    double asDouble(dynamic v) {
      if (v is num) return v.toDouble();

      return double.tryParse(v?.toString() ?? "") ?? 0;
    }

    int asInt(dynamic v) {
      if (v is num) return v.toInt();

      return int.tryParse(v?.toString() ?? "") ?? 0;
    }

    DateTime? asDate(dynamic v) {
      if (v == null) return null;

      return DateTime.tryParse(v.toString());
    }

    return CompanionTrip(
      id: json["id"]?.toString() ?? "",
      creatorId: json["creator_id"]?.toString() ?? "",
      category: json["category"]?.toString() ?? "",
      city: json["city"]?.toString() ?? "",
      destination: json["destination"]?.toString(),
      tripDate: asDate(json["trip_date"]) ?? DateTime.now(),
      returnDate: asDate(json["return_date"]),
      notes: json["notes"]?.toString(),
      activity: json["activity"]?.toString(),
      startTime: json["start_time"]?.toString(),
      transportCost: asDouble(json["transport_cost"]),
      hotelCost: asDouble(json["hotel_cost"]),
      costEach: asDouble(json["cost_each"]),
      roomCost: asDouble(json["room_cost"]),
      carCost: asDouble(json["car_cost"]),
      whoCanJoin: (json["who_can_join"] as String?) ?? "anyone",
      spotsTotal: asInt(json["spots_total"]),
      spotsFilled: asInt(json["spots_filled"]),
      status: json["status"]?.toString() ?? "open",
      createdAt: asDate(json["created_at"]) ?? DateTime.now(),
      visibility: json["visibility"]?.toString() ?? "public",
      boostedUntil: asDate(json["boosted_until"])?.toLocal(),
      withWho: json["with_who"]?.toString(),
      stops: [
        for (final s in (json["stops"] as List? ?? const []))
          if (s is Map) DayStop.fromJson(Map<String, dynamic>.from(s)),
      ],
    );
  }

  /// The same trip with its day plan's [stops].
  CompanionTrip withStops(List<DayStop> stops) => _copy(stops: stops);

  /// A copy carrying the creator's public profile fields, fetched
  /// separately (public_profile() is a function call, not a
  /// selectable join).
  CompanionTrip withCreatorProfile({
    String? name,
    String? avatarUrl,
    bool verified = false,
  }) {
    return _copy(
      name: name,
      avatarUrl: avatarUrl,
      verified: verified,
      profile: true,
    );
  }

  CompanionTrip _copy({
    List<DayStop>? stops,
    String? name,
    String? avatarUrl,
    bool verified = false,
    bool profile = false,
  }) {
    return CompanionTrip(
      id: id,
      creatorId: creatorId,
      category: category,
      city: city,
      destination: destination,
      tripDate: tripDate,
      returnDate: returnDate,
      notes: notes,
      activity: activity,
      startTime: startTime,
      transportCost: transportCost,
      hotelCost: hotelCost,
      costEach: costEach,
      roomCost: roomCost,
      carCost: carCost,
      whoCanJoin: whoCanJoin,
      spotsTotal: spotsTotal,
      spotsFilled: spotsFilled,
      status: status,
      createdAt: createdAt,
      visibility: visibility,
      boostedUntil: boostedUntil,
      withWho: withWho,
      stops: stops ?? this.stops,
      creatorName: profile ? name : creatorName,
      creatorAvatarUrl: profile ? avatarUrl : creatorAvatarUrl,
      creatorVerified: profile ? verified : creatorVerified,
    );
  }
}

/// One request to join a [CompanionTrip].
class CompanionTripRequest {
  final String id;
  final String tripId;
  final String requesterId;
  final String status;
  final DateTime createdAt;
  final DateTime? respondedAt;

  /// The day plan's stops this person asked to join; null for the whole
  /// day (supabase/v13).
  final List<String>? stopIds;

  /// Filled in via public_profile(), same as CompanionTrip's creator
  /// fields - who is asking, shown to the trip's creator.
  final String? requesterName;
  final String? requesterAvatarUrl;
  final bool requesterVerified;

  const CompanionTripRequest({
    required this.id,
    required this.tripId,
    required this.requesterId,
    required this.status,
    required this.createdAt,
    this.respondedAt,
    this.stopIds,
    this.requesterName,
    this.requesterAvatarUrl,
    this.requesterVerified = false,
  });

  bool get isPending => status == "pending";
  bool get isAccepted => status == "accepted";

  factory CompanionTripRequest.fromJson(Map<String, dynamic> json) {
    DateTime? asDate(dynamic v) {
      if (v == null) return null;

      return DateTime.tryParse(v.toString());
    }

    return CompanionTripRequest(
      id: json["id"]?.toString() ?? "",
      tripId: json["trip_id"]?.toString() ?? "",
      requesterId: json["requester_id"]?.toString() ?? "",
      status: json["status"]?.toString() ?? "pending",
      createdAt: asDate(json["created_at"]) ?? DateTime.now(),
      respondedAt: asDate(json["responded_at"]),
      stopIds: json["stop_ids"] is List
          ? [for (final id in json["stop_ids"] as List) "$id"]
          : null,
    );
  }

  CompanionTripRequest withRequesterProfile({
    String? name,
    String? avatarUrl,
    bool verified = false,
  }) {
    return CompanionTripRequest(
      id: id,
      tripId: tripId,
      requesterId: requesterId,
      status: status,
      createdAt: createdAt,
      respondedAt: respondedAt,
      stopIds: stopIds,
      requesterName: name,
      requesterAvatarUrl: avatarUrl,
      requesterVerified: verified,
    );
  }
}
