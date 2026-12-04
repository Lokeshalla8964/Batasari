import 'package:flutter/material.dart';

import '../../models/companion_trip_model.dart';
import '../../services/companion_trip_service.dart';
import '../../widgets/companion_trip_card.dart';
import '../explore/companion_trip_detail_screen.dart';
import '../explore/create_companion_trip_screen.dart';
import '../../models/squad_model.dart';
import '../../services/squad_service.dart';
import '../groups/create_group_screen.dart';
import '../groups/squad_chat_screen.dart';
import '../../services/live_location_service.dart';
import '../../services/rider_help_service.dart';
import '../../services/verified_gate.dart';
import '../../theme/look.dart';
import '../../theme/place_colours.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';
import 'ride_card.dart';
import 'rider_help_parts.dart';

/// The companion-trip category this tab reads and writes.
///
/// A plain category string rather than a new table: a bike ride is a
/// posted trip other people request to join, which is exactly what
/// companion_trips already models. A separate table would duplicate
/// join requests, spot counting and RLS for no gain.
const String kBikeRidesCategory = "Bike Rides";

/// The Bikers tab.
///
/// Three things in one place because to a rider they are one activity,
/// not three features: who is riding where (Rides), who to ride with
/// regularly (Clubs), and where to get the bike fixed or filled up on
/// the way (Garages). Above them, on every tab, ride mode and Find help
/// ([RideCard]) - help when a ride goes wrong.
///
/// Rides is the existing companion-trip system under
/// [kBikeRidesCategory], so posting, browsing and join requests behave
/// exactly as they do in Explore. Clubs are ordinary Batasari groups.
/// Garages lists the repair shops and petrol pumps on the map near you.
///
/// Garages took Rentals' place (Lokesh, 4 Dec 2026: "Remove rentals,
/// keep any other in that place"): Rentals had no booking partner and
/// only ever said "coming soon".
class BikersScreen extends StatefulWidget {
  const BikersScreen({super.key});

  @override
  State<BikersScreen> createState() => _BikersScreenState();
}

class _BikersScreenState extends State<BikersScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const LookBar(),

      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LookPageTitle(
            "Bikers",
            hint: "Rides to join, clubs to ride with.",
            padding: EdgeInsets.symmetric(horizontal: 20),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: RideCard(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
            child: LookPillTabs(
              controller: _tabController,
              tabs: const ["Rides", "Clubs", "Garages"],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: const [_RidesTab(), _ClubsTab(), _GaragesTab()],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// RIDES TAB - real companion trips, category "Bike Rides"
// ============================================================

class _RidesTab extends StatefulWidget {
  const _RidesTab();

  @override
  State<_RidesTab> createState() => _RidesTabState();
}

class _RidesTabState extends State<_RidesTab> {
  List<CompanionTrip>? rides;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await CompanionTripService.browse(
      category: kBikeRidesCategory,
    );

    if (!mounted) return;

    setState(() => rides = result);
  }

  Future<void> _openCreate() async {
    if (!await VerifiedGate.ensureVerified(context) || !mounted) return;

    final posted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            const CreateCompanionTripScreen(category: kBikeRidesCategory),
      ),
    );

    if (posted == true) {
      setState(() => rides = null);
      _load();
    }
  }

  Future<void> _openDetail(CompanionTrip ride) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CompanionTripDetailScreen(tripId: ride.id),
      ),
    );

    // A join request may have been sent, or the last seat taken,
    // while the detail screen was open.
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        if (rides == null)
          const Center(child: CircularProgressIndicator())
        else if (rides!.isEmpty)
          const _EmptyState(
            icon: Icons.two_wheeler_outlined,
            title: "No rides posted yet",
            body:
                "Post where you are riding and let other bikers "
                "request to join you.",
          )
        else
          RefreshIndicator(
            onRefresh: _load,
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 90),
              itemCount: rides!.length,
              itemBuilder: (context, index) {
                final ride = rides![index];

                return CompanionTripCard(
                  trip: ride,
                  onTap: () => _openDetail(ride),
                );
              },
            ),
          ),

        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            onPressed: _openCreate,
            icon: const Icon(Icons.add),
            label: const Text("Post a ride"),
          ),
        ),
      ],
    );
  }
}

// ============================================================
// CLUBS TAB - the existing group system
// ============================================================

/// Riding clubs are ordinary Batasari squads, not a parallel type.
///
/// A club created here is the same squad the Chats tab lists, with the
/// same live chat, invite code and cost split - which is the point: a
/// club whose members cannot talk to each other is not a club. Clubs
/// used to live in an in-memory list and vanished when the app closed;
/// they are Supabase rows now, like every other squad.
class _ClubsTab extends StatefulWidget {
  const _ClubsTab();

