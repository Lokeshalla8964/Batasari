import 'package:flutter/material.dart';

import '../../data/destination_data.dart';
import '../../services/companion_trip_service.dart';
import '../../models/destination_model.dart';
import '../../models/companion_trip_model.dart';
import '../../services/auth_service.dart';
import '../../services/nearby_service.dart';
import '../../services/notification_service.dart';
import '../../services/trip_store.dart';
import '../../widgets/destination_card.dart';
import '../../widgets/user_avatar.dart';
import '../explore/open_trips_screen.dart';
import '../explore/companion_trip_detail_screen.dart';
import '../explore/destination_details_screen.dart';
import '../notifications/notifications_screen.dart';
import '../nearby/live_nearby_screen.dart';
import '../profile/my_trip_screen.dart';
import '../explore/create_companion_trip_screen.dart';
import '../../services/verified_gate.dart';
import '../planner/plan_trip_screen.dart';
import '../safety/safety_screen.dart';
import '../profile/profile_screen.dart';
import '../../theme/app_theme.dart';
import '../../widgets/premium_renew_banner.dart';
import '../../data/india_places.dart';
import '../../widgets/place_discovery.dart';
import '../../widgets/trending_tag.dart';
import '../../widgets/famous_places.dart';
import '../../services/user_location.dart';
import '../../widgets/verify_banner.dart';

/// What Home lists, fetched together.
typedef _HomeLists = ({
  List<CompanionTrip> thisWeek,
  List<CompanionTrip> later,
  List<MyTrip> mine,
});

const Color _bg = Color(0xFFF7F8FC);

