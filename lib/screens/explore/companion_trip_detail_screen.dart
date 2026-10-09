import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/companion_trip_model.dart';
import '../../services/auth_service.dart';
import '../../services/launch_service.dart';
import '../../services/companion_trip_service.dart';
import '../../models/squad_model.dart';
import '../../services/share_service.dart';
import '../../services/squad_service.dart';
import '../groups/squad_chat_screen.dart';
import '../../widgets/verified_badge_chip.dart';
import 'create_companion_trip_screen.dart';
import '../../theme/app_theme.dart';
import '../../widgets/traveller_about.dart';
import '../../widgets/block_person.dart';
import '../../widgets/direct_message.dart';
import '../../services/trust_service.dart';
import '../../services/verified_gate.dart';
import '../../widgets/sign_in_required.dart';
import '../../widgets/get_verified_sheet.dart';
import '../../widgets/upi_pay_warning.dart';
import '../../services/premium_link.dart';
import '../../widgets/trip_safety.dart';

/// Full view of one posted trip: request-to-join for anyone else,
/// a pending-requests inbox for the creator, and the accepted view -
/// cost split plus an on-demand "Reveal contact" action - for anyone
/// on an accepted request.
class CompanionTripDetailScreen extends StatefulWidget {
  final String tripId;

  const CompanionTripDetailScreen({super.key, required this.tripId});

  @override
  State<CompanionTripDetailScreen> createState() =>
      _CompanionTripDetailScreenState();
}

class _CompanionTripDetailScreenState extends State<CompanionTripDetailScreen> {
  CompanionTrip? trip;
  CompanionTripRequest? myRequest;
  List<CompanionTripRequest> incomingRequests = const [];

  /// The squad this trip became, once someone was accepted. Null for
  /// anyone not in it - the database will not show it to them.
  Squad? squad;

  /// Once the trip is over: the people you went with, and what you've
  /// said about each (would travel again, or not).
  List<SquadMember> _coTravellers = const [];
  Map<String, bool> _feedback = const {};

  bool get _tripOver {
    final t = trip;
    if (t == null) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return (t.returnDate ?? t.tripDate).isBefore(today);
  }

  bool loading = true;
  bool acting = false;

  bool get isMine => trip?.creatorId == AuthService.user?.id;

  @override
  void initState() {
    super.initState();
    VerifiedGate.status.addListener(_onVerifiedChange);
    VerifiedGate.current();
    _load();
  }

  @override
  void dispose() {
    VerifiedGate.status.removeListener(_onVerifiedChange);
    super.dispose();
  }

  void _onVerifiedChange() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    setState(() => loading = true);

    final loadedTrip = await CompanionTripService.get(widget.tripId);

    if (!mounted) return;

    if (loadedTrip == null) {
      setState(() {
        trip = null;
        loading = false;
      });
      return;
    }

    final mine = loadedTrip.creatorId == AuthService.user?.id;

    final results = await Future.wait([
      mine
          ? CompanionTripService.requestsForMyTrip(widget.tripId)
          : Future.value(const <CompanionTripRequest>[]),
      mine
          ? Future.value(null)
          : CompanionTripService.myRequestFor(widget.tripId),
      SquadService.forCompanionTrip(widget.tripId),
    ]);

    if (!mounted) return;

    setState(() {
      trip = loadedTrip;
      incomingRequests = results[0] as List<CompanionTripRequest>;
      myRequest = results[1] as CompanionTripRequest?;
      squad = results[2] as Squad?;
      loading = false;
    });

