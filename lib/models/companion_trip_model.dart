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
    this.whoCanJoin = "anyone",
    required this.spotsTotal,
    required this.spotsFilled,
    required this.status,
    required this.createdAt,
    this.creatorName,
    this.creatorAvatarUrl,
    this.creatorVerified = false,
  });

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
      ],
    ),
    ("Food", ["Food walk", "Cafe hopping"]),
    ("Chill", ["Hangout spot", "Park or lake", "Shopping"]),
    ("Active", ["Sports", "Gym", "Morning ride or trek"]),
    (
      "Explore",
      [
        "Roam the city",
        "Local sightseeing",
        "Temple visit",
        "Museum",
        "Photo walk",
      ],
    ),
  ];

  /// The one-line title for a trip or plan, used on cards and the
  /// detail screen alike.
  String get headline {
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

  /// The creator counts as one of the people splitting the cost, so
  /// the divisor is filled spots + 1, never spotsFilled alone (which
  /// would divide by zero on a brand new trip with nobody joined yet).
  double get costPerPerson {
    final headcount = spotsFilled + 1;

    return (transportCost + hotelCost) / headcount;
  }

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
      whoCanJoin: (json["who_can_join"] as String?) ?? "anyone",
      spotsTotal: asInt(json["spots_total"]),
      spotsFilled: asInt(json["spots_filled"]),
      status: json["status"]?.toString() ?? "open",
      createdAt: asDate(json["created_at"]) ?? DateTime.now(),
    );
  }

  /// A copy carrying the creator's public profile fields, fetched
  /// separately (public_profile() is a function call, not a
  /// selectable join).
  CompanionTrip withCreatorProfile({
    String? name,
    String? avatarUrl,
    bool verified = false,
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
      whoCanJoin: whoCanJoin,
      spotsTotal: spotsTotal,
      spotsFilled: spotsFilled,
      status: status,
      createdAt: createdAt,
      creatorName: name,
      creatorAvatarUrl: avatarUrl,
      creatorVerified: verified,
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
      requesterName: name,
      requesterAvatarUrl: avatarUrl,
      requesterVerified: verified,
    );
  }
}
