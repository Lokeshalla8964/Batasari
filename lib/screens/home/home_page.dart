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
import '../../widgets/buddy/buddy_spot.dart';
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
import '../../theme/look.dart';
import '../../theme/place_colours.dart';
import '../../widgets/premium_renew_banner.dart';
import '../../data/india_places.dart';
import '../../widgets/place_discovery.dart';
import '../../widgets/trending_tag.dart';
import '../../widgets/famous_places.dart';
import '../../services/user_location.dart';
import '../../widgets/verify_banner.dart';
import '../../widgets/look_widgets.dart';
import '../../widgets/place_image.dart';
import '../../widgets/today_plans.dart';
import '../memes/post_screen.dart';

/// What Home lists, fetched together.
typedef _HomeLists = ({
  List<TravelMeme> posts,
  List<CompanionTrip> weekend,
  List<CompanionTrip> upcoming,
  List<Squad> squads,
});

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
  void _reload() {
    _load();
    TodayPlans.reload.value++;
  }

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

    // Fun and Town take seconds the first time for a city: fetched now,
    // Plan a day out's places are there when it opens.
    NearbyService.prefetch(
      lat: here.lat,
      lng: here.lng,
      categories: const ["sights", "fun", "town", "food"],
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
      return "Good morning,";
    } else if (hour < 17) {
      return "Good afternoon,";
    } else {
      return "Good evening,";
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
      color: context.look.canvas,
      child: ListView(
        // Room at the end for Laddu, so it never covers the last
        // row.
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
    final l = context.look;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.of(context).padding.top + 16,
        20,
        4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      getGreeting(),
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        color: l.soft,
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: LookText.heading(34, color: l.ink, height: 1.05),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 10),

              // ------------------------------------------------
              // BELL
              // ------------------------------------------------
              Semantics(
                button: true,
                label: unread > 0
                    ? "Notifications, $unread new"
                    : "Notifications",
                child: InkWell(
                  onTap: () => _openAndRefresh(const NotificationsScreen()),
                  customBorder: const CircleBorder(),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: l.surface,
                          shape: BoxShape.circle,
                          boxShadow: l.isDark ? null : l.shadow,
                          border: l.isDark ? Border.all(color: l.rule) : null,
                        ),
                        child: Icon(
                          Icons.notifications_none_rounded,
                          size: 22,
                          color: l.ink,
                        ),
                      ),

                      if (unread > 0)
                        Positioned(
                          top: -3,
                          right: -3,
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 19),
                            height: 19,
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: l.accent,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: l.canvas, width: 2),
                            ),
                            child: Text(
                              "$unread",
                              // The badge is 19 high: the count grows with
                              // the phone's font only up to 120%.
                              textScaler: MediaQuery.textScalerOf(
                                context,
                              ).clamp(maxScaleFactor: 1.2),
                              style: TextStyle(
                                color: l.onAccent,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 10),

              // ------------------------------------------------
              // AVATAR
              // ------------------------------------------------
              InkWell(
                onTap: () => _openAndRefresh(const ProfileScreen()),
                customBorder: const CircleBorder(),
                // Shows the user's real photo once they set one, and
                // falls back to their initials until then.
                child: const UserAvatar(radius: 22),
              ),
            ],
          ),

          const SizedBox(height: 18),

          // --------------------------------------------------
          // SEARCH — a real controller, not decoration
          // --------------------------------------------------
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              boxShadow: l.isDark ? null : l.shadow,
            ),
            child: TextField(
              controller: searchController,
              textInputAction: TextInputAction.search,
              onChanged: (value) => setState(() => query = value),
              onSubmitted: (value) => setState(() {
                _submittedQuery = value.trim();
                _submitted++;
              }),
              style: TextStyle(fontSize: 15.5, color: l.ink),
              decoration: InputDecoration(
                hintText: "Search places, activities or budget",
                hintStyle: TextStyle(fontSize: 15.5, color: l.soft),
                prefixIcon: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(Icons.search_rounded, size: 22, color: l.ink),
                ),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        color: l.soft,
                        onPressed: () {
                          searchController.clear();
                          setState(() => query = "");
                        },
                      ),
                filled: true,
                fillColor: l.isDark ? l.raised : l.surface,
                contentPadding: const EdgeInsets.symmetric(vertical: 17),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: l.isDark
                      ? BorderSide(color: l.rule)
                      : BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: l.isDark
                      ? BorderSide(color: l.rule)
                      : BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(color: l.navy, width: 1.5),
                ),
              ),
            ),
          ),

          const VerifyBanner(margin: EdgeInsets.only(top: 14)),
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

    // A guide's temples and sights by their own names (4 Dec 2026).
    final sights = searchGuidePlaces(query);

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
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
        otherResults: results.isNotEmpty || famous,
        guidePlaces: [
          for (final (d, p) in sights)
            (
              name: p.name,
              subtitle: "${p.type} · in the ${d.name} guide",
              icon: p.icon,
              onTap: () => _openDestination(d),
            ),
        ],
      ),

      if (results.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
          child: CapsLabel(
            results.length == 1
                ? "1 Batasari guide"
                : "${results.length} Batasari guides",
          ),
        ),

        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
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
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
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
      // On the day of a plan: its stops as tick boxes (supabase/v13).
      const TodayPlans(),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LookSection(
          title: title,
          hint: about,
          action: "See all",
          onAction: () => _openAndRefresh(const OpenTripsScreen()),
        ),

        const SizedBox(height: 14),

        // Tall enough for the card's lines at large text (130%): the
        // photo, the place, the day, the cost and who's organising.
        SizedBox(
          height: HomeTripCard.heightFor(context),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            clipBehavior: Clip.none,
            itemCount: trips.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final trip = trips[index];

              return HomeTripCard(
                trip: trip,
                mine: trip.creatorId == AuthService.user?.id,
                onTap: () =>
                    _openAndRefresh(CompanionTripDetailScreen(tripId: trip.id)),
              );
            },
          ),
        ),

        const SizedBox(height: 8),
      ],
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const LookSection(title: "Your squads"),

        const SizedBox(height: 14),

        SizedBox(
          height: 132,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: mySquads.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final squad = mySquads[index];
              final label = when(squad);
              final place = squad.destination ?? squad.name;

              return _SquadCard(
                squad: squad,
                place: place,
                label: label,
                onTap: () async {
                  await SquadChatScreen.open(context, squad);

                  if (mounted) _load();
                },
              );
            },
          ),
        ),

        const SizedBox(height: 8),
      ],
    );
  }

  // ============================================================
  // PLAN A TRIP
  // ============================================================

  /// Its own card rather than a sixth quick action: the row is full,
  /// and "what will this trip cost?" is the question people come with
  /// before they go anywhere.
  Widget _planTripCard() {
    // Saffron, as in the look's sample: a warm card that isn't a place.
    const saffron = Color(0xFFC86A1E);

    // A narrow phone or big text: a smaller photo leaves the words room.
    // The "Plan a trip" pill ran 16 pixels past the card on a 320-wide
    // phone at 130% text (every_screen_layout_test, 14 Nov 2026).
    final roomy =
        MediaQuery.sizeOf(context).width >= 360 &&
        MediaQuery.textScalerOf(context).scale(14) <= 16;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
      // Laddu hides behind this card now and then, and pops out to ask.
      child: BuddySpot(
        line: "Plan a trip with me?",
        child: Material(
          color: saffron,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _openAndRefresh(const PlanTripScreen()),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "What will it cost?",
                          style: LookText.heading(
                            25,
                            color: Colors.white,
                          ).copyWith(fontStyle: FontStyle.italic),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "Plan a trip: travel, stay and food, per person - "
                          "in seconds.",
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.45,
                            color: Colors.white.withValues(alpha: 0.93),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Container(
                          // Grows with big text instead of cutting it.
                          constraints: const BoxConstraints(minHeight: 38),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  "Plan a trip",
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF0E1726),
                                  ),
                                ),
                              ),
                              SizedBox(width: 6),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 17,
                                color: Color(0xFF0E1726),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  PlaceImage(
                    place: "Ananthagiri Hills",
                    width: roomy ? 100 : 72,
                    height: roomy ? 124 : 96,
                    radius: 18,
                    credit: false,
                  ),
                ],
              ),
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
          icon: Icons.verified_user_rounded,
          tint: const Color(0xFF1F7A55),
          fg: Colors.white,
          onTap: () => _openAndRefresh(const SafetyScreen()),
        ),
        (
          label: "Nearby",
          icon: Icons.near_me_rounded,
          tint: const Color(0xFFC4552F),
          fg: Colors.white,
          onTap: _openNearby,
        ),
        // Opens Travel Humour, which now has a "+" for creating a real
        // post as well as the curated feed.
        (
          label: "Post",
          icon: Icons.auto_awesome_rounded,
          tint: const Color(0xFFD99327),
          fg: Colors.white,
          onTap: () => _openAndRefresh(const MemeFeedScreen()),
        ),
        (
          label: "My trips",
          icon: Icons.luggage_rounded,
          tint: const Color(0xFFB03A6A),
          fg: Colors.white,
          onTap: () => _openAndRefresh(const MyTripsScreen()),
        ),
        // Rides, clubs and garages in one place - see bikers_screen.dart.
        (
          label: "Bikers",
          icon: Icons.two_wheeler_rounded,
          tint: const Color(0xFF1D3F86),
          fg: Colors.white,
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
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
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
      // On its own, like Instagram (Lokesh, 22 Oct 2026).
      onTap: () => _openAndRefresh(PostScreen(post: meme)),
      borderRadius: BorderRadius.circular(24),
      child: Container(
        decoration: BoxDecoration(
          color: context.look.surface,
          borderRadius: BorderRadius.circular(24),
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
              top: 12,
              left: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  meme.category.toUpperCase(),
                  style: LookText.caps(color: Colors.white, size: 10.5),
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
                // A short preview so the photo stays visible; the full
                // caption is on the post itself (tap the card).
                child: Text(
                  meme.caption,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: LookText.heading(
                    18,
                    color: Colors.white,
                    height: 1.25,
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

    final l = context.look;

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Gulbarga is in Karnataka, so not "Telangana & Andhra Pradesh"
          // alone.
          const LookSection(
            title: "Batasari trip guides",
            hint: "Day-by-day guides: Telangana, Andhra Pradesh and nearby.",
          ),

          const SizedBox(height: 14),

          SizedBox(
            height: 232,
            child: ListView.separated(
              controller: _popularScrollController,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: popular.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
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
            const SizedBox(height: 12),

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
                    color: active ? l.navy : l.navy.withValues(alpha: 0.2),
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

/// One trip in Home's This weekend / Upcoming trips rows: a photo of the
/// place over its deep colour, the place, when, the rough cost each, who
/// is organising and how many more can join.
class HomeTripCard extends StatelessWidget {
  const HomeTripCard({
    super.key,
    required this.trip,
    required this.onTap,
    this.mine = false,
  });

  /// The row's height: the photo, and the lines under it at the
  /// phone's text size (272 at 100%, 294 at 130%).
  static double heightFor(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
    return 200 + 72 * scale;
  }

  final CompanionTrip trip;
  final VoidCallback onTap;

  /// The person looking posted it.
  final bool mine;

  @override
  Widget build(BuildContext context) {
    // Your own trip: what each pays now. Someone else's: what each would
    // pay with you in.
    final cost = mine ? trip.costPerPerson : trip.costIfYouJoin;

    // A day out is in its city, under its own name - not "Chutneys", its
    // first stop (found checking every screen, 21 Oct 2026).
    final where =
        trip.isCityPlan ||
            trip.destination == null ||
            trip.destination!.trim().isEmpty
        ? trip.city
        : trip.destination!;
    final title = trip.isCityPlan ? trip.headline : where;

    final photo = trip.creatorAvatarUrl?.isNotEmpty == true
        ? trip.creatorAvatarUrl
        : null;

    final colour = placeColour(PlaceImage.guideFor(where)?.name ?? where);
    final name = trip.creatorName ?? "A traveller";

    return SizedBox(
      width: 262,
      child: Material(
        color: colour,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        elevation: 0,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PlaceImage(place: where, height: 132),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: LookText.heading(21, color: Colors.white),
                      ),

                      const SizedBox(height: 4),

                      // "Sat 10 Oct", not "10/10": beside a count it read as
                      // "10 out of 10" (Lokesh, 9 Oct 2026). Trending goes
                      // here, so it never cuts the place's name short.
                      Row(
                        children: [
                          Text(
                            _shortDay(trip.tripDate),
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: Colors.white.withValues(alpha: 0.88),
                            ),
                          ),
                          Flexible(
                            child: TrendingTag(
                              place: trip.trendPlace,
                              padding: const EdgeInsets.only(left: 6),
                            ),
                          ),
                        ],
                      ),

                      if (cost > 0) ...[
                        const SizedBox(height: 2),
                        Text(
                          "About ₹${cost.round()} each",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ],

                      const Spacer(),

                      Row(
                        children: [
                          // UserAvatar renders the signed-in user
                          // specifically, so it cannot show somebody else -
                          // this matches how CompanionTripCard draws a
                          // poster's avatar.
                          CircleAvatar(
                            radius: 13,
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.25,
                            ),
                            backgroundImage: photo == null
                                ? null
                                : sizedNetworkImage(context, photo, 26),
                            child: photo == null
                                ? Text(
                                    name.characters.first.toUpperCase(),
                                    style: LookText.heading(
                                      13,
                                      color: Colors.white,
                                    ),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 7),
                          // The name and the pill share what's left; at
                          // large text the pill shrinks a little rather
                          // than spill over.
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                if (trip.creatorVerified) ...[
                                  const SizedBox(width: 3),
                                  const Icon(
                                    Icons.verified,
                                    size: 15,
                                    color: Colors.white,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: GlassPill(
                                trip.canJoin > 0
                                    ? "${trip.canJoin} more can join"
                                    : "Full",
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A squad you're in, on Home: its place's photo over the place's deep
/// colour, when it leaves, and its name.
class _SquadCard extends StatelessWidget {
  const _SquadCard({
    required this.squad,
    required this.place,
    required this.label,
    required this.onTap,
  });

  final Squad squad;
  final String place;
  final String? label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colour = placeColour(PlaceImage.guideFor(place)?.name ?? place);

    return SizedBox(
      width: 320,
      child: Material(
        color: colour,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              // The photo fades into the colour from the left.
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: 190,
                child: ShaderMask(
                  shaderCallback: (rect) => const LinearGradient(
                    colors: [Colors.transparent, Colors.black],
                    stops: [0, 0.5],
                  ).createShader(rect),
                  blendMode: BlendMode.dstIn,
                  child: PlaceImage(place: place),
                ),
              ),
              // 14 round and 6 under the pill: a name on two lines with
              // its place under it fits the 132 the row gives (18 and 9
              // overflowed by 11 px - found checking every screen,
              // 22 Oct 2026).
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                child: SizedBox(
                  width: 200,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      GlassPill(label ?? "Open chat"),
                      const SizedBox(height: 6),
                      Text(
                        squad.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: LookText.heading(
                          21,
                          color: Colors.white,
                          height: 1.12,
                        ),
                      ),
                      if ((squad.destination ?? "").trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          squad.destination!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: Colors.white.withValues(alpha: 0.88),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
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
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
      child: Row(
        children: [
          for (var i = 0; i < shortcuts.length; i++) ...[
            if (i > 0) const SizedBox(width: 14),
            Expanded(
              child: Builder(
                builder: (context) => _tile(context, shortcuts[i]),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, HomeShortcut s) {
    final l = context.look;

    return InkWell(
      onTap: s.onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 14),
        decoration: l.card(),
        child: Column(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: s.tint,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(s.icon, size: 25, color: s.fg),
            ),
            const SizedBox(height: 9),
            Text(
              s.label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: l.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A phone: five coloured squares on the page, a label under each.
  Widget _panel() {
    return Builder(
      builder: (context) {
        final l = context.look;

        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 26, 12, 0),
          child: Row(
            children: [
              for (final s in shortcuts)
                Expanded(
                  child: InkWell(
                    onTap: s.onTap,
                    borderRadius: BorderRadius.circular(18),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: s.tint,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Icon(s.icon, size: 26, color: s.fg),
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
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: l.ink,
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
        );
      },
    );
  }
}
