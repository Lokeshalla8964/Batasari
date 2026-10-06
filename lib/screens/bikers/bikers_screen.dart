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
import '../../theme/app_theme.dart';
import '../../services/verified_gate.dart';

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
/// regularly (Clubs), and what to ride if you do not own a bike
/// (Rentals).
///
/// Only the first two carry real data. Rides is the existing
/// companion-trip system under [kBikeRidesCategory], so posting,
/// browsing and join requests behave exactly as they do in Explore.
/// Clubs are ordinary Batasari groups. Rentals has no booking partner
/// connected and says so - see [_RentalsTab].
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
      backgroundColor: const Color(0xFFF7F8FC),

      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          "Bikers",
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppTheme.primary,
          unselectedLabelColor: Colors.grey,
          indicatorColor: AppTheme.primary,
          tabs: const [
            Tab(text: "Rides"),
            Tab(text: "Clubs"),
            Tab(text: "Rentals"),
          ],
        ),
      ),

      body: TabBarView(
        controller: _tabController,
        children: const [_RidesTab(), _ClubsTab(), _RentalsTab()],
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
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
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
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
              itemCount: _clubs.length,
              itemBuilder: (context, index) {
                final club = _clubs[index];

                return Card(
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: Colors.grey.shade200),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: AppTheme.primaryWash,
                      child: const Icon(Icons.groups, color: AppTheme.primary),
                    ),
                    title: Text(
                      club.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      [
                        if (club.destination != null) club.destination!,
                        club.isPublic ? "Public" : "Private",
                      ].join(" · "),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _openClub(club),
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
// RENTALS TAB - deliberately empty until a partner is connected
// ============================================================

/// No invented inventory here.
///
/// The same call made when five made-up groups were removed from the
/// app: a list of bikes with prices and ratings that
/// nobody can actually book reads as a real service, and wastes the
/// rider's time when tapping one leads nowhere. This says what is
/// missing instead.
class _RentalsTab extends StatelessWidget {
  const _RentalsTab();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.orange.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.orange.withValues(alpha: 0.18)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline, color: Colors.orange, size: 20),

              const SizedBox(width: 9),

              Expanded(
                child: Text(
                  "Bike rentals are not connected yet. Real availability "
                  "and prices will appear here once a rental partner is "
                  "approved - better to show nothing than a list of bikes "
                  "you cannot actually book.",
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    color: Colors.grey.shade700,
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 40),

        const _EmptyState(
          icon: Icons.two_wheeler,
          title: "Rentals coming soon",
          body:
              "Riding somewhere without your own bike? Post the ride "
              "anyway - someone with a spare seat may be going the "
              "same way.",
          shrink: true,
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

  /// True inside a scrolling parent, where Center would fight the
  /// ListView for height.
  final bool shrink;

  const _EmptyState({
    required this.icon,
    required this.title,
    required this.body,
    this.shrink = false,
  });

  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 52, color: Colors.grey.shade400),

        const SizedBox(height: 14),

        Text(
          title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),

        const SizedBox(height: 6),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Text(
            body,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: Colors.grey.shade600,
            ),
          ),
        ),
      ],
    );

    return shrink ? content : Center(child: content);
  }
}
