import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/companion_trip_model.dart';
import 'auth_service.dart';
import 'block_service.dart';
import 'day_plan_service.dart';
import 'public_profiles.dart';

/// Posting and joining a travel-companion trip.
///
/// Who sees what is decided server-side, not here: browsing is open to
/// every signed-in user (companion_trips RLS) until the day after a
/// trip's date, when only the people in it still see it (supabase/v9).
/// A phone number only ever comes back through
/// get_accepted_companion_contact(), which checks the caller is one of
/// the two people on a specific *accepted* request. Nothing in this
/// file can bypass that - there is no path here that selects
/// profiles.phone directly.
class CompanionTripService {
  CompanionTripService._();

  static SupabaseClient get _client => Supabase.instance.client;

  static const String _tripsTable = "companion_trips";

  /// The error behind the last failed [create], [requestToJoin] or
  /// [respond], which return null or false rather than throwing - so a
  /// screen can still hand a Verified-to-connect refusal to
  /// VerifiedGate.handleConnectError.
  static Object? lastError;
  static const String _requestsTable = "companion_trip_requests";

  // ============================================================
  // DATES AND PROFILES
  // ============================================================

  /// Today in India, the day trips are dated in. A trip is gone from
  /// every list the day after its date (Lokesh, 8 Oct 2026) - the
  /// database says the same for every app version (supabase/v9).
  static DateTime get todayInIndia {
    final india = DateTime.now().toUtc().add(
      const Duration(hours: 5, minutes: 30),
    );

    return DateTime(india.year, india.month, india.day);
  }

  static String _day(DateTime d) => d.toIso8601String().split("T").first;

  /// This weekend: Friday to Sunday - from [today] once it has begun.
  /// [before] is the Monday after, not included.
  static ({DateTime from, DateTime before}) weekend([DateTime? today]) {
    final day = today ?? todayInIndia;
    final from = day.weekday >= DateTime.friday
        ? DateTime(day.year, day.month, day.day)
        : DateTime(
            day.year,
            day.month,
            day.day + DateTime.friday - day.weekday,
          );

    return (
      from: from,
      before: DateTime(from.year, from.month, from.day + 8 - from.weekday),
    );
  }

  /// The trip with its creator's name, photo and Verified tick from
  /// [profiles] - fetched for a whole list in one call.
  static CompanionTrip _withCreator(
    CompanionTrip trip,
    Map<String, PublicProfile> profiles,
  ) {
    final p = profiles[trip.creatorId] ?? PublicProfiles.none;

    return trip.withCreatorProfile(
      name: p.name,
      avatarUrl: p.avatarUrl,
      verified: p.verified,
    );
  }

  /// Day plans with their stops (supabase/v13), all in one request.
  /// Trips, and day plans from before stops, come back as they were.
  static Future<List<CompanionTrip>> _withStops(
    List<CompanionTrip> trips,
  ) async {
    final plans = [
      for (final t in trips)
        if (t.isCityPlan) t.id,
    ];
    if (plans.isEmpty) return trips;

    final stops = await DayPlanService.stopsFor(plans);
    if (stops.isEmpty) return trips;

    return [
      for (final t in trips)
        stops[t.id] == null ? t : t.withStops(stops[t.id]!),
    ];
  }

  // ============================================================
  // CREATE
  // ============================================================

