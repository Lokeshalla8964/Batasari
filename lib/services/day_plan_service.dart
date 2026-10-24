import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/day_plan_model.dart';
import 'api_config.dart';
import 'auth_service.dart';

/// Day plans with many stops (supabase/v13_day_plans.sql; Lokesh, 19-20
/// Oct 2026): the stops, invites and the private link, joining some
/// stops, and ticks on the day. The database holds every rule - who sees
/// a private plan, who may join, who may tick - and this only asks it.
class DayPlanService {
  DayPlanService._();

  static SupabaseClient get _client => Supabase.instance.client;

  /// The database's own words for a refusal ("This plan is private -
  /// ask the organiser for its link"), or [fallback].
  static String why(Object e, String fallback) {
    if (e is PostgrestException && e.message.trim().isNotEmpty) {
      if (const {
        "42501",
        "P0001",
        "P0002",
        "22023",
        "23514",
        "23505",
      }.contains(e.code)) {
        return e.message.trim();
      }
    }
    return fallback;
  }

  // ------------------------------------------------------------
  // Whether the database has day plans yet
  // ------------------------------------------------------------

  static Future<bool>? _available;

  /// False until v13 is in the database: Plan a day out then keeps its
  /// old one-activity form.
  static Future<bool> available() => _available ??= () async {
    try {
      await _client.rpc(
        "my_day_plans",
        params: {"p_from": "2000-01-01", "p_to": "2000-01-01"},
      );
      return true;
    } on PostgrestException catch (e) {
      if (e.code == "PGRST202") return false;
      _available = null;
      return true;
    } catch (_) {
      // A slow or dropped connection isn't a server without stops: the
      // live one has had them since v13. Saying no here sent people to
      // the old one-place form (Lokesh, 24 Oct 2026); the planner says
      // so itself if saving fails.
      _available = null;
      return true;
    }
  }();

  // ------------------------------------------------------------
  // Stops
  // ------------------------------------------------------------

  /// Saves the plan's stops in order. Null when saved; otherwise why not.
  static Future<String?> saveStops(String tripId, List<DayStop> stops) async {
    try {
      await _client.rpc(
        "save_day_plan_stops",
        params: {
          "p_trip": tripId,
          "p_stops": [for (final s in stops) s.toSave()],
        },
      );
      return null;
    } catch (e) {
      debugPrint("DayPlanService.saveStops: $e");
      return why(e, "Couldn't save the stops. Check your connection.");
    }
  }

  /// The stops of each plan in [tripIds] that the caller may see, in
  /// order - one request for a whole list of cards.
  static Future<Map<String, List<DayStop>>> stopsFor(
    Iterable<String> tripIds,
  ) async {
    final ids = tripIds.toSet().toList();
    if (ids.isEmpty) return const {};

    try {
      final rows = await _client
          .from("companion_trip_stops")
          .select()
          .inFilter("trip_id", ids)
          .order("position", ascending: true);

      final out = <String, List<DayStop>>{};
      for (final r in rows as List) {
        final row = Map<String, dynamic>.from(r as Map);
        (out[row["trip_id"].toString()] ??= []).add(DayStop.fromJson(row));
      }
      return out;
    } catch (e) {
      debugPrint("DayPlanService.stopsFor: $e");
      return const {};
    }
  }

  // ------------------------------------------------------------
  // Private plans: invites and the link
  // ------------------------------------------------------------

  /// The share link of a private plan.
  static String linkFor(String code) =>
      "https://app.batasariapp.com/plan/$code";

  static Future<String?> inviteCodeOf(String tripId) async {
    try {
      final row = await _client
          .from("companion_trips")
          .select("invite_code")
          .eq("id", tripId)
          .maybeSingle();
      return row?["invite_code"]?.toString();
    } catch (_) {
      return null;
    }
  }

  /// Invites some of the organiser's connections. How many were newly
  /// invited, or null on failure.
  static Future<int?> invite(String tripId, List<String> people) async {
    try {
      final n = await _client.rpc(
        "invite_to_plan",
        params: {"p_trip": tripId, "p_people": people},
      );
      return n is num ? n.toInt() : 0;
    } catch (e) {
      debugPrint("DayPlanService.invite: $e");
      return null;
    }
  }

  /// The people the organiser has invited to [tripId].
  static Future<Set<String>> invited(String tripId) async {
    try {
      final rows = await _client
          .from("companion_trip_invites")
          .select("invitee_id")
          .eq("trip_id", tripId);
      return {for (final r in rows as List) "${r["invitee_id"]}"};
    } catch (_) {
      return const {};
    }
  }

  /// Whether the signed-in traveller was invited to [tripId].
  static Future<bool> amInvited(String tripId) async {
    final me = AuthService.user?.id;
    if (me == null) return false;

    try {
      final row = await _client
          .from("companion_trip_invites")
          .select("trip_id")
          .eq("trip_id", tripId)
          .eq("invitee_id", me)
          .maybeSingle();
      return row != null;
    } catch (_) {
      return false;
    }
  }