const _weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
const _monthNames = [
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

/// "Sat 10 Oct".
String _shortDay(DateTime d) =>
    "${_weekdays[d.weekday - 1]} ${d.day} ${_monthNames[d.month - 1]}";
const Color _ink = Color(0xFF172033);
const Color _primary = AppTheme.primary;
const Color _muted = Color(0xFF6B7280);

class HomePage extends StatefulWidget {
  /// Bumped when the traveller comes back to the Home tab: Home is kept
  /// between tab switches now, so it refreshes quietly instead.
  static final ValueNotifier<int> cameBack = ValueNotifier(0);

  /// Home's lists, on their way before Home is on screen.
  static Future<_HomeLists>? _early;
  static DateTime? _earlyAt;

  /// Starts loading Home's lists - called by the splash screen, so Home
  /// opens on them instead of a spinner.
  static void prefetch() {
    if (_early != null) return;

    _early = _HomePageState._fetch();
    _earlyAt = DateTime.now();
  }

  /// Switches the shell to the Explore tab. Pushing ExploreScreen as a
  /// route instead would stack a second Explore on top of Home, with
  /// its own AppBar under the shell's.
  final VoidCallback? onOpenExplore;

  const HomePage({super.key, this.onOpenExplore});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final TextEditingController searchController = TextEditingController();

  String query = "";

  /// Bumped when the search box is submitted, so famous places are
  /// looked up at once rather than after the typing pause.
  int _submitted = 0;
  String _submittedQuery = "";

  bool loading = true;

  /// Trips you're organising or asked to join, soonest first.
  List<MyTrip> myTrips = const [];

  /// Open companion trips leaving in the next seven days, soonest
  /// first. Connecting travellers is the point of the app, so these sit
  /// near the top of Home rather than only inside a category tab.
  List<CompanionTrip> tripsThisWeek = const [];

  /// Open trips further ahead, soonest first - their own row under this
  /// week's. Home used to show only this week's whenever there were any,
  /// so a trip posted for next month never appeared (Lokesh, 8 Oct 2026).
  List<CompanionTrip> tripsLater = const [];

  String get userName => AuthService.displayName;

  @override
  void initState() {
    super.initState();
    _load();
    HomePage.cameBack.addListener(_reload);
    UserLocation.position.addListener(_prefetchNearby);
    _prefetchNearby();
  }

  /// A quiet refresh: what's on screen stays until the new lists arrive.
  void _reload() => _load();

  @override
  void dispose() {
    HomePage.cameBack.removeListener(_reload);
    UserLocation.position.removeListener(_prefetchNearby);
    searchController.dispose();
    super.dispose();
  }

  /// Near you's Sights, fetched as soon as Home knows where the
  /// traveller is, so the screen opens on a list instead of a spinner.
  /// Skipped when a recent list for here is already kept.
  void _prefetchNearby() {
    final here = UserLocation.position.value;

    if (here == null) return;

    NearbyService.prefetch(
      lat: here.lat,
      lng: here.lng,
      categories: const ["sights"],
    );
  }

  /// Everything Home lists, asked for at the same time. One after
  /// another, they used to keep Home on its spinner for the sum of them.
  static Future<_HomeLists> _fetch() async {
    final weekOut = CompanionTripService.todayInIndia.add(
      const Duration(days: 8),
    );

    try {
      final (_, _, thisWeek, later, mine) = await (
        TripStore.load(),
        NotificationService.load(),
        CompanionTripService.browse(before: weekOut, limit: 8),
        CompanionTripService.browse(from: weekOut, limit: 8),
        CompanionTripService.myUpcoming(),
      ).wait;

      return (thisWeek: thisWeek, later: later, mine: mine);
    } catch (_) {
      // Each list copes with its own failures; this is a last guard so
      // Home never stays on its spinner.
      return (
        thisWeek: const <CompanionTrip>[],
        later: const <CompanionTrip>[],
        mine: const <MyTrip>[],
      );
    }
  }

  Future<void> _load() async {
    // Started on the splash screen, if it was - and not long ago: Home
    // may open later, from another tab.
    final early = HomePage._early;
    final fresh =
        HomePage._earlyAt != null &&
        DateTime.now().difference(HomePage._earlyAt!) <
            const Duration(seconds: 30);
    HomePage._early = null;

    final lists = await ((fresh ? early : null) ?? _fetch());

    if (!mounted) {
      return;
    }

    // Your own trips are in Your trips, so the rows of trips to join
    // don't show them again.
    final mineIds = {for (final m in lists.mine) m.trip.id};

    setState(() {
      myTrips = lists.mine.take(8).toList();
      tripsThisWeek = lists.thisWeek
          .where((t) => !mineIds.contains(t.id))
          .toList();
      tripsLater = lists.later.where((t) => !mineIds.contains(t.id)).toList();
      loading = false;
    });
  }

  // ============================================================
  // GREETING
  // ============================================================

  String getGreeting() {
    final hour = DateTime.now().hour;

    if (hour < 12) {
      return "Good morning 👋";
    } else if (hour < 17) {
      return "Good afternoon ☀️";
    } else {
      return "Good evening 🌙";
    }
  }

  /// Avatar fallback until real photos exist.
  String get initials => AuthService.initials;

  // ============================================================
  // NAVIGATION
  // ============================================================

  Future<void> _openAndRefresh(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

    if (!mounted) {
      return;
    }

    // Trips and unread counts can both change while away - quietly,
    // without a spinner.
    setState(() {});
    _load();
  }

  /// Real places around wherever the traveller is standing.
  ///
  /// This used to open the destination of the first planned trip - or,
  /// for anyone without one, the first destination in the list - so
  /// most people tapping "Nearby" in Hyderabad got Ananthagiri Hills,
  /// 80 km away.
  void _openNearby() {
    _openAndRefresh(const LiveNearbyScreen.nearMe());
  }

  void _openDestination(Destination d) {
    _openAndRefresh(DestinationDetailsScreen(destination: d));
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final searching = query.trim().isNotEmpty;

    return Container(
      color: _bg,
      child: ListView(
        // Room at the end for Dari's floating button, so it never
        // covers the last shortcut.
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          _header(),

          if (searching) ..._searchResults() else ..._feed(),
        ],
      ),
    );
  }

  // ============================================================
  // HEADER
  // ============================================================

  Widget _header() {
    final unread = NotificationService.unreadCount;

    return Container(
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(
        16,
        MediaQuery.of(context).padding.top + 14,
        16,
        16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      getGreeting(),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _muted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    // Rebuilds when the profile name loads or is
                    // edited - otherwise the greeting stayed on the
                    // email-prefix fallback until the whole screen
                    // happened to rebuild for some other reason.
                    ValueListenableBuilder<String?>(
                      valueListenable: AuthService.profileName,
                      builder: (context, _, _) => Text(
                        userName,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // ------------------------------------------------
              // BELL
              // ------------------------------------------------
              InkWell(
                onTap: () => _openAndRefresh(const NotificationsScreen()),
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: _bg,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: const Icon(
                          Icons.notifications_none,
                          size: 20,
                          color: _ink,
                        ),
                      ),

                      if (unread > 0)
                        Positioned(
                          top: -2,
                          right: -2,
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 18),
                            height: 18,
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0xFFDC2626),
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: Text(
                              "$unread",
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 4),

              // ------------------------------------------------
              // AVATAR
              // ------------------------------------------------
              InkWell(
                onTap: () => _openAndRefresh(const ProfileScreen()),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  // Shows the user's real photo once they set one, and
                  // falls back to their initials until then.
                  child: const UserAvatar(radius: 20),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // --------------------------------------------------
          // SEARCH — a real controller, not decoration
          // --------------------------------------------------
          TextField(
            controller: searchController,
            textInputAction: TextInputAction.search,
            onChanged: (value) => setState(() => query = value),
            onSubmitted: (value) => setState(() {
              _submittedQuery = value.trim();
              _submitted++;
            }),
            style: const TextStyle(fontSize: 13, color: _ink),
            decoration: InputDecoration(
              hintText: "Search places, activities or budget…",
              hintStyle: const TextStyle(
                fontSize: 13,
                color: Color(0xFF9CA3AF),
              ),
              prefixIcon: const Icon(
                Icons.search,
                size: 20,
                color: Color(0xFF9CA3AF),
              ),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      color: _muted,
                      onPressed: () {
                        searchController.clear();
                        setState(() => query = "");
                      },
                    ),
              filled: true,
              fillColor: _bg,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 13),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(color: Colors.grey.shade200),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(color: Colors.grey.shade200),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: const BorderSide(color: _primary),
              ),
            ),
          ),

          const VerifyBanner(margin: EdgeInsets.only(top: 12)),
        ],
      ),
    );
  }

  // ============================================================
  // SEARCH RESULTS
  // ============================================================

  List<Widget> _searchResults() {
    // Guides match a word's start: "caves" finds Araku through Borra
    // Caves, and "ra" no longer lists guides with an "ra" inside a word.
    final results = destinations.where((d) => d.matchesQuery(query)).toList();
    final exact = exactIndiaPlace(query);

    // Famous places for a place named in full, or for anything once the
    // box is submitted.
    final famous = FamousSearchResults.willSearch(
      query,
      submitted: query.trim() == _submittedQuery,
      place: exact,
    );

    return [
      // Places first, as each letter is typed: "ra" offers Rajasthan,
      // Raipur and Rameswaram at once.
      PlaceSuggestionList(
        query: query,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        otherResults: results.isNotEmpty || famous,
      ),

      if (results.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
          child: Text(
            results.length == 1
                ? "1 Batasari guide"
                : "${results.length} Batasari guides",
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: _muted,
            ),
          ),
        ),

        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Column(
            children: [
              for (final d in results)
                DestinationCard(
                  destination: d,
                  onTap: () => _openDestination(d),
                ),
            ],
          ),
        ),
      ],

      // The place's famous sights - "Goa", "Ooty", "Rajasthan".
      Padding(
        key: const ValueKey("famous-search"),
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
        child: FamousSearchResults(
          query: query,
          submitted: _submitted,
          place: exact,
        ),
      ),
    ];
  }

  // ============================================================
  // FEED
  // ============================================================

  List<Widget> _feed() {
    // Lokesh, 9 Oct 2026 - testers found Home crowded. It keeps what
    // Home is for: your trips, trips to join, and four shortcuts.
    // Famous places, travel posts and bikers are in Explore, with the
    // trip guides.
    final noTrips = tripsThisWeek.isEmpty && tripsLater.isEmpty;

    return [
      const PremiumRenewBanner(),
      _yourTrips(),
      if (noTrips) _noTrips(),
      _tripRow(
        title: "This weekend",
        about:
            "Leaving in the next 7 days. Join one - accepted trips "
            "become a squad with a chat and a cost split.",
        trips: tripsThisWeek,
      ),
      _tripRow(
        title: tripsThisWeek.isEmpty ? "Coming up" : "Coming up later",
        about: tripsThisWeek.isEmpty
            ? "The next trips people have posted. Join them and split the "
                  "cost."
            : "Trips further ahead. Join early and plan it together.",
        trips: tripsLater,
      ),
      _quickActions(),
    ];
  }

  /// Nothing to join yet: say so, and offer to post one.
  Widget _noTrips() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Container(
        width: double.infinity,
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
              "No trips coming up yet",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              "Post where you're going - travellers heading the same way "
              "can ask to join and split the cost.",
              style: TextStyle(fontSize: 12.5, height: 1.4, color: _muted),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _postTrip,
              icon: const Icon(Icons.add, size: 18),
              label: const Text("Post a trip"),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _postTrip() async {
    if (!await VerifiedGate.ensureVerified(context) || !mounted) return;

    await _openAndRefresh(
      const CreateCompanionTripScreen(category: "Weekend Trips"),
    );
  }

  // ============================================================
  // TRAVELLING SOON
  // ============================================================

  /// Real people with real posted trips - the section that used to sit
  /// here listed three invented travellers and was removed for it.
  ///
  /// Renders nothing when there are no open trips: an empty "nobody is
  /// travelling" strip on the first screen is a worse first impression
  /// than no strip at all.
  Widget _tripRow({
    required String title,
    required String about,
    required List<CompanionTrip> trips,
  }) {
    if (trips.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),

              TextButton(
                onPressed: () => _openAndRefresh(const OpenTripsScreen()),
                child: const Text("See all"),
              ),
            ],
          ),

          Text(about, style: const TextStyle(fontSize: 12.5, color: _muted)),

          const SizedBox(height: 12),

          // Tall enough for the card's lines at large text: 128 overflowed
          // by 14px, and the date (with Trending) and "3 more can join"
          // now have a line each (9 Oct 2026).
          SizedBox(
            height: 172,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: trips.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final trip = trips[index];

                return HomeTripCard(
                  trip: trip,
                  onTap: () => _openAndRefresh(
                    CompanionTripDetailScreen(tripId: trip.id),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 22),
        ],
      ),
    );
  }

  // ============================================================
  // YOUR TRIPS
  // ============================================================

  /// The trips you're organising and the ones you asked to join - what
  /// testers looked for on Home (Lokesh, 9 Oct 2026). It took the place
  /// of "Your squads": an accepted trip's page opens its squad chat.
  Widget _yourTrips() {
    if (myTrips.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  "Your trips",
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => _openAndRefresh(const MyTripsScreen()),
                child: const Text("See all"),
              ),
            ],
          ),
          SizedBox(
            height: 104,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: myTrips.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final mine = myTrips[index];

                return YourTripCard(
                  mine: mine,
                  onTap: () => _openAndRefresh(
                    CompanionTripDetailScreen(tripId: mine.trip.id),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // QUICK ACTIONS
  // ============================================================

  /// Four, not five plus a card: Plan a trip was a big card of its own,
  /// and Post and Bikers are in Explore now.
  Widget _quickActions() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          _action(
            "Plan a trip",
            Icons.calculate_outlined,
            const Color(0xFFE8EEF9),
            AppTheme.primary,
            () => _openAndRefresh(const PlanTripScreen()),
          ),
          const SizedBox(width: 10),
          _action(
            "Nearby",
            Icons.near_me_outlined,
            const Color(0xFFECFDF5),
            const Color(0xFF059669),
            _openNearby,
          ),
          const SizedBox(width: 10),
          _action(
            "My trips",
            Icons.luggage_outlined,
            const Color(0xFFFEF3C7),
            const Color(0xFFB45309),
            () => _openAndRefresh(const MyTripsScreen()),
          ),
          const SizedBox(width: 10),
          _action(
            "Safety",
            Icons.shield_outlined,
            const Color(0xFFFEE2E2),
            const Color(0xFFDC2626),
            () => _openAndRefresh(const SafetyScreen()),
          ),
        ],
      ),
    );
  }

  Widget _action(
    String label,
    IconData icon,
    Color tint,
    Color fg,
    VoidCallback onTap,
  ) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
                child: Icon(icon, size: 20, color: fg),
              ),
              const SizedBox(height: 7),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One trip in Home's This weekend / Coming up rows: who, where, when,