    _loadFeedback();
  }

  Future<void> _loadFeedback() async {
    final s = squad;
    if (s == null || !_tripOver) return;

    final me = AuthService.user?.id;
    final results = await Future.wait([
      SquadService.members(s.id),
      TrustService.myFeedback(widget.tripId),
    ]);

    if (!mounted) return;

    setState(() {
      _coTravellers = (results[0] as List<SquadMember>)
          .where((m) => m.userId != me)
          .toList();
      _feedback = results[1] as Map<String, bool>;
    });
  }

  Future<void> _give(SquadMember m, bool wouldAgain) async {
    final ok = await TrustService.giveFeedback(
      tripId: widget.tripId,
      toUser: m.userId,
      wouldAgain: wouldAgain,
    );

    if (!mounted) return;

    if (ok) {
      setState(() => _feedback = {..._feedback, m.userId: wouldAgain});
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't save that. Try again.")),
      );
    }
  }

  /// "How was the trip?" - would you travel with each of them again?
  /// Only the yeses are shown to anyone, as a count on About me.
  Widget _feedbackCard() {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "How was the trip?",
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
          const SizedBox(height: 4),
          Text(
            "Would you travel with them again? Only the yeses are shown - "
            "as a count on their profile.",
            style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
          ),
          for (final m in _coTravellers) ...[
            const Divider(height: 22),
            Row(
              children: [
                Expanded(
                  child: Text(
                    m.displayName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                ChoiceChip(
                  label: const Text("👍 Yes"),
                  selected: _feedback[m.userId] == true,
                  onSelected: (_) => _give(m, true),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text("Rather not"),
                  selected: _feedback[m.userId] == false,
                  onSelected: (_) => _give(m, false),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// A private conversation with the organiser, before or after
  /// requesting to join - the questions people actually have ("is it a
  /// sleeper bus?", "are you okay with a first-timer?") are not ones a
  /// join request can carry.
  ///
  /// Free, between connected travellers (see direct_message.dart): when
  /// you aren't connected yet, it offers the connect request instead.
  Future<void> _message(CompanionTrip trip) async {
    await openDirectMessage(
      context,
      userId: trip.creatorId,
      name: trip.creatorName?.trim().isNotEmpty == true
          ? trip.creatorName!.trim()
          : "the organiser",
      onBusy: (busy) {
        if (mounted) setState(() => acting = busy);
      },
    );
  }

  Future<void> _openSquad() async {
    final s = squad;

    if (s == null) return;

    await SquadChatScreen.open(context, s);

    if (mounted) _load();
  }

  Future<void> _requestToJoin() async {
    if (!await VerifiedGate.ensureVerified(context) || !mounted) return;

    // Women: an emergency contact and Safe Mode before joining a trip.
    if (!await TripSafetyGate.ensureReady(context) || !mounted) return;

    setState(() => acting = true);

    final error = await CompanionTripService.requestToJoin(widget.tripId);

    if (!mounted) return;

    setState(() => acting = false);

    if (error != null) {
      if (await VerifiedGate.handleConnectError(
            context,
            CompanionTripService.lastError,
          ) ||
          !mounted) {
        return;
      }

      final atLimit = CompanionTripService.isRequestLimit(error);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error),
          duration: Duration(seconds: atLimit ? 6 : 4),
          action: atLimit && PremiumLink.canBuyHere
              ? SnackBarAction(
                  label: "Premium",
                  onPressed: () => PremiumLink.open(context),
                )
              : null,
        ),
      );
      return;
    }

    await _load();
  }

  Future<void> _respond(CompanionTripRequest request, bool accept) async {
    setState(() => acting = true);

    final ok = await CompanionTripService.respond(
      requestId: request.id,
      accept: accept,
    );

    if (!mounted) return;

    setState(() => acting = false);

    if (!ok) {
      // Accepting adds them to the trip's squad, which needs their tick.
      if (await VerifiedGate.handleConnectError(
            context,
            CompanionTripService.lastError,
          ) ||
          !mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            accept
                ? "Could not accept. The trip may already be full."
                : "Could not update that request. Please try again.",
          ),
        ),
      );
      return;
    }

    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.isSignedIn) {
      return const SignInRequired(
        title: "Trip details",
        reason: "Sign in to see this trip and ask to join",
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),

      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        title: const Text(
          "Trip details",
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (trip != null)
            IconButton(
              tooltip: "Invite others",
              icon: const Icon(Icons.ios_share),
              onPressed: () => _invite(trip!),
            ),

          // Only the person who posted it can change or remove it -
          // matching the row policies, which enforce the same thing
          // server-side regardless of what this menu shows.
          if (trip != null && isMine)
            PopupMenuButton<String>(
              tooltip: "Trip options",
              onSelected: (value) {
                if (value == "edit") {
                  _edit(trip!);
                } else if (value == "delete") {
                  _confirmDelete(trip!);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: "edit",
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.edit_outlined, size: 20),
                    title: Text("Edit trip"),
                  ),
                ),
                PopupMenuItem(
                  value: "delete",
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.delete_outline,
                      size: 20,
                      color: Colors.red,
                    ),
                    title: Text(
                      "Delete trip",
                      style: TextStyle(color: Colors.red),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),

      body: loading
          ? const Center(child: CircularProgressIndicator())
          : trip == null
          ? _notFound()
          : _body(trip!),
    );
  }

  /// Opens the post form pre-filled with this trip, then reloads if
  /// anything was saved.
  Future<void> _edit(CompanionTrip trip) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CreateCompanionTripScreen(category: trip.category, existing: trip),
      ),
    );

    if (saved == true && mounted) {
      _load();
    }
  }

  /// Deletes the trip, after confirming.
  ///
  /// The confirmation names how many people are already on it, because
  /// deleting is not just removing a post at that point - it cancels on
  /// people who were accepted, and they get no notification (there is
  /// no notification system for this yet).
  Future<void> _confirmDelete(CompanionTrip trip) async {
    final joined = trip.spotsFilled;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Delete this trip?"),
        content: Text(
          joined > 0
              ? "$joined ${joined == 1 ? "person has" : "people have"} "
                    "already joined. They will not be told, so let them "
                    "know yourself before deleting."
              : "This removes the trip and any join requests. It cannot "
                    "be undone.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text("Cancel"),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text("Delete"),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) {
      return;
    }

    setState(() => acting = true);

    final ok = await CompanionTripService.delete(trip.id);

    if (!mounted) return;

    setState(() => acting = false);

    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Could not delete the trip.")),
      );
      return;
    }

    // Said out loud: the app used to go back silently, and with copies
    // of a trip still on the list it looked as if nothing had happened.
    // The messenger outlives this screen, so it shows on the next one.
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text("Trip deleted.")));

    // true tells whoever opened this screen that the list it came from
    // is now stale.
    Navigator.pop(context, true);
  }

  /// Shares the trip as plain text, for WhatsApp.
  ///
  /// Written to be readable by someone who does not have Batasari:
  /// where, when, how many spots, and what it costs each. A link would
  /// be better than an install prompt, but there is no web page for a
  /// trip yet - until there is, the text has to carry it alone.
  Future<void> _invite(CompanionTrip trip) async {
    final where = (trip.destination == null || trip.destination!.trim().isEmpty)
        ? trip.city
        : "${trip.destination} (from ${trip.city})";

    final date =
        "${trip.tripDate.day}/${trip.tripDate.month}/${trip.tripDate.year}";

    final spotsLeft = trip.spotsTotal - trip.spotsFilled;

    final lines = <String>[
      "Going to $where on $date.",
      if (spotsLeft > 0)
        "$spotsLeft more can join."
      else
        "Trip is full.",
      if (trip.costPerPerson > 0)
        "Around Rs.${trip.costPerPerson.round()} each, split between us.",
      if (trip.notes != null && trip.notes!.trim().isNotEmpty)
        "\n${trip.notes!.trim()}",
      "\nJoin me on Batasari.",
    ];

    final ok = await ShareService.shareText(lines.join("\n"));

    if (!mounted || ok) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Could not open the share sheet.")),
    );
  }

  Widget _notFound() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_off, size: 52, color: Colors.grey.shade400),
            const SizedBox(height: 14),
            const Text(
              "This trip is no longer available",
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(CompanionTrip trip) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _posterCard(trip),

          const SizedBox(height: 16),

          _tripCard(trip),

          const SizedBox(height: 16),

          if (isMine) _pendingRequestsCard(trip),

          if (!isMine) _joinAreaCard(trip),

          if (myRequest?.isAccepted == true) _acceptedCard(myRequest!, trip),

          if (squad != null) _squadCard(),

          if (_tripOver && _coTravellers.isNotEmpty) _feedbackCard(),
        ],
      ),
    );
  }

  Widget _squadCard() {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: _card(
        child: Row(
          children: [
            const CircleAvatar(
              backgroundColor: AppTheme.primaryWash,
              child: Icon(Icons.groups, color: AppTheme.primary),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Your squad for this trip",
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  SizedBox(height: 2),
                  Text(
                    "Chat, share locations and split the cost.",
                    style: TextStyle(fontSize: 12.5, color: AppTheme.muted),
                  ),
                ],
              ),
            ),
            ElevatedButton(onPressed: _openSquad, child: const Text("Open")),
          ],
        ),
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: child,
    );
  }

  Widget _posterCard(CompanionTrip trip) {
    final name = trip.creatorName?.trim().isNotEmpty == true
        ? trip.creatorName!.trim()
        : "this traveller";

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TripOrganiserHeader(
            trip: trip,
            isMine: isMine,
            onMessage: acting ? null : () => _message(trip),
            menu: PopupMenuButton<String>(
              tooltip: "More",
              onSelected: (value) async {
                if (value == "report") {
                  await reportPerson(
                    context,
                    userId: trip.creatorId,
                    name: name,
                    where: "organiser of trip ${trip.headline} (${trip.id})",
                  );
                  return;
                }

                final blocked = await confirmAndBlock(
                  context,
                  userId: trip.creatorId,
                  name: name,
                );
                if (blocked && mounted) Navigator.pop(context);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: "report", child: Text("Report")),
                PopupMenuItem(value: "block", child: Text("Block")),
              ],
            ),
          ),

          // Who they are - so people can decide whether to join.
          TravellerAboutView(
            userId: trip.creatorId,
            emptyNote: isMine
                ? "Add an About me in Profile → Edit Profile so people "
                      "know who they'd travel with."
                : null,
          ),
        ],
      ),
    );
  }

  Widget _tripCard(CompanionTrip trip) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            trip.isCityPlan ? "Day plan in the city" : trip.category,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppTheme.primary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            trip.headline,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          if (trip.isCityPlan) ...[
            const SizedBox(height: 6),
            Text(
              [
                if (trip.destination?.trim().isNotEmpty == true)
                  "Meet at ${trip.destination!.trim()}",
                if (trip.startTime != null) trip.startTime!,
              ].join(" · "),
              style: TextStyle(fontSize: 13.5, color: Colors.grey.shade700),
            ),
          ],
          const SizedBox(height: 12),

          // When, who for and roughly what it costs - the things people
          // decide on. The page used to show only the route.
          _fact(Icons.event_outlined, _dateLine(trip)),
          _fact(Icons.groups_outlined, trip.goingLine),
          _fact(Icons.how_to_reg_outlined, _whoLine(trip.whoCanJoin)),
          if (trip.transportCost + trip.hotelCost > 0)
            _fact(
              Icons.payments_outlined,
              "Rough cost ${_rupees(trip.transportCost + trip.hotelCost)}"
              "${trip.transportCost > 0 && trip.hotelCost > 0 ? " (${_rupees(trip.transportCost)} travel + ${_rupees(trip.hotelCost)} stay)" : ""}"
              " · split between everyone who goes",
            ),

          if (trip.notes?.trim().isNotEmpty == true) ...[
            const SizedBox(height: 10),
            Text(trip.notes!.trim(), style: const TextStyle(height: 1.45)),
          ],
        ],
      ),
    );
  }

  Widget _fact(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppTheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13.5, color: Colors.grey.shade800),
            ),
          ),
        ],
      ),
    );
  }

  static const List<String> _months = [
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

  static const List<String> _weekdays = [
    "Mon",
    "Tue",
    "Wed",
    "Thu",
    "Fri",
    "Sat",
    "Sun",
  ];

  String _day(DateTime d) =>
      "${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}";

  String _dateLine(CompanionTrip trip) {
    final start = trip.tripDate;
    final end = trip.returnDate;

    if (end == null || !end.isAfter(start)) {
      return _day(start);
    }

    final days = end.difference(start).inDays + 1;

    return "${_day(start)} → ${_day(end)} · $days days";
  }

  String _whoLine(String who) {
    switch (who) {
      case "women_only":
        return "Women only - only verified women see and can join it";
      case "men_only":
        return "Men only - only verified men see and can join it";
      default:
        return "Open to anyone - the organiser decides who joins";
    }
  }

  String _rupees(double amount) {
    final s = amount.round().toString();
    if (s.length <= 3) return "₹$s";
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final groups = <String>[];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);
    return "₹${groups.join(",")},$last3";
  }

  Widget _joinAreaCard(CompanionTrip trip) {
    final gated = _verifiedJoinArea(trip);
    if (gated != null) return gated;

    final request = myRequest;

    String label;
    Color color;
    VoidCallback? onTap;

    if (trip.isFull && request == null) {
      label = "This trip is full";
      color = Colors.grey;
      onTap = null;
    } else if (request == null) {
      label = "Request to Join";
      color = AppTheme.primary;
      onTap = acting ? null : _requestToJoin;
    } else if (request.isPending) {
      label = "Request sent - waiting for the poster";
      color = Colors.orange;
      onTap = null;
    } else if (request.isAccepted) {
      label = "You're in! See details below.";
      color = Colors.green;
      onTap = null;
    } else {
      label = "Your request was not accepted";
      color = Colors.grey;
      onTap = null;
    }

    return _card(
      child: SizedBox(
        width: double.infinity,
        child: onTap != null
            ? ElevatedButton(
                onPressed: onTap,
                style: ElevatedButton.styleFrom(backgroundColor: color),
                child: acting
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(label),
              )
            : Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(color: color, fontWeight: FontWeight.w700),
              ),
      ),
    );
  }

  /// Verified to connect: without the tick, the join area leads to it
  /// instead of failing on Request to Join; with it, a women-only or
  /// men-only trip says so when the confirmed gender doesn't match.
  /// Null when Request to Join applies as before.
  Widget? _verifiedJoinArea(CompanionTrip trip) {
    final status = VerifiedGate.status.value;

    if (status == null || myRequest != null || trip.isFull) return null;

    if (!status.isVerified) {
      return _card(
        child: SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () => GetVerifiedSheet.show(context, status),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
            child: const Text("Get verified to join"),
          ),
        ),
      );
    }

    final onlyFor = VerifiedGate.onlyFor(trip.whoCanJoin, status);

    if (onlyFor == null) return null;

    return _card(
      child: SizedBox(
        width: double.infinity,
        child: Text(
          onlyFor,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.grey,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _pendingRequestsCard(CompanionTrip trip) {
    final pending = incomingRequests.where((r) => r.isPending).toList();

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Join requests (${pending.length})",
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),

          if (pending.isEmpty) ...[
            const SizedBox(height: 8),
            Text(
              "Nobody has asked to join yet.",
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
            ),
          ],

          for (final request in pending) ...[
            const Divider(height: 24),
            Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: AppTheme.primaryWash,
                  backgroundImage:
                      (request.requesterAvatarUrl?.isNotEmpty ?? false)
                      ? NetworkImage(request.requesterAvatarUrl!)
                      : null,
                  child: (request.requesterAvatarUrl?.isNotEmpty ?? false)
                      ? null
                      : const Icon(
                          Icons.person,
                          size: 16,
                          color: AppTheme.primary,
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          request.requesterName?.trim().isNotEmpty == true
                              ? request.requesterName!
                              : "A traveller",
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (request.requesterVerified) ...[
                        const SizedBox(width: 6),
                        const VerifiedBadgeChip(verified: true),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  onPressed: acting ? null : () => _respond(request, true),
                  icon: const Icon(Icons.check_circle, color: Colors.green),
                  tooltip: "Accept",
                ),
                IconButton(
                  onPressed: acting ? null : () => _respond(request, false),
                  icon: const Icon(Icons.cancel, color: Colors.red),
                  tooltip: "Decline",
                ),
                PopupMenuButton<String>(
                  tooltip: "More",
                  onSelected: (value) async {
                    final name =
                        request.requesterName?.trim().isNotEmpty == true
                        ? request.requesterName!.trim()
                        : "this traveller";

                    if (value == "report") {
                      await reportPerson(
                        context,
                        userId: request.requesterId,
                        name: name,
                        where:
                            "asked to join trip ${trip.headline} (${trip.id})",
                      );
                      return;
                    }

                    final blocked = await confirmAndBlock(
                      context,
                      userId: request.requesterId,
                      name: name,
                    );
                    // Blocking someone also turns their request down.
                    if (blocked && mounted) await _respond(request, false);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: "report", child: Text("Report")),
                    PopupMenuItem(
                      value: "block",
                      child: Text("Decline and block"),
                    ),
                  ],
                ),
              ],
            ),

            // Who is asking - before deciding.
            Padding(
              padding: const EdgeInsets.only(left: 42),
              child: TravellerAboutView(
                userId: request.requesterId,
                compact: true,
                emptyNote: "Hasn't added an About me yet.",
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _acceptedCard(CompanionTripRequest request, CompanionTrip trip) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Trip confirmed",
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 12),
            _costRow("Transport", trip.transportCost),
            _costRow("Hotel", trip.hotelCost),
            const Divider(height: 20),
            _costRow(
              "Estimated cost per person",
              trip.costPerPerson,
              bold: true,
            ),
            const SizedBox(height: 4),
            Text(
              "Each person books their own tickets - Batasari doesn't "
              "sell them. Record what you pay in the squad's Split costs "
              "and it works out who owes whom.",
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 16),
            _PayOrganiser(trip: trip),
            _RevealContact(
              requestId: request.id,
              organiserName: trip.creatorName,
            ),
          ],
        ),
      ),
    );
  }

  Widget _costRow(String label, double amount, {bool bold = false}) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
      fontSize: bold ? 15 : 13.5,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text("₹${amount.round()}", style: style),
        ],
      ),
    );
  }
}

