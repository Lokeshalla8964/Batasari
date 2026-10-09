import 'package:flutter/material.dart';

import '../../data/destination_data.dart';
import '../../services/companion_trip_service.dart';
import '../../services/post_service.dart';
import '../../models/destination_model.dart';
import '../../models/companion_trip_model.dart';
import '../../models/meme_model.dart';
import '../../models/squad_model.dart';
import '../../services/squad_service.dart';
import '../groups/squad_chat_screen.dart';
import '../../services/auth_service.dart';
import '../../services/nearby_service.dart';
import '../../services/notification_service.dart';
import '../../services/trip_store.dart';
import '../../widgets/destination_card.dart';
import '../../widgets/network_photo.dart';
import '../../widgets/user_avatar.dart';
import '../bikers/bikers_screen.dart';
import '../explore/open_trips_screen.dart';
import '../explore/companion_trip_detail_screen.dart';
import '../explore/destination_details_screen.dart';
import '../memes/meme_feed_screen.dart';
import '../notifications/notifications_screen.dart';
import '../nearby/live_nearby_screen.dart';
import '../profile/my_trip_screen.dart';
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
  List<TravelMeme> posts,
  List<CompanionTrip> weekend,
  List<CompanionTrip> upcoming,
  List<Squad> squads,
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

  final ScrollController _popularScrollController = ScrollController();

  // Which destination card is closest to the front of the strip -
  // drives the dot indicator. Card width (240) + separator gap (12)
  // from _popular() below.
  int _popularDotIndex = 0;

  static const double _popularCardStride = 240 + 12;

  String query = "";

  /// Bumped when the search box is submitted, so famous places are
  /// looked up at once rather than after the typing pause.
  int _submitted = 0;
  String _submittedQuery = "";

  bool loading = true;

  /// Real posts from other travellers, shown in the feed carousel.
  List<TravelMeme> recentPosts = const [];

  /// Open trips leaving this Friday to Sunday, soonest first. It said
  /// "This weekend" over every trip in the next seven days until Lokesh
  /// asked for the weekend on its own (10 Oct 2026). Connecting
  /// travellers is the point of the app, so these sit near the top of
  /// Home rather than only inside a category tab.
  List<CompanionTrip> tripsThisWeekend = const [];

  /// Every other open trip, soonest first - weekdays and far ahead (a
  /// trip posted for next month used to never appear on Home).
  List<CompanionTrip> tripsUpcoming = const [];

  /// Squads the traveller is in whose trip has not happened yet, soonest
  /// first. The first thing on Home when there are any: a trip you are
  /// already going on matters more than any you might join.
  List<Squad> mySquads = const [];

  String get userName => AuthService.displayName;

  @override
  void initState() {
    super.initState();
    _load();
    HomePage.cameBack.addListener(_reload);
    _popularScrollController.addListener(_onPopularScroll);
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
    _popularScrollController
      ..removeListener(_onPopularScroll)
      ..dispose();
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

  // Only calls setState when the active dot actually changes, not on
  // every scroll pixel - at most one rebuild per card crossed.
  void _onPopularScroll() {
    final index = (_popularScrollController.offset / _popularCardStride)
        .round()
        .clamp(0, destinations.length - 1);

    if (index != _popularDotIndex) {
      setState(() => _popularDotIndex = index);
    }
  }

  /// Everything Home lists, asked for at the same time. One after
  /// another, they used to keep Home on its spinner for the sum of them.
  static Future<_HomeLists> _fetch() async {
    final weekend = CompanionTripService.weekend();

    bool inWeekend(CompanionTrip t) =>
        !t.tripDate.isBefore(weekend.from) &&
        t.tripDate.isBefore(weekend.before);

    try {
      final (_, _, posts, thisWeekend, all, squads) = await (
        TripStore.load(),
        NotificationService.load(),
        // Real community posts, replacing the hardcoded stock-photo
        // carousel this section used to show.
        PostService.feed(limit: 8),
        CompanionTripService.browse(
          from: weekend.from,
          before: weekend.before,
          limit: 8,
        ),
        CompanionTripService.browse(limit: 30),
        SquadService.mySquads(),
      ).wait;

      return (
        posts: posts,
        weekend: thisWeekend,
        upcoming: all.where((t) => !inWeekend(t)).take(8).toList(),
        squads: squads,
      );
    } catch (_) {
      // Each list copes with its own failures; this is a last guard so
      // Home never stays on its spinner.
      return (
        posts: const <TravelMeme>[],
        weekend: const <CompanionTrip>[],
        upcoming: const <CompanionTrip>[],
        squads: const <Squad>[],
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

    final activeSquads =
        lists.squads.where((s) => !s.isDirect && !s.isFinished).toList()
          ..sort((a, b) {
            final ad = a.startDate;
            final bd = b.startDate;

            if (ad == null && bd == null) return 0;
            if (ad == null) return 1;
            if (bd == null) return -1;

            return ad.compareTo(bd);
          });

    setState(() {
      tripsThisWeekend = lists.weekend;
      tripsUpcoming = lists.upcoming;
      mySquads = activeSquads.take(6).toList();
      recentPosts = lists.posts;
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
        // covers the last row.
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
    // The loop the app is built around, in order: the trips you are
    // already on, the ones people are leaving on this week, then
    // everything else. Quick actions used to come first, which put a
    // row of tools above the people - the reason anyone opens this.
    return [
      const PremiumRenewBanner(),
      _yourSquads(),
      _tripRow(
        title: "This weekend",
        about:
            "Leaving Friday to Sunday. Join one - accepted trips become a "
            "squad with a chat and a cost split.",
        trips: tripsThisWeekend,
      ),
      _tripRow(
        title: "Upcoming trips",
        about: tripsThisWeekend.isEmpty
            ? "Trips people have posted, soonest first. Join one and split "
                  "the cost."
            : "More trips people have posted, soonest first.",
        trips: tripsUpcoming,
      ),
      _quickActions(),
      _planTripCard(),
      // Wherever the traveller is - this used to be a list of trips
      // counted from Hyderabad, for everyone.
      const FamousPlacesNearYou(padding: EdgeInsets.only(top: 14)),
      _memeCard(),
      _guides(),
      // The "Going alone?" section used to list three invented
      // travellers from a hardcoded file, presented as real people
      // heading the same way. There is no real traveller directory
      // behind it, so it is gone rather than faked.
    ];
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
  // YOUR SQUADS
  // ============================================================

  Widget _yourSquads() {
    if (mySquads.isEmpty) {
      return const SizedBox.shrink();
    }

    const months = [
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

    String? when(Squad s) {
      final d = s.startDate;

      if (d == null) return null;

      final today = DateTime.now();
      final days = DateTime(
        d.year,
        d.month,
        d.day,
      ).difference(DateTime(today.year, today.month, today.day)).inDays;

      if (days == 0) return "Today";
      if (days == 1) return "Tomorrow";
      if (days > 1 && days < 7) return "In $days days";

      return "${d.day} ${months[d.month - 1]}";
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Your squads",
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),

          const SizedBox(height: 10),

          SizedBox(
            height: 78,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: mySquads.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final squad = mySquads[index];
                final label = when(squad);

                return InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () async {
                    await SquadChatScreen.open(context, squad);

                    if (mounted) _load();
                  },
                  child: Container(
                    width: 200,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.primary,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        const CircleAvatar(
                          radius: 18,
                          backgroundColor: Colors.white24,
                          child: Icon(
                            Icons.groups,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                squad.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                label ?? (squad.destination ?? "Open chat"),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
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
  // PLAN A TRIP
  // ============================================================

  /// Its own card rather than a sixth quick action: the row is full,
  /// and "what will this trip cost?" is the question people come with
  /// before they go anywhere.
  Widget _planTripCard() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppTheme.primary, AppTheme.primarySoft],
          ),
          boxShadow: [
            BoxShadow(
              color: AppTheme.primary.withValues(alpha: 0.22),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _openAndRefresh(const PlanTripScreen()),
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              children: [
                Positioned(
                  right: -18,
                  top: -14,
                  child: Icon(
                    Icons.travel_explore,
                    size: 120,
                    color: Colors.white.withValues(alpha: 0.07),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.calculate_outlined,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 13),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  "Plan a trip",
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                                SizedBox(height: 3),
                                Text(
                                  "What will it cost? Travel, stay and food - "
                                  "per person, in seconds.",
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.35,
                                    color: Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right, color: Colors.white),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // QUICK ACTIONS
  // ============================================================

  Widget _quickActions() {
    return HomeShortcuts(
      shortcuts: [
        (
          label: "Safety",
          icon: Icons.shield_outlined,
          tint: const Color(0xFFFEE2E2),
          fg: const Color(0xFFDC2626),
          onTap: () => _openAndRefresh(const SafetyScreen()),
        ),
        (
          label: "Nearby",
          icon: Icons.near_me_outlined,
          tint: const Color(0xFFECFDF5),
          fg: const Color(0xFF059669),
          onTap: _openNearby,
        ),
        // Opens Travel Humour, which now has a "+" for creating a real
        // post as well as the curated feed.
        (
          label: "Post",
          icon: Icons.auto_awesome_outlined,
          tint: const Color(0xFFFDF2F8),
          fg: const Color(0xFFBE185D),
          onTap: () => _openAndRefresh(const MemeFeedScreen()),
        ),
        (
          label: "My trips",
          icon: Icons.luggage_outlined,
          tint: const Color(0xFFFEF3C7),
          fg: const Color(0xFFB45309),
          onTap: () => _openAndRefresh(const MyTripsScreen()),
        ),
        // Rides, clubs and rentals in one place - see bikers_screen.dart.
        (
          label: "Bikers",
          icon: Icons.two_wheeler_outlined,
          tint: const Color(0xFFEEF2FF),
          fg: const Color(0xFF4F46E5),
          onTap: () => _openAndRefresh(const BikersScreen()),
        ),
      ],
    );
  }

  // ============================================================
  // YOUR TRIPS
  // ============================================================

  // ============================================================
  // MEME — floats in the feed, never a menu item
  // ============================================================

  Widget _memeCard() {
    if (recentPosts.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
      child: SizedBox(
        height: 268,
        child: PageView.builder(
          controller: PageController(viewportFraction: 0.98),
          itemCount: recentPosts.length,
          itemBuilder: (context, index) => _meme(recentPosts[index]),
        ),
      ),
    );
  }

  Widget _meme(TravelMeme meme) {
    return InkWell(
      onTap: () => _openAndRefresh(const MemeFeedScreen()),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.grey.shade200),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            NetworkPhoto(
              url: meme.imageUrl,
              height: 268,
              width: double.infinity,
              radius: 0,
              fallbackIcon: Icons.sentiment_very_satisfied,
            ),

            Positioned(
              top: 11,
              left: 11,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.62),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  meme.category,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),

            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 34, 14, 13),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0),
                      Colors.black.withValues(alpha: 0.78),
                    ],
                  ),
                ),
                child: Text(
                  meme.caption,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    height: 1.42,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // TRIP GUIDES
  // ============================================================

  /// The guides, nearest the traveller first once their location is
  /// known. Rebuilt when it arrives.
  Widget _guides() {
    return ValueListenableBuilder(
      valueListenable: UserLocation.position,
      builder: (context, _, _) => _guidesRow(),
    );
  }

  Widget _guidesRow() {
    // Nearest first. This used to sort by a star rating that was an
    // editorial number shown as though travellers had given it.
    final popular = [...destinations]
      ..sort((a, b) => (a.tripKm ?? 9999).compareTo(b.tripKm ?? 9999));

    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Batasari trip guides",
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
                SizedBox(height: 3),
                // Gulbarga is in Karnataka, so not "Telangana & Andhra
                // Pradesh" alone.
                Text(
                  "Day-by-day guides: Telangana, Andhra Pradesh and nearby.",
                  style: TextStyle(fontSize: 11.5, color: _muted),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          SizedBox(
            height: 232,
            child: ListView.separated(
              controller: _popularScrollController,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: popular.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final d = popular[index];

                return DestinationCard(
                  destination: d,
                  compact: true,
                  onTap: () => _openDestination(d),
                );
              },
            ),
          ),

          if (popular.length > 1) ...[
            const SizedBox(height: 10),

            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(popular.length, (i) {
                final active = i == _popularDotIndex;

                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: active ? _primary : _primary.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(3),
                  ),
                );
              }),
            ),
          ],
        ],
      ),
    );
  }
}

/// One trip in Home's This weekend / Upcoming trips rows: who, where, when,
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

/// One of Home's shortcuts.
typedef HomeShortcut = ({
  String label,
  IconData icon,
  Color tint,
  Color fg,
  VoidCallback onTap,
});

/// Home's shortcuts. On a wide screen - the website - boxed tiles side by
/// side, as before. On a phone, five boxes squeezed into its width looked
/// cramped ("My trips" broke over two lines), so they sit evenly spaced
/// in one panel, with bigger icons and one-line labels (Lokesh, 10 Oct
/// 2026: spacious, neat and clean).
class HomeShortcuts extends StatelessWidget {
  const HomeShortcuts({super.key, required this.shortcuts});

  final List<HomeShortcut> shortcuts;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) =>
          constraints.maxWidth >= 600 ? _tiles() : _panel(),
    );
  }

  Widget _tiles() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          for (var i = 0; i < shortcuts.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(child: _tile(shortcuts[i])),
          ],
        ],
      ),
    );
  }

  Widget _tile(HomeShortcut s) {
    return InkWell(
      onTap: s.onTap,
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
              decoration: BoxDecoration(color: s.tint, shape: BoxShape.circle),
              child: Icon(s.icon, size: 20, color: s.fg),
            ),
            const SizedBox(height: 7),
            Text(
              s.label,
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
    );
  }

  Widget _panel() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Row(
          children: [
            for (final s in shortcuts)
              Expanded(
                child: InkWell(
                  onTap: s.onTap,
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: s.tint,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(s.icon, size: 23, color: s.fg),
                        ),
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          // One line always: shrinks a little at large
                          // text instead of breaking.
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              s.label,
                              maxLines: 1,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _ink,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