  /// Posts a new companion trip. Returns the new row's id, or null on
  /// failure - the caller decides how to tell the user.
  static Future<String?> create({
    required String category,
    required String city,
    String? destination,
    required DateTime tripDate,
    DateTime? returnDate,
    String? notes,
    required double transportCost,
    required double hotelCost,
    required int spotsTotal,
    String whoCanJoin = "anyone",
    String? activity,
    String? startTime,

    /// "public" or "private"; and for a private plan, who it's with
    /// (supabase/v13). Left out, the plan is public as before.
    String? visibility,
    String? withWho,

    /// A plan's costs that move as people join (supabase/
    /// trip_cost_split.sql) - see [CompanionTrip.costEach]. Left out
    /// for a trip posted without a plan.
    double? costEach,
    double? roomCost,
    double? carCost,
  }) async {
    final uid = AuthService.user?.id;

    if (uid == null) {
      return null;
    }

    lastError = null;

    final day = tripDate.toIso8601String().split("T").first;

    try {
      // Tapped again - or again after a slow answer - this is the trip
      // already posted, not a reason for a copy. (Testers posted one
      // trip six times in a minute when nothing said it had worked.)
      var same = _client
          .from(_tripsTable)
          .select("id")
          .eq("creator_id", uid)
          .eq("category", category)
          .eq("trip_date", day)
          .ilike("city", city.trim())
          .gte(
            "created_at",
            DateTime.now()
                .subtract(const Duration(days: 1))
                .toUtc()
                .toIso8601String(),
          );

      final place = destination?.trim() ?? "";
      same = place.isEmpty
          ? same.isFilter("destination", null)
          : same.ilike("destination", place);

      final already = await same.limit(1).maybeSingle();
      if (already != null) return already["id"]?.toString();

      final row = await _client
          .from(_tripsTable)
          .insert({
            "creator_id": uid,
            "who_can_join": whoCanJoin,
            "category": category,
            "city": city.trim(),
            "destination": destination?.trim(),
            "trip_date": day,
            "return_date": returnDate?.toIso8601String().split("T").first,
            "notes": notes?.trim(),
            "transport_cost": transportCost,
            "hotel_cost": hotelCost,
            "cost_each": ?costEach,
            "room_cost": ?roomCost,
            "car_cost": ?carCost,
            "spots_total": spotsTotal,
            "activity": activity,
            "start_time": startTime,
            "visibility": ?visibility,
            "with_who": ?withWho,
          })
          .select("id")
          .single();

      return row["id"]?.toString();
    } catch (e) {
      lastError = e;
      return null;
    }
  }

  // ============================================================
  // UPDATE
  // ============================================================

  /// Edits a trip the caller created.
  ///
  /// Scoped by creator_id as well as id, so a tampered trip id cannot
  /// edit somebody else's post even if the row policies were loosened
  /// later. Same belt-and-braces approach as PostService.updateCaption.
  ///
  /// spotsTotal is deliberately not lowered below the number already
  /// accepted - the check lives in the caller, because only it knows
  /// spotsFilled and can explain the refusal to the user.
  static Future<bool> update({
    required String tripId,
    required String city,
    String? destination,
    required DateTime tripDate,
    DateTime? returnDate,
    String? notes,
    required double transportCost,
    required double hotelCost,
    required int spotsTotal,
    String? whoCanJoin,
    String? activity,
    String? startTime,

    /// A day plan made public or private, and who a private one is with
    /// (supabase/v13). Null leaves them as they were.
    String? visibility,
    String? withWho,

    /// A plan's costs (see [create]). Null leaves them as they were.
    double? costEach,
    double? roomCost,
    double? carCost,
  }) async {
    final uid = AuthService.user?.id;

    if (uid == null) {
      return false;
    }

    try {
      await _client
          .from(_tripsTable)
          .update({
            // Null leaves it as it was - an edit that does not mention
            // who can join should not silently reopen the trip.
            "who_can_join": ?whoCanJoin,
            "city": city.trim(),
            "destination": destination?.trim(),
            "trip_date": tripDate.toIso8601String().split("T").first,
            "return_date": returnDate?.toIso8601String().split("T").first,
            "notes": notes?.trim(),
            "transport_cost": transportCost,
            "hotel_cost": hotelCost,
            "cost_each": ?costEach,
            "room_cost": ?roomCost,
            "car_cost": ?carCost,
            "spots_total": spotsTotal,
            "activity": activity,
            "start_time": startTime,
            "visibility": ?visibility,
            if (visibility != null) "with_who": withWho,
          })
          .eq("id", tripId)
          .eq("creator_id", uid);

      return true;
    } catch (_) {
      return false;
    }
  }

  // ============================================================
  // DELETE
  // ============================================================

  /// Removes a trip the caller created.
  ///
  /// Requests against it go with it - companion_trip_requests has an
  /// ON DELETE CASCADE on trip_id, so there are no orphaned requests
  /// left pointing at a trip that no longer exists.
  static Future<bool> delete(String tripId) async {
    final uid = AuthService.user?.id;

    if (uid == null) {
      return false;
    }

    try {
      await _client
          .from(_tripsTable)
          .delete()
          .eq("id", tripId)
          .eq("creator_id", uid);

      return true;
    } catch (_) {
      return false;
    }
  }

  // ============================================================
  // BROWSE
  // ============================================================