  @override
  State<_ClubsTab> createState() => _ClubsTabState();
}

class _ClubsTabState extends State<_ClubsTab> {
  List<Squad> _clubs = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final mine = await SquadService.mySquads();

    if (!mounted) return;

    setState(() {
      _clubs = mine.where((s) => !s.isDirect).toList();
      _loading = false;
    });
  }

  Future<void> _openCreate() async {
    if (!await VerifiedGate.ensureVerified(context) || !mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreateGroupScreen()),
    );

    if (mounted) _load();
  }

  Future<void> _openClub(Squad club) async {
    await SquadChatScreen.open(context, club);

    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (_clubs.isEmpty)
          const _EmptyState(
            icon: Icons.groups_outlined,
            title: "No clubs yet",
            body:
                "Start a riding club and invite the people you ride "
                "with. Members get a live chat and a shared cost split.",
          )
        else
          RefreshIndicator(
            onRefresh: _load,
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 90),
              itemCount: _clubs.length,
              itemBuilder: (context, index) {
                final club = _clubs[index];

                return LookCard(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                  onTap: () => _openClub(club),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: placeColour(
                          club.destination ?? club.name,
                        ),
                        child: const Icon(
                          Icons.groups_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              club.name,
                              style: LookText.heading(
                                18,
                                color: context.look.ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              [
                                if (club.destination != null) club.destination!,
                                club.isPublic ? "Public" : "Private",
                              ].join(" · "),
                              style: TextStyle(
                                fontSize: 13,
                                color: context.look.soft,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: context.look.faint,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            heroTag: "bikers_create_club",
            onPressed: _openCreate,
            icon: const Icon(Icons.add),
            label: const Text("Create a club"),
          ),
        ),
      ],
    );
  }
}

// ============================================================
// GARAGES TAB - repair shops and petrol pumps near you
// ============================================================

/// Repair and puncture shops, and petrol pumps, on the map near you -
/// nearest first, each with Call (when the map has a number) and
/// Directions. The same lists Find help shows a rider who's stuck, here
/// for any day: a slow puncture before a long ride, or fuel on a road
/// you don't know.
class _GaragesTab extends StatefulWidget {
  const _GaragesTab();

  @override
  State<_GaragesTab> createState() => _GaragesTabState();
}

class _GaragesTabState extends State<_GaragesTab>
    with AutomaticKeepAliveClientMixin {
  HelpProblem _kind = HelpProblem.repair;
  (double, double)? _here;
  String? _whyNoLocation;
  bool _locating = true;

  // Switching tabs keeps the list instead of asking the map again.
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    final (at, problem) = await LiveLocationService.here();
    if (!mounted) return;

    setState(() {
      _locating = false;
      if (at != null) _here = (at.latitude, at.longitude);
      _whyNoLocation = at == null ? problem : null;
    });
  }

  Widget _chip(HelpProblem kind, String label) {
    return ChoiceChip(
      label: Text(label),
      avatar: Icon(
        problemIcon(kind),
        size: 18,
        color: _kind == kind ? context.look.onNavy : context.look.navy,
      ),
      selected: _kind == kind,
      showCheckmark: false,
      onSelected: (_) => setState(() => _kind = kind),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final l = context.look;
    final here = _here;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _chip(HelpProblem.repair, "Repair & puncture"),
            _chip(HelpProblem.petrol, "Petrol pumps"),
          ],
        ),
        const SizedBox(height: 14),
        if (here != null)
          HelpPlaces(
            problem: _kind,
            lat: here.$1,
            lng: here.$2,
            titled: false,
            everything: true,
          )
        else if (_locating)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          HelpNote(
            icon: Icons.location_off_outlined,
            text:
                "${_whyNoLocation ?? "Couldn't get your location."} It's "
                "needed to show what's near you.",
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _locate,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text("Try again"),
            ),
          ),
        ],
        const SizedBox(height: 18),
        Text(
          "Stuck on a ride? Find help, at the top, can also ask Verified "
          "riders near you to come.",
          style: TextStyle(fontSize: 13, height: 1.45, color: l.soft),
        ),
      ],
    );
  }
}

// ============================================================
// SHARED
// ============================================================

/// Same visual language as the empty states in category_screen.dart,
/// kept local rather than shared: that one is private to its file, and
/// twenty lines of copy beats a shared widget two screens then have to
/// agree about.
class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;

  const _EmptyState({
    required this.icon,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    final content = LookEmpty(icon: icon, title: title, hint: body);

    // Centred in the space under the ride card, as before - and it
    // scrolls on a phone too short for it (a small screen, big text).
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(child: content),
        ),
      ),
    );
  }
}