/// The organiser's phone number, fetched only when tapped - not stored
/// beyond this widget's own state, and only reachable at all once the
/// request this screen is showing is genuinely accepted. Shown on the
/// accepted traveller's side, so it is the organiser's number they
/// want, not their own.
class _RevealContact extends StatefulWidget {
  final String requestId;
  final String? organiserName;

  const _RevealContact({required this.requestId, this.organiserName});

  @override
  State<_RevealContact> createState() => _RevealContactState();
}

class _RevealContactState extends State<_RevealContact> {
  bool loading = false;
  ({String? posterPhone, String? companionPhone})? contact;
  bool failed = false;

  Future<void> _reveal() async {
    setState(() {
      loading = true;
      failed = false;
    });

    final result = await CompanionTripService.revealedContact(widget.requestId);

    if (!mounted) return;

    setState(() {
      loading = false;
      contact = result;
      failed = result == null;
    });
  }

  String get _name {
    final first = widget.organiserName?.trim().split(" ").first ?? "";
    return first.isEmpty ? "the organiser" : first;
  }

  @override
  Widget build(BuildContext context) {
    if (contact != null) {
      final phone = contact!.posterPhone?.trim() ?? "";

      // Used to show nothing at all here: the button vanished and no
      // number appeared, which looked broken.
      if (phone.isEmpty) {
        return Text(
          "${_name[0].toUpperCase()}${_name.substring(1)} hasn't added a "
          "phone number. Use Message to talk in the app.",
          style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
        );
      }

      return SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () => LaunchService.call(phone),
          icon: const Icon(Icons.call, color: Colors.green),
          label: Text("Call $_name · $phone"),
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: loading ? null : _reveal,
        icon: loading
            ? const SizedBox(
                height: 16,
                width: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.phone),
        label: Text(
          failed ? "Could not load - try again" : "Show $_name's phone number",
        ),
      ),
    );
  }
}

