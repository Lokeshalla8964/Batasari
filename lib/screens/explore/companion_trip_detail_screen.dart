import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/companion_trip_model.dart';
import '../../models/trip_estimate.dart';
import '../../services/auth_service.dart';
import '../../services/launch_service.dart';
import '../../services/companion_trip_service.dart';
import '../../models/squad_model.dart';
import '../../services/share_service.dart';
import '../../services/squad_service.dart';
import '../groups/squad_chat_screen.dart';
import '../../widgets/verified_badge_chip.dart';
import 'create_companion_trip_screen.dart';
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
import '../../theme/look.dart';
import '../../theme/place_colours.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';
import '../../widgets/place_image.dart';
import '../../services/day_plan_service.dart';
import '../../services/premium_gate.dart';
import '../../widgets/day_stops.dart';
import '../plan/day_plan_builder_screen.dart';
import '../plan/plan_invite_sheet.dart';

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

  /// Invited to this private day plan by its organiser: joins straight
  /// away (supabase/v13).
  bool invited = false;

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
      !mine && loadedTrip.isPrivate
          ? DayPlanService.amInvited(widget.tripId)
          : Future.value(false),
    ]);

    if (!mounted) return;

    setState(() {
      trip = loadedTrip;
      incomingRequests = results[0] as List<CompanionTripRequest>;
      myRequest = results[1] as CompanionTripRequest?;
      squad = results[2] as Squad?;
      invited = results[3] as bool;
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
    final l = context.look;

    return LookCard(
      padding: const EdgeInsets.fromLTRB(18, 4, 14, 4),
      child: Column(
        children: [
          for (var i = 0; i < _coTravellers.length; i++) ...[
            if (i > 0) Divider(height: 1, color: l.rule),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _coTravellers[i].displayName,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: l.ink,
                      ),
                    ),
                  ),
                  ChoiceChip(
                    label: const Text("👍 Yes"),
                    selected: _feedback[_coTravellers[i].userId] == true,
                    onSelected: (_) => _give(_coTravellers[i], true),
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: const Text("Rather not"),
                    selected: _feedback[_coTravellers[i].userId] == false,
                    onSelected: (_) => _give(_coTravellers[i], false),
                  ),
                ],
              ),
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

    // A day plan: the whole day, or only some stops.
    final t = trip;
    List<String>? stopIds;
    if (t != null && t.hasStops) {
      final picked = await pickStopsToJoin(
        context,
        organiser: t.creatorName ?? "the organiser",
        stops: t.stops,
        action: "Ask to join",
      );
      if (picked == null || !mounted) return;
      stopIds = picked.isEmpty ? null : picked;
    }

    setState(() => acting = true);

    final error = await CompanionTripService.requestToJoin(
      widget.tripId,
      stopIds: stopIds,
    );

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

  /// Invited by the organiser: join straight away, for the whole day or
  /// some stops (Lokesh, 20 Oct 2026).
  Future<void> _joinInvited() async {
    final t = trip;
    if (t == null) return;

    if (!await TripSafetyGate.ensureReady(context) || !mounted) return;

    List<String>? stopIds;
    if (t.hasStops) {
      final picked = await pickStopsToJoin(
        context,
        organiser: t.creatorName ?? "the organiser",
        stops: t.stops,
        action: "Join",
      );
      if (picked == null || !mounted) return;
      stopIds = picked.isEmpty ? null : picked;
    }

    setState(() => acting = true);
    final why = await DayPlanService.joinInvited(t.id, stopIds: stopIds);
    if (!mounted) return;
    setState(() => acting = false);

    if (why != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(why)));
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

  /// Premium: this trip at the top of the trip lists for 24 hours.
  Future<void> _boost(CompanionTrip trip) async {
    final ok = await PremiumGate.require(
      context,
      feature: "boost your trip",
      benefit:
          "Your trip at the top of the trip lists for 24 hours, once a week.",
    );

    if (!ok || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);

    try {
      await CompanionTripService.boost(trip.id);
      messenger.showSnackBar(
        const SnackBar(
          content: Text("Boosted: at the top of the trip lists for 24 hours."),
        ),
      );
      await _load();
    } catch (e) {
      final reason = e.toString().replaceFirst("Exception: ", "");
      messenger.showSnackBar(
        SnackBar(content: Text("Couldn't boost: $reason")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.isSignedIn) {
      return const SignInRequired(
        title: "Trip details",
        reason: "Sign in to see this trip and ask to join",
      );
    }

    final l = context.look;
    final t = trip;
    final shown = !loading && t != null;
    final join = shown && !isMine ? _joinState(t) : null;

    return Scaffold(
      backgroundColor: l.canvas,

      // The place's photo runs up under the round buttons.
      extendBodyBehindAppBar: shown,

      appBar: LookBar(
        transparent: shown,
        actions: [
          if (t != null && (!t.isPrivate || isMine))
            LookRoundButton(
              icon: t.isPrivate ? Icons.person_add_alt : Icons.ios_share,
              tooltip: t.isPrivate ? "Invite people" : "Invite others",
              onPressed: () => t.isPrivate
                  ? showPlanInvites(context, tripId: t.id, title: t.headline)
                  : _invite(t),
            ),

          // Only the person who posted it can change or remove it -
          // matching the row policies, which enforce the same thing
          // server-side regardless of what this menu shows.
          if (t != null && isMine)
            PopupMenuButton<String>(
              tooltip: "Trip options",
              style: lookRoundMenuStyle(l),
              icon: const Icon(Icons.more_horiz_rounded, size: 21),
              onSelected: (value) {
                if (value == "edit") {
                  _edit(t);
                } else if (value == "boost") {
                  _boost(t);
                } else if (value == "delete") {
                  _confirmDelete(t);
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: "edit",
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.edit_outlined, size: 20),
                    title: Text("Edit trip"),
                  ),
                ),
                // Premium (v19): to the top of the lists for a day.
                if (!t.isPrivate)
                  PopupMenuItem(
                    value: "boost",
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.bolt, size: 20, color: l.gold),
                      title: const Text("Boost to the top"),
                      subtitle: const Text("Premium · 24 hours, once a week"),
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
                      color: l.danger,
                    ),
                    title: Text(
                      "Delete trip",
                      style: TextStyle(color: l.danger),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),

      body: loading
          ? const Center(child: CircularProgressIndicator())
          : t == null
          ? _notFound()
          : _body(t, join),

      // Request to Join stays in reach however far the page scrolls.
      bottomNavigationBar: t != null && join != null && join.button
          ? _joinBar(t, join)
          : null,
    );
  }

  /// Opens the post form pre-filled with this trip, then reloads if
  /// anything was saved.
  Future<void> _edit(CompanionTrip trip) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => trip.hasStops
            ? DayPlanBuilderScreen(existing: trip)
            : CreateCompanionTripScreen(
                category: trip.category,
                existing: trip,
              ),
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
      if (spotsLeft > 0) "$spotsLeft more can join." else "Trip is full.",
      // The friend asked would be one more going.
      if (trip.costIfYouJoin > 0)
        spotsLeft > 0
            ? "Around Rs.${trip.costIfYouJoin.round()} each with you, split "
                  "between us."
            : "Around Rs.${trip.costPerPerson.round()} each, split between "
                  "us.",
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
    return const Center(
      child: LookEmpty(
        icon: Icons.search_off,
        title: "This trip is no longer available",
      ),
    );
  }

  Widget _body(CompanionTrip trip, _Join? join) {
    final pending = incomingRequests.where((r) => r.isPending).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 36),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TripHero(trip: trip, dates: _shortDates(trip)),

          // Where they stand with it: sent, accepted, full...
          if (join != null && !join.button) _pad(_joinLine(join), top: 20),

          const LookSection(
            title: "Organised by",
            rule: false,
            padding: EdgeInsets.fromLTRB(20, 28, 20, 0),
          ),
          _pad(_posterCard(trip)),

          const LookSection(title: "The plan"),
          _pad(_tripCard(trip)),

          // A day plan's stops, in order, each with its own links.
          if (trip.hasStops) ...[
            LookSection(
              title: "The day",
              hint: trip.isPrivate
                  ? "Private - only the people invited see it."
                  : "${trip.stops.length} stops. Ask to join all of them, or some.",
            ),
            _pad(
              DayStopsTimeline(
                stops: trip.stops,
                asked: myRequest?.stopIds?.toSet(),
              ),
            ),
          ],

          if (isMine) ...[
            LookSection(
              title: "Join requests",
              hint: pending.isEmpty
                  ? "Nobody has asked to join yet."
                  : "${pending.length} waiting for your answer.",
            ),
            if (pending.isNotEmpty) _pad(_pendingRequestsCard(trip, pending)),
          ],

          if (myRequest?.isAccepted == true) ...[
            const LookSection(title: "Trip confirmed"),
            _pad(_acceptedCard(myRequest!, trip)),
          ],

          if (squad != null) _pad(_squadCard(), top: 24),

          if (_tripOver && _coTravellers.isNotEmpty) ...[
            const LookSection(
              title: "How was the trip?",
              hint:
                  "Would you travel with them again? Only the yeses are "
                  "shown - as a count on their profile.",
            ),
            _pad(_feedbackCard()),
          ],
        ],
      ),
    );
  }

  Widget _pad(Widget child, {double top = 14}) {
    return Padding(padding: EdgeInsets.fromLTRB(20, top, 20, 0), child: child);
  }

  /// The squad this trip became: a deep navy card, as on Create.
  Widget _squadCard() {
    final l = context.look;

    return Material(
      color: l.brand,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _openSquad,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 16, 18),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.groups_rounded, color: Colors.white),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Your squad for this trip",
                      style: LookText.heading(19, color: Colors.white),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      "Chat, share locations and split the cost.",
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: Colors.white.withValues(alpha: 0.82),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: _openSquad,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF02204D),
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                ),
                child: const Text("Open"),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _posterCard(CompanionTrip trip) {
    final name = trip.creatorName?.trim().isNotEmpty == true
        ? trip.creatorName!.trim()
        : "this traveller";

    return LookCard(
      padding: const EdgeInsets.all(18),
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

  /// When, who for and roughly what it costs - the things people decide
  /// on - with the organiser's own words under them.
  Widget _tripCard(CompanionTrip trip) {
    final l = context.look;
    final total = trip.transportCost + trip.hotelCost;
    // A day plan's name is already its headline: not again as its words.
    final notes = trip.headline == trip.notes?.trim()
        ? ""
        : trip.notes?.trim() ?? "";

    final facts = <Widget>[
      LookFact(
        icon: Icons.event_outlined,
        label: "When",
        value: _dateLine(trip),
      ),
      LookFact(
        icon: Icons.groups_outlined,
        label: "Who's going",
        value: trip.goingLine,
      ),
      LookFact(
        icon: Icons.how_to_reg_outlined,
        label: "Who can join",
        value: trip.isPrivate
            ? "Only people invited${switch (trip.withWho) {
                "family" => " · Family",
                "friends" => " · Friends",
                "colleagues" => " · Colleagues",
                "other" => "",
                _ => "",
              }}"
            : _whoLine(trip.whoCanJoin),
      ),
      if (trip.hasPlanCosts)
        LookFact(
          icon: Icons.payments_outlined,
          label: "Rough cost",
          value:
              "About ${_rupees(trip.costPerPerson)} each with "
              "${trip.going} going",
          note: _planCostNote(trip),
        )
      else if (total > 0)
        LookFact(
          icon: Icons.payments_outlined,
          label: "Rough cost",
          value: "${_rupees(total)} · split between everyone who goes",
          note: trip.transportCost > 0 && trip.hotelCost > 0
              ? "${_rupees(trip.transportCost)} travel + "
                    "${_rupees(trip.hotelCost)} stay"
              : null,
        ),
    ];

    return LookCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < facts.length; i++) ...[
            if (i > 0) const SizedBox(height: 16),
            facts[i],
          ],
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 18),
            Divider(height: 1, color: l.rule),
            const SizedBox(height: 16),
            const CapsLabel("In their words"),
            const SizedBox(height: 6),
            Text(notes, style: LookText.hint(color: l.ink, size: 16.5)),
          ],
        ],
      ),
    );
  }

  /// "Sun 18 Oct", "18 – 19 Oct" or "30 Oct – 2 Nov": the dates on a pill.
  String _shortDates(CompanionTrip trip) {
    final start = trip.tripDate;
    final end = trip.returnDate;

    if (end == null || !end.isAfter(start)) return _day(start);

    if (end.month == start.month && end.year == start.year) {
      return "${start.day} – ${end.day} ${_months[start.month - 1]}";
    }

    return "${start.day} ${_months[start.month - 1]} – "
        "${end.day} ${_months[end.month - 1]}";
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

  /// Where someone stands with a trip that isn't theirs: a button
  /// (Request to Join, or Get verified to join) or a line saying how it
  /// stands.
  _Join _joinState(CompanionTrip trip) {
    final status = VerifiedGate.status.value;

    // Verified to connect: without the tick, the join area leads to it
    // instead of failing on Request to Join; with it, a women-only or
    // men-only trip says so when the confirmed gender doesn't match.
    if (status != null && myRequest == null && !trip.isFull) {
      if (!status.isVerified) {
        return _Join.button(
          "Get verified to join",
          () => GetVerifiedSheet.show(context, status),
        );
      }

      final onlyFor = VerifiedGate.onlyFor(trip.whoCanJoin, status);

      if (onlyFor != null) return _Join.line(onlyFor, Icons.lock_outline);
    }

    final request = myRequest;

    if (trip.isFull && request == null) {
      return const _Join.line("This trip is full", Icons.event_busy_outlined);
    } else if (request == null && invited) {
      return _Join.button("Join", acting ? null : _joinInvited);
    } else if (request == null) {
      return _Join.button(
        trip.hasStops ? "Ask to join" : "Request to Join",
        acting ? null : _requestToJoin,
      );
    } else if (request.isPending) {
      return const _Join.line(
        "Request sent - waiting for the poster",
        Icons.hourglass_top_rounded,
      );
    } else if (request.isAccepted) {
      return const _Join.line(
        "You're in! See details below.",
        Icons.check_circle_rounded,
        good: true,
      );
    } else {
      return const _Join.line(
        "Your request was not accepted",
        Icons.do_not_disturb_on_outlined,
      );
    }
  }

  /// The bar under someone else's trip: what it costs each and how many
  /// more can join, beside the screen's one main button.
  Widget _joinBar(CompanionTrip trip, _Join join) {
    final l = context.look;
    // With them in: what they'd pay if they joined.
    final cost = trip.costIfYouJoin;
    final room = trip.canJoin > 0 ? "${trip.canJoin} more can join" : "Full";

    return DecoratedBox(
      decoration: BoxDecoration(
        color: l.surface,
        border: Border(top: BorderSide(color: l.rule)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cost > 0 ? "About ${_rupees(cost)} each" : room,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      // Prices in the sans: the serif has no rupee sign.
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: l.ink,
                      ),
                    ),
                    if (cost > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        room,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: l.soft),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                onPressed: join.onTap,
                child: acting
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(join.label),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Sent, accepted, full: a line near the top, under the place.
  Widget _joinLine(_Join join) {
    final l = context.look;

    return LookCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: Row(
        children: [
          Icon(join.icon, size: 22, color: join.good ? l.success : l.soft),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              join.label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: join.good ? l.success : l.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pendingRequestsCard(
    CompanionTrip trip,
    List<CompanionTripRequest> pending,
  ) {
    final l = context.look;

    return LookCard(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      child: Column(
        children: [
          for (var i = 0; i < pending.length; i++) ...[
            if (i > 0) Divider(height: 1, color: l.rule),
            _requestRow(trip, pending[i]),
          ],
        ],
      ),
    );
  }

  Widget _requestRow(CompanionTrip trip, CompanionTripRequest request) {
    final l = context.look;
    final shown = request.requesterName?.trim().isNotEmpty == true
        ? request.requesterName!
        : "A traveller";

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              LookAvatar(
                name: shown,
                photo: request.requesterAvatarUrl,
                radius: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      shown,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: LookText.heading(17, color: l.ink),
                    ),
                    if (request.requesterVerified) ...[
                      const SizedBox(height: 2),
                      const VerifiedBadgeChip(verified: true),
                    ],
                  ],
                ),
              ),
              IconButton.filled(
                onPressed: acting ? null : () => _respond(request, true),
                style: IconButton.styleFrom(
                  backgroundColor: l.success,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.check_rounded),
                tooltip: "Accept",
              ),
              const SizedBox(width: 4),
              IconButton.outlined(
                onPressed: acting ? null : () => _respond(request, false),
                style: IconButton.styleFrom(
                  foregroundColor: l.danger,
                  side: BorderSide(color: l.rule),
                ),
                icon: const Icon(Icons.close_rounded),
                tooltip: "Decline",
              ),
              PopupMenuButton<String>(
                tooltip: "More",
                onSelected: (value) async {
                  final name = request.requesterName?.trim().isNotEmpty == true
                      ? request.requesterName!.trim()
                      : "this traveller";

                  if (value == "report") {
                    await reportPerson(
                      context,
                      userId: request.requesterId,
                      name: name,
                      where: "asked to join trip ${trip.headline} (${trip.id})",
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

          // A day plan: the stops they asked for.
          if (request.stopIds != null && trip.hasStops)
            Padding(
              padding: const EdgeInsets.only(left: 52, right: 8, bottom: 4),
              child: Text(
                "Asked for ${request.stopIds!.length} of ${trip.stops.length} stops: "
                "${[for (final s in trip.stops)
                  if (request.stopIds!.contains(s.id)) s.activity].join(", ")}",
                style: TextStyle(fontSize: 12.5, color: l.soft),
              ),
            ),

          // Who is asking - before deciding.
          Padding(
            padding: const EdgeInsets.only(left: 52, right: 8),
            child: TravellerAboutView(
              userId: request.requesterId,
              compact: true,
              emptyNote: "Hasn't added an About me yet.",
            ),
          ),
        ],
      ),
    );
  }

  Widget _acceptedCard(CompanionTripRequest request, CompanionTrip trip) {
    final l = context.look;

    return LookCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // A day plan, or a trip posted without costs, would only list
          // ₹0 three times.
          if (trip.hasPlanCosts) ...[
            ..._planCostRows(trip),
            Divider(height: 24, color: l.rule),
            _costRow(
              "Estimated cost per person",
              trip.costPerPerson,
              bold: true,
            ),
            const SizedBox(height: 8),
          ] else if (trip.transportCost + trip.hotelCost > 0) ...[
            _costRow("Transport", trip.transportCost),
            _costRow("Hotel", trip.hotelCost),
            Divider(height: 24, color: l.rule),
            _costRow(
              "Estimated cost per person",
              trip.costPerPerson,
              bold: true,
            ),
            const SizedBox(height: 8),
          ],
          Text(
            "Each person books their own tickets - Batasari doesn't "
            "sell them. Record what you pay in the squad's Split costs "
            "and it works out who owes whom.",
            style: TextStyle(fontSize: 12.5, height: 1.4, color: l.soft),
          ),
          const SizedBox(height: 18),
          _PayOrganiser(trip: trip),
          _RevealContact(
            requestId: request.id,
            organiserName: trip.creatorName,
          ),
        ],
      ),
    );
  }

  /// What a plan's figure is made of, and what it comes to when the trip
  /// fills - for the trip's "Rough cost".
  String _planCostNote(CompanionTrip trip) {
    final fixed = trip.transportCost + trip.hotelCost;
    final full = trip.spotsTotal + 1;

    final parts = [
      if (trip.costEach > 0) "Own costs ${_rupees(trip.costEach)} each",
      if (trip.roomCost > 0)
        "Stay ${_rupees(trip.roomCost)} a room, two to a room",
      if (trip.carCost > 0)
        "Car ${_rupees(trip.carCost)}, ${TripRates.carSeats} to a car",
      if (fixed > 0) "Booked for the group ${_rupees(fixed)}",
    ];

    return [
      parts.join(" · "),
      if (!trip.costSplit.isEven && full > trip.going)
        "About ${_rupees(trip.costSplit.perPersonFor(full))} each if all "
            "$full go",
    ].where((s) => s.isNotEmpty).join("\n");
  }

  /// Each part of a plan's figure for one person, with everyone now going.
  List<Widget> _planCostRows(CompanionTrip trip) {
    final n = trip.going;
    final fixed = trip.transportCost + trip.hotelCost;

    return [
      if (trip.costEach > 0) _costRow("Your own costs", trip.costEach),
      if (trip.roomCost > 0)
        _costRow(
          "Stay, your share",
          trip.roomCost * CostSplit.roomsFor(n) / n,
        ),
      if (trip.carCost > 0)
        _costRow("Car, your share", trip.carCost * CostSplit.carsFor(n) / n),
      if (fixed > 0) _costRow("Group booking, your share", fixed / n),
    ];
  }

  Widget _costRow(String label, double amount, {bool bold = false}) {
    final l = context.look;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: bold ? 15 : 14,
                fontWeight: bold ? FontWeight.w600 : FontWeight.w500,
                color: bold ? l.ink : l.soft,
              ),
            ),
          ),
          Text(
            "₹${amount.round()}",
            style: bold
                ? TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: l.ink,
                  )
                : TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: l.ink,
                  ),
          ),
        ],
      ),
    );
  }
}

