import 'package:flutter/material.dart';

import '../../models/companion_trip_model.dart';
import '../../services/auth_service.dart';
import '../../services/companion_trip_service.dart';
import '../../services/connect_service.dart';
import '../../services/premium_gate.dart';
import '../../services/squad_service.dart';
import '../../services/traveller_search_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/block_person.dart';
import '../../widgets/companion_trip_card.dart';
import '../../widgets/connect_person_tile.dart';
import '../../widgets/network_photo.dart';
import '../../widgets/traveller_about.dart';
import '../explore/companion_trip_detail_screen.dart';
import '../groups/squad_chat_screen.dart';
import '../../services/verified_gate.dart';

/// Another traveller's profile, opened from Connect: who they are, their
/// open trips, a way to connect and to message - or block, or report.
///
/// Shows only what a trip card already shows (name, photo, home city,
/// Verified) plus the About me they chose to add. Leaving returns how
/// you're connected now, for the list that opened it.
class TravellerProfileScreen extends StatefulWidget {
  const TravellerProfileScreen({
    super.key,
    required this.traveller,
    this.connectState,
  });

  final TravellerCard traveller;

  /// How you're connected, when the opener knows; otherwise it's looked
  /// up.
  final ConnectState? connectState;

  @override
  State<TravellerProfileScreen> createState() => _TravellerProfileScreenState();
}

class _TravellerProfileScreenState extends State<TravellerProfileScreen> {
  /// Null while loading.
  List<CompanionTrip>? _trips;
  bool _opening = false;

  /// Null while it's looked up.
  late ConnectState? _link = widget.connectState;
  bool _linking = false;

  TravellerCard get t => widget.traveller;

  ConnectPerson get _asPerson => ConnectPerson(
    id: t.id,
    name: t.name,
    photo: t.photo,
    homeCity: t.homeCity,
    link: _link ?? ConnectState.none,
  );

  @override
  void initState() {
    super.initState();
    _loadTrips();
    if (_link == null && !t.isYou) _loadLink();
  }

  Future<void> _loadLink() async {
    var link = ConnectState.none;

    try {
      for (final p in await ConnectService.mine()) {
        if (p.id == t.id) link = p.link;
      }
    } catch (_) {}

    if (mounted) setState(() => _link = link);
  }

  Future<void> _connect() async {
    if (_linking) return;
    setState(() => _linking = true);

    final person = _asPerson;
    final after = person.link == ConnectState.connected
        ? await removeTap(context, person)
        : await connectTap(context, person);

    if (mounted) {
      setState(() {
        _link = after;
        _linking = false;
      });
    }
  }

  Widget _connectButton() {
    final link = _link;

    if (link == null || _linking) {
      return const OutlinedButton(
        onPressed: null,
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    final (label, icon) = switch (link) {
      ConnectState.none => ("Connect", Icons.person_add_alt_1_outlined),
      ConnectState.sent => ("Requested", Icons.schedule),
      ConnectState.received => ("Accept", Icons.check),
      ConnectState.connected => ("Connected", Icons.check_circle),
    };

    return OutlinedButton.icon(
      onPressed: _connect,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 13),
        foregroundColor: link == ConnectState.connected
            ? AppTheme.success
            : AppTheme.primary,
        side: BorderSide(
          color: link == ConnectState.connected
              ? AppTheme.success
              : AppTheme.primary,
        ),
      ),
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }

  Future<void> _loadTrips() async {
    List<CompanionTrip> found = const [];

    try {
      final today = DateUtils.dateOnly(DateTime.now());
      found = (await CompanionTripService.browse(
        creatorId: t.id,
      )).where((trip) => !trip.tripDate.isBefore(today)).toList();
    } catch (_) {}

    if (mounted) setState(() => _trips = found);
  }

  /// The same rule as messaging a trip's organiser: starting a private
  /// chat is Premium; squad chats stay free.
  Future<void> _message() async {
    if (AuthService.user == null) return;

    if (!await VerifiedGate.ensureVerified(context) || !mounted) return;

    final allowed = await PremiumGate.require(
      context,
      feature: "private messages",
      benefit:
          "Message travellers directly, one to one, before you commit to "
          "a trip. Squad chats stay free for everyone.",
    );

    if (!allowed || !mounted) return;

    setState(() => _opening = true);

    try {
      final id = await SquadService.openDirect(t.id);
      final direct = await SquadService.byId(id);

      if (!mounted) return;
      setState(() => _opening = false);

      if (direct != null) await SquadChatScreen.open(context, direct);
    } catch (e) {
      if (!mounted) return;
      setState(() => _opening = false);

      if (await VerifiedGate.handleConnectError(context, e) || !mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Could not open a conversation.")),
      );
    }
  }

  Future<void> _menu(String choice) async {
    if (choice == "block") {
      final blocked = await confirmAndBlock(
        context,
        userId: t.id,
        name: t.name,
      );

      if (blocked && mounted) Navigator.pop(context);
    } else if (choice == "report") {
      await reportPerson(
        context,
        userId: t.id,
        name: t.name,
        where: "Connect search (Batasari ID ${t.batasariId})",
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final trips = _trips;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _link);
      },
      child: _page(trips),
    );
  }