/// "Pay them the total cost, direct via UPI" from the owner's sketch:
/// the traveller's share, paid straight to the organiser from their
/// own UPI app.
///
/// Only for a verified organiser - paying an unverified stranger's UPI
/// ID up front is exactly how travel scams work - and always behind the
/// payment warning. The money never passes through Batasari.
class _PayOrganiser extends StatefulWidget {
  final CompanionTrip trip;

  const _PayOrganiser({required this.trip});

  @override
  State<_PayOrganiser> createState() => _PayOrganiserState();
}

class _PayOrganiserState extends State<_PayOrganiser> {
  bool loading = true;
  String? upiId;

  @override
  void initState() {
    super.initState();

    if (widget.trip.creatorVerified) {
      _load();
    } else {
      loading = false;
    }
  }

  /// Their UPI ID comes from the trip's squad - the place it is
  /// already shared with the people on the trip for Split costs.
  Future<void> _load() async {
    String? found;

    final squad = await SquadService.forCompanionTrip(widget.trip.id);

    if (squad != null) {
      final members = await SquadService.members(squad.id);

      for (final m in members) {
        if (m.userId == widget.trip.creatorId) found = m.upiId?.trim();
      }
    }

    if (!mounted) return;

    setState(() {
      loading = false;
      upiId = found;
    });
  }