/// how many more can join, and the rough cost each.
class HomeTripCard extends StatelessWidget {
  const HomeTripCard({super.key, required this.trip, required this.onTap});

  final CompanionTrip trip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final where = (trip.destination == null || trip.destination!.trim().isEmpty)
        ? trip.city
        : trip.destination!;

    final photo = trip.creatorAvatarUrl?.isNotEmpty == true
        ? trip.creatorAvatarUrl
        : null;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 210,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // UserAvatar renders the signed-in user specifically,
                // so it cannot show somebody else - this matches how
                // CompanionTripCard draws a poster's avatar.
                CircleAvatar(
                  radius: 15,
                  backgroundColor: AppTheme.primaryWash,
                  backgroundImage: photo == null ? null : NetworkImage(photo),
                  child: photo == null
                      ? const Icon(
                          Icons.person,
                          color: AppTheme.primary,
                          size: 16,
                        )
                      : null,
                ),

                const SizedBox(width: 8),

                Expanded(
                  child: Text(
                    trip.creatorName ?? "A traveller",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                ),

                if (trip.creatorVerified)
                  const Icon(Icons.verified, size: 15, color: _primary),
              ],
            ),

            const SizedBox(height: 10),

            Text(
              where,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),

            const SizedBox(height: 3),

            // "Sat 10 Oct", not "10/10": beside a count it read as "10 out
            // of 10" (Lokesh, 9 Oct 2026). Trending goes here, so it never
            // cuts the place's name short.
            Row(
              children: [
                Text(
                  _shortDay(trip.tripDate),
                  maxLines: 1,
                  style: const TextStyle(fontSize: 11.5, color: _muted),
                ),
                Flexible(
                  child: TrendingTag(
                    place: trip.trendPlace,
                    padding: const EdgeInsets.only(left: 6),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 2),

            Text(
              trip.canJoin > 0 ? "${trip.canJoin} more can join" : "Full",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: trip.canJoin > 0 ? AppTheme.success : _muted,
              ),
            ),

            const Spacer(),

            if (trip.costPerPerson > 0)
              Text(
                "About ₹${trip.costPerPerson.round()} each",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: _primary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One of your trips in Home's "Your trips": where, when, and your part
/// in it - organising, asked to join, or going.
class YourTripCard extends StatelessWidget {
  const YourTripCard({super.key, required this.mine, required this.onTap});

  final MyTrip mine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final trip = mine.trip;
    final where = trip.destination?.trim().isNotEmpty == true
        ? trip.destination!.trim()
        : trip.city;

    final (label, color, icon) = switch (mine.role) {
      "organising" => (
        "You're organising",
        AppTheme.primary,
        Icons.flag_outlined,
      ),
      "accepted" => (
        "You're going",
        AppTheme.success,
        Icons.check_circle_outline,
      ),
      _ => ("Asked to join", const Color(0xFFB45309), Icons.schedule),
    };

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        width: 220,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: color.withValues(alpha: 0.12),
              child: Icon(icon, color: color, size: 19),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    where,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _shortDay(trip.tripDate),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: _muted),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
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