  /// Open trips, soonest first. Each row's creator profile fields are
  /// filled in via [PublicProfiles] before returning - the UI never
  /// has to know that was a separate call.
  ///
  /// [category] null means every category: that is how Connect shows
  /// the whole board, while the category tabs pass their own name to
  /// get a filtered view of the same rows.
  ///
  /// [city] and [destination] are matched case-insensitively and
  /// loosely (contains, not equals), because these are free-typed by
  /// the poster - "hyderabad" and "Hyderabad " should not be two
  /// different places.
  /// guest_open_trips, shared by lists asking at the same moment - Home
  /// asks for this week's trips and later ones together.
  static Future<List<dynamic>>? _guestRows;
  static DateTime? _guestRowsAt;

  static Future<List<dynamic>> _guestOpenTrips() {
    final fresh =
        _guestRowsAt != null &&
        DateTime.now().difference(_guestRowsAt!) < const Duration(seconds: 10);

    if (fresh && _guestRows != null) return _guestRows!;

    // All of them (at most 100); each list filters its own.
    final rows = _client
        .rpc("guest_open_trips", params: {"p_limit": 100})
        .then((r) => r as List? ?? const []);

    _guestRows = rows;
    _guestRowsAt = DateTime.now();

    // A failed answer isn't shared - the next list asks again.
    rows.catchError((Object _) {
      if (identical(_guestRows, rows)) _guestRows = null;
      return const <dynamic>[];
    });

    return rows;
  }

