import 'package:flutter/material.dart';

import '../../models/companion_trip_model.dart';
import '../../services/companion_trip_service.dart';
import '../../services/connect_service.dart';
import '../../services/traveller_search_service.dart';
import '../../widgets/block_person.dart';
import '../../widgets/companion_trip_card.dart';
import '../../widgets/connect_person_tile.dart';
import '../../widgets/network_photo.dart';
import '../../widgets/traveller_about.dart';
import '../../widgets/direct_message.dart';
import '../explore/companion_trip_detail_screen.dart';
import '../../theme/look.dart';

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
            ? context.look.success
            : context.look.navy,
        side: BorderSide(
          color: link == ConnectState.connected
              ? context.look.success
              : context.look.navy,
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

  /// The same rule as messaging a trip's organiser: free, between
  /// connected travellers (see direct_message.dart).
  Future<void> _message() async {
    final after = await openDirectMessage(
      context,
      userId: t.id,
      name: t.name,
      onBusy: (busy) {
        if (mounted) setState(() => _opening = busy);
      },
    );

    // Asked or accepted from the Message sheet: the Connect button says so.
    if (after != null && mounted) setState(() => _link = after);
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
      backgroundColor: context.look.canvas,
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
              color: context.look.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: context.look.rule),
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
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: context.look.ink,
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
                      Icon(
                        Icons.home_outlined,
                        size: 16,
                        color: context.look.soft,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          t.homeCity!,
                          style: TextStyle(color: context.look.soft),
                        ),
                      ),
                    ],
                  ),
                ],
                if (t.batasariId.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    "Batasari ID: ${t.batasariId}",
                    style: TextStyle(
                      fontSize: 12.5,
                      letterSpacing: 0.5,
                      color: context.look.soft,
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
                            backgroundColor: context.look.brand,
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
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: context.look.ink,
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
              style: TextStyle(color: context.look.soft),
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
      backgroundColor: context.look.wash,
      foregroundColor: context.look.navy,
      child: Text(
        traveller.initials.isEmpty ? "?" : traveller.initials,
        style: TextStyle(fontSize: radius * 0.7, fontWeight: FontWeight.w800),
      ),
    );
  }
}
