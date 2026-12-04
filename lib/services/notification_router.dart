import 'dart:convert';

import 'package:flutter/material.dart';

import '../routing/app_navigator.dart';
import '../screens/bikers/find_help_screen.dart';
import '../screens/bikers/help_rider_screen.dart';
import '../screens/chat/connections_screen.dart';
import '../screens/create/create_hub_screen.dart';
import '../screens/explore/companion_trip_detail_screen.dart';
import '../screens/explore/open_trips_screen.dart';
import '../screens/explore/place_trips_screen.dart';
import '../screens/groups/squad_chat_screen.dart';
import '../screens/memes/meme_feed_screen.dart';
import '../screens/memes/post_screen.dart';
import '../screens/planner/plan_trip_screen.dart';
import '../screens/profile/get_verified_screen.dart';
import '../screens/support/my_tickets_screen.dart';
import '../widgets/request_popup.dart';
import 'squad_service.dart';

/// Tapping a notification opens exactly what it is about (Lokesh's list,
/// item 5): a message opens that chat, a request to connect or to join
/// your trip opens its card, "you're in" opens the trip's squad, a
/// verification update opens Get verified, and so on.
///
/// Each notification carries a small payload - the update's kind and
/// ids (see my_updates() and my_nudge()) - and [open] turns it into a
/// screen.
class NotificationRouter {
  NotificationRouter._();

  static const List<String> _fields = [
    "kind",
    "trip_id",
    "request_id",
    "user_id",
    "squad_id",
    "ticket_id",
    "connection_id",
    "place",
    "post_id",
    // What a fun note opens (v18): trips, create or planner.
    "opens",
  ];

  /// What a tap needs from an update, as the notification's payload.
  static String payloadFor(Map<dynamic, dynamic> event) {
    return jsonEncode({
      for (final field in _fields)
        if (event[field] != null && "${event[field]}".trim().isNotEmpty)
          field: "${event[field]}".trim(),
    });
  }

  /// Null when [payload] isn't one of ours.
  static Map<String, String>? parse(String? payload) {
    if (payload == null || payload.isEmpty) return null;

    try {
      final data = jsonDecode(payload);
      if (data is! Map || data["kind"] == null) return null;
      return {
        for (final entry in data.entries)
          if (entry.value != null) "${entry.key}": "${entry.value}",
      };
    } catch (_) {
      return null;
    }
  }

  /// Opens what [payload] is about. Does nothing for one it can't read.
  static Future<void> open(String? payload) async {
    final data = parse(payload);
    if (data != null) await openData(data);
  }

  static Future<void> openData(Map<String, String> data) async {
    final navigator = appNavigatorKey.currentState;
    if (navigator == null) return;

    Future<void> push(Widget screen) =>
        navigator.push(MaterialPageRoute(builder: (_) => screen));

    final tripId = data["trip_id"];

    switch (data["kind"]) {
      // A request waiting for you: its card, over Home.
      case "request" || "connect":
        navigator.popUntil((route) => route.isFirst);
        final key = data["kind"] == "request"
            ? "trip:${data["request_id"]}"
            : "connect:${data["connection_id"]}";
        await RequestPopup.openFor(navigator.context, key: key);

      // You're in: the trip's squad chat, or the trip if it isn't there.
      case "accepted":
        if (tripId == null) return;
        final squad = await SquadService.forCompanionTrip(tripId);
        if (!navigator.mounted) return;
        if (squad != null) {
          await SquadChatScreen.open(navigator.context, squad);
        } else {
          await push(CompanionTripDetailScreen(tripId: tripId));
        }

      case "declined":
        if (tripId != null) {
          await push(CompanionTripDetailScreen(tripId: tripId));
        }

      // Invited to a private day plan (supabase/v13): the plan, to join.
      case "plan_invite":
        if (tripId != null) {
          await push(CompanionTripDetailScreen(tripId: tripId));
        }

      case "message":
        final squadId = data["squad_id"];
        if (squadId == null) return;
        final squad = await SquadService.byId(squadId);
        if (!navigator.mounted) return;
        if (squad != null) await SquadChatScreen.open(navigator.context, squad);

      case "verification" || "verify_reminder":
        await push(const GetVerifiedScreen(alreadyVerified: false));

      case "support":
        await push(const MyTicketsScreen());

      case "connected":
        await push(const ConnectionsScreen());

      // A comment on my post, or a reply to my comment: that post, on its
      // own, its comments under it.
      case "comment":
        final postId = data["post_id"];
        await push(
          postId != null && postId.isNotEmpty
              ? PostScreen(postId: postId)
              : const MemeFeedScreen(),
        );

      // Rider help: your own request, or a rider near you who asked.
      case "rider_help":
        final requestId = data["request_id"];
        await push(
          data["role"] == "asker"
              ? const FindHelpScreen()
              : HelpRiderScreen(requestId: requestId),
        );

      // A fun nudge: what its line was written for (v18) - Create (a
      // squad, a day out), the trip planner (what a trip costs) - or the
      // place it names, or trips leaving soon.
      case "nudge":
        final place = data["place"];
        await push(switch (data["opens"]) {
          "create" => const CreateHubScreen(),
          "planner" => const PlanTripScreen(),
          _ when place != null && place.isNotEmpty => PlaceTripsScreen(place: place),
          _ => const OpenTripsScreen(),
        });
    }
  }
}