  String get _first {
    final name = widget.trip.creatorName?.trim() ?? "";

    return name.isEmpty ? "the organiser" : name.split(" ").first;
  }

  Future<void> _pay() async {
    final upi = upiId;

    if (upi == null) return;

    final amount = widget.trip.costPerPerson.roundToDouble();
    final payee = widget.trip.creatorName?.trim() ?? _first;

    final go = await confirmUpiPayment(
      context,
      payeeName: payee,
      amount: amount,
    );

    if (!go || !mounted) return;

    final opened = await SquadService.payByUpi(
      upiId: upi,
      payeeName: payee,
      amount: amount,
      note: "Batasari: ${widget.trip.headline}",
    );

    // No UPI app - a desktop browser, or a phone without one. The UPI
    // ID on the clipboard still lets them pay from their bank app.
    if (!opened && mounted) {
      await Clipboard.setData(ClipboardData(text: upi));

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "No UPI app found. Copied $upi - pay ₹${amount.round()} "
            "from your bank app.",
          ),
        ),
      );
    }
  }

  Widget _note(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 16, color: Colors.grey.shade600),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final amount = widget.trip.costPerPerson;

    if (amount <= 0 || loading) return const SizedBox.shrink();

    if (!widget.trip.creatorVerified) {
      return _note(
        "Paying $_first by UPI from here is only for verified "
        "organisers. Agree with them how to settle up.",
      );
    }

    if (upiId == null || upiId!.isEmpty) {
      return _note("$_first hasn't added a UPI ID yet.");
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: _pay,
          icon: const Icon(Icons.currency_rupee),
          label: Text("Pay $_first ₹${amount.round()} by UPI"),
        ),
      ),
    );
  }
}