  static Future<List<CompanionTrip>> _guestBrowse({
    String? category,
    String? city,
    String? destination,
    String? whoCanJoin,
    required DateTime from,
    DateTime? before,
    int limit = 50,
  }) async {
    try {
      final rows = await _guestOpenTrips();

      bool has(String? value, String? wanted) =>
          wanted == null ||
          wanted.trim().isEmpty ||
          (value ?? "").toLowerCase().contains(wanted.trim().toLowerCase());

      return [
            for (final r in rows)
              if (r is Map)
                CompanionTrip.fromJson(
                  Map<String, dynamic>.from(r),
                ).withCreatorProfile(
                  name: r["creator_name"]?.toString(),
                  avatarUrl: r["creator_avatar"]?.toString(),
                  verified: r["creator_verified"] == true,
                ),
          ]
          .where((t) {
            return (category == null ||
                    category.trim().isEmpty ||
                    t.category == category) &&
                (whoCanJoin == null ||
                    whoCanJoin.trim().isEmpty ||
                    t.whoCanJoin == whoCanJoin) &&
                has(t.city, city) &&
                has(t.destination, destination) &&
                !t.tripDate.isBefore(from) &&
                (before == null || t.tripDate.isBefore(before));
          })
          .take(limit)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Boosted trips first, each group in its own order (soonest first).
  static List<CompanionTrip> boostedFirst(List<CompanionTrip> trips, DateTime now) => [
    ...trips.where((t) => t.isBoosted(now)),
    ...trips.where((t) => !t.isBoosted(now)),
  ];

  /// Boosts one of my own open, public trips to the top for 24 hours
  /// (Premium, once a week - the database decides). Returns until
  /// when; throws with the database's reason otherwise.
  static Future<DateTime> boost(String tripId) async {
    try {
      final until = await _client.rpc("boost_my_trip", params: {"p_trip_id": tripId});

      return DateTime.parse(until.toString()).toLocal();
    } on PostgrestException catch (e) {
      throw Exception(e.message);
    }
  }

  static Future<List<CompanionTrip>> browse({
    String? category,
    String? city,
    String? destination,

    /// "anyone", "women_only" or "men_only". Null means no filter,
    /// which shows every trip including those the poster has limited -
    /// browsing is not the same as being able to join, and hiding a
    /// trip someone might still ask about helps nobody.
    String? whoCanJoin,

    /// Only this traveller's trips - their profile, found from Connect.
    String? creatorId,

    /// Trips on or after this day. Never before today: a trip is gone
    /// the day after its date.
    DateTime? from,

    /// Trips before this day, when set.
    DateTime? before,
    int limit = 50,
  }) async {
    final today = todayInIndia;
    final start = (from == null || from.isBefore(today)) ? today : from;

    // Signed out: the trips table isn't readable, so guests get open
    // trips through guest_open_trips - first name, photo and Verified
    // only, no notes - with the same filters applied here.
    if (!AuthService.isSignedIn) {
      return _guestBrowse(
        category: category,
        city: city,
        destination: destination,
        whoCanJoin: whoCanJoin,
        from: start,
        before: before,
        limit: limit,
      );
    }

    try {
      var query = _client
          .from(_tripsTable)
          .select()
          .eq("status", "open")
          .gte("trip_date", _day(start));

      if (before != null) {
        query = query.lt("trip_date", _day(before));
      }

      if (category != null && category.trim().isNotEmpty) {
        query = query.eq("category", category);
      }

      if (whoCanJoin != null && whoCanJoin.trim().isNotEmpty) {
        query = query.eq("who_can_join", whoCanJoin);
      }

      if (creatorId != null && creatorId.isNotEmpty) {
        query = query.eq("creator_id", creatorId);
      }

      if (city != null && city.trim().isNotEmpty) {
        query = query.ilike("city", "%${city.trim()}%");
      }

      if (destination != null && destination.trim().isNotEmpty) {
        query = query.ilike("destination", "%${destination.trim()}%");
      }

      // Nobody sees trips from people on either side of a block - asked
      // at the same time as the trips, not after them.
      final (rows, hidden) = await (
        query.order("trip_date", ascending: true).limit(limit),
        BlockService.hiddenIds(),
      ).wait;

      final trips = List<Map<String, dynamic>>.from(rows)
          .map(CompanionTrip.fromJson)
          .where((t) => !hidden.contains(t.creatorId))
          .toList();

      final (profiles, withStops) = await (
        PublicProfiles.of(trips.map((t) => t.creatorId)),
        _withStops(trips),
      ).wait;

      final shown = [for (final trip in withStops) _withCreator(trip, profiles)];

      // A boosted trip first (v19) - in the lists people browse, not on
      // one traveller's own trips.
      return creatorId == null ? boostedFirst(shown, DateTime.now()) : shown;
    } catch (_) {
      return const [];
    }
  }

  /// A single trip by id, with the creator's profile filled in. Used
  /// by the detail screen, which arrives with just an id.
  static Future<CompanionTrip?> get(String tripId) async {
    try {
      final row = await _client
          .from(_tripsTable)
          .select()
          .eq("id", tripId)
          .single();

      final (trip, profile) = await (
        _withStops([CompanionTrip.fromJson(row)]).then((t) => t.first),
        PublicProfiles.one(row["creator_id"].toString()),
      ).wait;

      return trip.withCreatorProfile(
        name: profile.name,
        avatarUrl: profile.avatarUrl,
        verified: profile.verified,
      );
    } catch (_) {
      return null;
    }
  }

  /// Every trip the signed-in user has posted, any status, soonest
  /// first. Empty when signed out or on failure.
  static Future<List<CompanionTrip>> mine() async {
    final uid = AuthService.user?.id;

    if (uid == null) return const [];

    try {
      final rows = await _client
          .from(_tripsTable)
          .select()
          .eq("creator_id", uid)
          .order("trip_date", ascending: true);

      return await _withStops(
        List<Map<String, dynamic>>.from(
          rows as List,
        ).map(CompanionTrip.fromJson).toList(),
      );
    } catch (_) {
      return const [];
    }
  }

  /// Every trip the signed-in user has asked to join, with the creator
  /// filled in - the card shows the request's state by itself. Declined
  /// requests are left out: a trip you were turned down for is not
  /// one of your trips.
  static Future<List<CompanionTrip>> joined() async {
    final uid = AuthService.user?.id;

    if (uid == null) return const [];

    try {
      final requests = await _client
          .from(_requestsTable)
          .select("trip_id")
          .eq("requester_id", uid)
          .neq("status", "declined");

      final ids = List<Map<String, dynamic>>.from(
        requests as List,
      ).map((r) => r["trip_id"].toString()).toList();

      if (ids.isEmpty) return const [];

      // Nobody sees trips from people on either side of a block.
      final (rows, hidden) = await (
        _client
            .from(_tripsTable)
            .select()
            .inFilter("id", ids)
            .order("trip_date", ascending: true),
        BlockService.hiddenIds(),
      ).wait;

      final trips = List<Map<String, dynamic>>.from(rows)
          .map(CompanionTrip.fromJson)
          .where((t) => !hidden.contains(t.creatorId))
          .toList();

      final (profiles, withStops) = await (
        PublicProfiles.of(trips.map((t) => t.creatorId)),
        _withStops(trips),
      ).wait;

      return [for (final trip in withStops) _withCreator(trip, profiles)];
    } catch (_) {
      return const [];
    }
  }

  // ============================================================
  // REQUESTS
  // ============================================================

  /// True if the request was created. False on failure - including
  /// the expected case where one already exists (unique constraint on
  /// trip_id+requester_id), which reads to the user as "already
  /// requested" rather than a generic error.
  /// Null on success, or a sentence to show the traveller.
  ///
  /// Returns the database's own wording when it refuses - most often
  /// the free-account limit of 5 open requests - because "Could not
  /// send your request" told someone at their limit to keep retrying a
  /// request that could never go through.
  static Future<String?> requestToJoin(
    String tripId, {

    /// A day plan's stops to join; null for the whole day (or a trip).
    List<String>? stopIds,
  }) async {
    final uid = AuthService.user?.id;

    if (uid == null) {
      return "Sign in to ask to join a trip.";
    }

    lastError = null;

    try {
      await _client.from(_requestsTable).insert({
        "trip_id": tripId,
        "requester_id": uid,
        if (stopIds != null && stopIds.isNotEmpty) "stop_ids": stopIds,
      });

      return null;
    } on PostgrestException catch (e) {
      lastError = e;

      if (e.code == "23505") {
        return "You've already asked to join this trip.";
      }

      return e.message;
    } catch (_) {
      return "Could not send your request. Check your connection.";
    }
  }

  /// True when [message] is the free-account request limit - the one
  /// refusal Premium can actually fix.
  static bool isRequestLimit(String message) =>
      message.contains("5 join requests");

  /// The signed-in user's own request against one trip, if any - used
  /// to render "Request to Join" vs "Requested" vs "Accepted" on a
  /// card without a separate has-requested flag.
  static Future<CompanionTripRequest?> myRequestFor(String tripId) async {
    final uid = AuthService.user?.id;

    if (uid == null) {
      return null;
    }

    try {
      final row = await _client
          .from(_requestsTable)
          .select()
          .eq("trip_id", tripId)
          .eq("requester_id", uid)
          .maybeSingle();

      if (row == null) {
        return null;
      }

      return CompanionTripRequest.fromJson(row);
    } catch (_) {
      return null;
    }
  }

  /// Every request against a trip the caller created - the creator's
  /// approval inbox for that trip. Requester profiles filled in the
  /// same way [browse] fills in creator profiles.
  static Future<List<CompanionTripRequest>> requestsForMyTrip(
    String tripId,
  ) async {
    try {
      final rows = await _client
          .from(_requestsTable)
          .select()
          .eq("trip_id", tripId)
          .order("created_at", ascending: true);

      final requests = List<Map<String, dynamic>>.from(
        rows as List,
      ).map(CompanionTripRequest.fromJson).toList();

      final profiles = await PublicProfiles.of(
        requests.map((r) => r.requesterId),
      );

      return [
        for (final request in requests)
          request.withRequesterProfile(
            name: profiles[request.requesterId]?.name,
            avatarUrl: profiles[request.requesterId]?.avatarUrl,
            verified: profiles[request.requesterId]?.verified ?? false,
          ),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Accepts or declines a request. Goes through
  /// respond_to_companion_request() - see its comment in the
  /// migration for why this is a function call and not a plain
  /// .update(): accept/decline plus spots_filled must move together,
  /// or two near-simultaneous approvals could overfill a trip.
  static Future<bool> respond({
    required String requestId,
    required bool accept,
  }) async {
    lastError = null;

    try {
      await _client.rpc(
        "respond_to_companion_request",
        params: {"p_request_id": requestId, "p_accept": accept},
      );

      return true;
    } catch (e) {
      lastError = e;
      return false;
    }
  }

  /// Both phone numbers for an accepted request, or null if the
  /// lookup fails - including if it isn't actually accepted yet, or
  /// the caller isn't one of the two people on it. The function itself
  /// is what enforces that; this just surfaces null rather than an
  /// exception to the UI.
  static Future<({String? posterPhone, String? companionPhone})?>
  revealedContact(String requestId) async {
    try {
      final rows = await _client.rpc(
        "get_accepted_companion_contact",
        params: {"p_request_id": requestId},
      );

      final row = (rows as List).isNotEmpty
          ? rows.first as Map<String, dynamic>
          : null;

      if (row == null) {
        return null;
      }

      return (
        posterPhone: row["poster_phone"]?.toString(),
        companionPhone: row["companion_phone"]?.toString(),
      );
    } catch (_) {
      return null;
    }
  }
}