  /// Someone invited joins straight away. Null when joined; otherwise
  /// why not.
  static Future<String?> joinInvited(
    String tripId, {
    List<String>? stopIds,
  }) async {
    try {
      await _client.rpc(
        "join_invited_plan",
        params: {"p_trip": tripId, "p_stops": stopIds},
      );
      return null;
    } catch (e) {
      return why(e, "Couldn't join. Check your connection.");
    }
  }

  /// A private plan from its link, as raw fields (the detail screen
  /// builds it) - null when the link is wrong or the plan is gone.
  static Future<Map<String, dynamic>?> byCode(String code) async {
    try {
      final data = await _client.rpc("plan_by_code", params: {"p_code": code});
      return data is Map ? Map<String, dynamic>.from(data) : null;
    } catch (e) {
      debugPrint("DayPlanService.byCode: $e");
      return null;
    }
  }

  /// Asks to join a private plan from its link. Null when asked;
  /// otherwise why not (the Verified tick is still needed).
  static Future<String?> requestByCode(
    String code, {
    List<String>? stopIds,
  }) async {
    try {
      await _client.rpc(
        "request_plan_by_code",
        params: {"p_code": code, "p_stops": stopIds},
      );
      return null;
    } catch (e) {
      lastError = e;
      return why(e, "Couldn't send your request. Check your connection.");
    }
  }

  /// The error behind the last failed request, for VerifiedGate.
  static Object? lastError;

  // ------------------------------------------------------------
  // On the day
  // ------------------------------------------------------------

  /// Ticks a stop as reached - on arriving, or by hand - or takes the
  /// tick back. False if it couldn't be saved.
  static Future<bool> setTick(
    String stopId,
    bool on, {
    bool byHand = false,
  }) async {
    try {
      await _client.rpc(
        "set_stop_tick",
        params: {"p_stop": stopId, "p_on": on, "p_by_hand": byHand},
      );
      return true;
    } catch (e) {
      debugPrint("DayPlanService.setTick: $e");
      return false;
    }
  }

  /// A plan's stops with my tick and who has reached each - for the
  /// people on it. Null for anyone else, or on failure.
  static Future<
    List<
      ({String stopId, DateTime? mine, bool byHand, List<StopReach> reached})
    >?
  >
  ticks(String tripId) async {
    try {
      final data = await _client.rpc(
        "day_plan_ticks",
        params: {"p_trip": tripId},
      );
      if (data is! List) return null;

      return [
        for (final r in data)
          (
            stopId: "${r["stop_id"]}",
            mine: r["mine"] is Map
                ? DateTime.tryParse("${r["mine"]["reached_at"]}")?.toLocal()
                : null,
            byHand: r["mine"] is Map && r["mine"]["by_hand"] == true,
            reached: [
              for (final p in (r["reached"] as List? ?? const []))
                StopReach.fromJson(Map<String, dynamic>.from(p as Map)),
            ],
          ),
      ];
    } catch (e) {
      debugPrint("DayPlanService.ticks: $e");
      return null;
    }
  }

  /// The day plans I'm in from [from] to [to] (at most two weeks) - for
  /// Home's Today card.
  static Future<List<MyDayPlan>> mine(DateTime from, DateTime to) async {
    if (!AuthService.isSignedIn) return const [];

    String day(DateTime d) => d.toIso8601String().split("T").first;

    try {
      final data = await _client.rpc(
        "my_day_plans",
        params: {"p_from": day(from), "p_to": day(to)},
      );
      return [
        for (final p in (data as List? ?? const []))
          MyDayPlan.fromJson(Map<String, dynamic>.from(p as Map)),
      ];
    } catch (e) {
      debugPrint("DayPlanService.mine: $e");
      return const [];
    }
  }

  // ------------------------------------------------------------
  // A stop's own links, checked by Batasari's server
  // ------------------------------------------------------------

  static final Map<String, Future<({String? website, String? whatsapp})>>
  _links = {};

  /// The place's own website and WhatsApp by its reference - from the
  /// server, checked, never from the plan.
  static Future<({String? website, String? whatsapp})> linksFor(String? ref) {
    if (ref == null || ref.isEmpty) {
      return Future.value((website: null, whatsapp: null));
    }
    return _links[ref] ??= _fetchLinks(ref);
  }

  static Future<({String? website, String? whatsapp})> _fetchLinks(
    String ref,
  ) async {
    try {
      final wikidata = ref.startsWith("wikidata/");
      final uri = wikidata
          ? Uri.parse("${ApiConfig.baseUrl}/api/places/links").replace(
              queryParameters: {"id": ref.substring("wikidata/".length)},
            )
          : Uri.parse(
              "${ApiConfig.baseUrl}/api/places/ref-links",
            ).replace(queryParameters: {"ref": ref});

      final response = await http.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        _links.remove(ref);
        return (website: null, whatsapp: null);
      }

      final data = jsonDecode(response.body);
      if (data is! Map) return (website: null, whatsapp: null);

      return (
        website: data["website"] as String?,
        whatsapp: data["whatsapp"] as String?,
      );
    } catch (_) {
      _links.remove(ref);
      return (website: null, whatsapp: null);
    }
  }
}