/// What the join area shows: the main button, or a line.
class _Join {
  const _Join.button(this.label, this.onTap)
    : button = true,
      icon = null,
      good = false;

  const _Join.line(this.label, this.icon, {this.good = false})
    : button = false,
      onTap = null;

  final String label;
  final bool button;
  final VoidCallback? onTap;
  final IconData? icon;

  /// Accepted: said in green.
  final bool good;
}

/// The top of a trip: its place's photo melting into the place's deep
/// colour, as on Home's trip cards, and on the colour what kind of trip
/// it is, where, and when.
class _TripHero extends StatelessWidget {
  const _TripHero({required this.trip, required this.dates});

  final CompanionTrip trip;

  /// The dates, short: "18 – 19 Oct".
  final String dates;

  @override
  Widget build(BuildContext context) {
    final place = trip.trendPlace;
    final colour = placeColour(PlaceImage.guideFor(place)?.name ?? place);
    final photo = 250 + MediaQuery.paddingOf(context).top;

    final toPlace =
        !trip.isCityPlan &&
        !trip.isHiddenGems &&
        (trip.destination?.trim().isNotEmpty ?? false);

    final under = toPlace
        ? "from ${trip.city}"
        : [
            if (trip.isCityPlan && trip.destination?.trim().isNotEmpty == true)
              "Meet at ${trip.destination!.trim()}",
            if (trip.isCityPlan && trip.startTime != null) trip.startTime!,
          ].join(" · ");

    final who = switch (trip.whoCanJoin) {
      "women_only" => "Women only",
      "men_only" => "Men only",
      _ => null,
    };

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
      child: ColoredBox(
        color: colour,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: photo,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PlaceImage(place: place, height: photo),

                  // A shade at the top for the round buttons and the
                  // phone's clock; the photo melts into the place's
                  // colour at the bottom.
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0, 0.32, 0.7, 1],
                          colors: [
                            Colors.black.withValues(alpha: 0.32),
                            Colors.transparent,
                            colour.withValues(alpha: 0),
                            colour,
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CapsLabel(
                    trip.isCityPlan ? "Day plan in the city" : trip.category,
                    color: Colors.white.withValues(alpha: 0.78),
                  ),
                  const SizedBox(height: 6),
                  Semantics(
                    header: true,
                    child: Text(
                      toPlace ? trip.destination!.trim() : trip.headline,
                      style: LookText.heading(
                        34,
                        color: Colors.white,
                        height: 1.05,
                      ),
                    ),
                  ),
                  if (under.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      under,
                      style: LookText.hint(
                        color: Colors.white.withValues(alpha: 0.9),
                        size: 16,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      GlassPill(dates, icon: Icons.event_outlined),
                      GlassPill(
                        trip.canJoin > 0
                            ? "${trip.canJoin} more can join"
                            : "Full",
                        icon: Icons.groups_outlined,
                      ),
                      if (who != null)
                        GlassPill(who, icon: Icons.verified_user_outlined),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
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
          style: TextStyle(fontSize: 13, color: context.look.soft),
        );
      }

      return SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () => LaunchService.call(phone),
          icon: Icon(Icons.call, color: context.look.success),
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

    // The shared part only: their own ticket and food aren't the
    // organiser's to collect.
    final amount = widget.trip.sharePerPerson.roundToDouble();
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
          Icon(Icons.info_outline, size: 16, color: context.look.soft),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12, color: context.look.soft),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final amount = widget.trip.sharePerPerson;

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
    final l = context.look;
    final name = trip.creatorName?.trim().isNotEmpty == true
        ? trip.creatorName!
        : "A traveller";

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            LookAvatar(name: name, photo: trip.creatorAvatarUrl, radius: 26),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: LookText.heading(21, color: l.ink),
                  ),
                  const SizedBox(height: 3),
                  VerifiedBadgeChip(verified: trip.creatorVerified),
                ],
              ),
            ),
            if (!isMine) menu,
          ],
        ),
        if (!isMine) ...[
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onMessage,
              icon: const Icon(Icons.chat_bubble_outline, size: 17),
              label: const Text("Message"),
            ),
          ),
        ],
      ],
    );
  }
}