/// The organiser's photo, name and Verified tick, with Report/Block and -
/// on someone else's trip - Message on its own full-width line. Beside
/// the name it pushed the Verified tick underneath itself on phones with
/// larger text (Lokesh, 9 Oct 2026).
class TripOrganiserHeader extends StatelessWidget {
  const TripOrganiserHeader({
    super.key,
    required this.trip,
    required this.isMine,
    required this.onMessage,
    required this.menu,
  });

  final CompanionTrip trip;

  /// Your own trip: no Message, no menu.
  final bool isMine;

  /// Null while something else is happening on the page.
  final VoidCallback? onMessage;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final photo = trip.creatorAvatarUrl?.isNotEmpty == true
        ? trip.creatorAvatarUrl
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: AppTheme.primaryWash,
              backgroundImage: photo == null ? null : NetworkImage(photo),
              child: photo == null
                  ? const Icon(Icons.person, color: AppTheme.primary)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    trip.creatorName?.trim().isNotEmpty == true
                        ? trip.creatorName!
                        : "A traveller",
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  VerifiedBadgeChip(verified: trip.creatorVerified),
                ],
              ),
            ),
            if (!isMine) menu,
          ],
        ),
        if (!isMine) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onMessage,
              icon: const Icon(Icons.chat_bubble_outline, size: 16),
              label: const Text("Message"),
            ),
          ),
        ],
      ],
    );
  }
}