  Widget _page(List<CompanionTrip>? trips) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text(t.name, overflow: TextOverflow.ellipsis),
        centerTitle: true,
        actions: [
          if (!t.isYou)
            PopupMenuButton<String>(
              onSelected: _menu,
              itemBuilder: (_) => const [
                PopupMenuItem(value: "report", child: Text("Report")),
                PopupMenuItem(value: "block", child: Text("Block")),
              ],
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.line),
            ),
            child: Column(
              children: [
                TravellerPhoto(traveller: t, radius: 46),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        t.name,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ink,
                        ),
                      ),
                    ),
                    if (t.verified) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.verified, color: Colors.green, size: 22),
                    ],
                  ],
                ),
                if (t.homeCity != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.home_outlined,
                        size: 16,
                        color: AppTheme.muted,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          t.homeCity!,
                          style: const TextStyle(color: AppTheme.muted),
                        ),
                      ),
                    ],
                  ),
                ],
                if (t.batasariId.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    "Batasari ID: ${t.batasariId}",
                    style: const TextStyle(
                      fontSize: 12.5,
                      letterSpacing: 0.5,
                      color: AppTheme.muted,
                    ),
                  ),
                ],
                TravellerAboutView(
                  userId: t.id,
                  emptyNote: t.isYou ? null : "Hasn't added an About me yet.",
                ),
                if (!t.isYou) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(child: _connectButton()),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _opening ? null : _message,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.primary,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                          icon: _opening
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.chat_bubble_outline),
                          label: const Text("Message"),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text(
            t.isYou ? "Your open trips" : "Their open trips",
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 12),
          if (trips == null)
            const Padding(
              padding: EdgeInsets.only(top: 20),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (trips.isEmpty)
            Text(
              t.isYou
                  ? "You have no open trips right now."
                  : "${t.name.split(" ").first} has no open trips right now.",
              style: const TextStyle(color: AppTheme.muted),
            )
          else
            for (final trip in trips)
              CompanionTripCard(
                trip: trip,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CompanionTripDetailScreen(tripId: trip.id),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

/// A traveller's photo in a circle, or their initials.
class TravellerPhoto extends StatelessWidget {
  const TravellerPhoto({super.key, required this.traveller, this.radius = 24});

  final TravellerCard traveller;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final photo = traveller.photo;

    if (photo != null) {
      return NetworkPhoto(
        url: photo,
        height: radius * 2,
        width: radius * 2,
        radius: radius,
        fallbackIcon: Icons.person,
      );
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: AppTheme.primaryTint,
      foregroundColor: AppTheme.primary,
      child: Text(
        traveller.initials.isEmpty ? "?" : traveller.initials,
        style: TextStyle(fontSize: radius * 0.7, fontWeight: FontWeight.w800),
      ),
    );
  }
}
