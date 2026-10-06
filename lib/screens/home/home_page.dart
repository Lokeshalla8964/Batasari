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
import '../chat/connect_screen.dart';
import '../explore/companion_trip_detail_screen.dart';
import '../explore/destination_details_screen.dart';
import '../memes/meme_feed_screen.dart';
import '../notifications/notifications_screen.dart';
import '../nearby/live_nearby_screen.dart';
import '../profile/my_trip_screen.dart';
import '../planner/plan_trip_screen.dart';
import '../safety/safety_screen.dart';
import '../profile/profile_screen.dart';
import '../../widgets/glass/glass.dart';
import '../../widgets/premium_renew_banner.dart';
import '../../data/india_places.dart';
import '../../widgets/place_discovery.dart';
import '../../widgets/famous_places.dart';
import '../../services/user_location.dart';
import '../../widgets/verify_banner.dart';

class HomePage extends StatefulWidget {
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

  /// Open companion trips, soonest first. Connecting travellers is the
  /// point of the app, so these sit near the top of Home rather than
  /// only inside a category tab.
  List<CompanionTrip> companionTrips = const [];

  /// True when [companionTrips] are all within the next seven days -
  /// the strip is titled "This weekend" then, and "Coming up" when the
  /// nearest open trips are further out.
  bool companionsThisWeek = false;

  /// Squads the traveller is in whose trip has not happened yet, soonest
  /// first. The first thing on Home when there are any: a trip you are
  /// already going on matters more than any you might join.
  List<Squad> mySquads = const [];

  String get userName => AuthService.displayName;

  /// The Glass colours for light or dark - these replaced four fixed
  /// light-only constants.
  GlassColors get _g => context.glass;

  @override
  void initState() {
    super.initState();
    _load();
    _popularScrollController.addListener(_onPopularScroll);
    UserLocation.position.addListener(_prefetchNearby);
    _prefetchNearby();
  }

  @override
  void dispose() {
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

  Future<void> _load() async {
    await TripStore.load();
    await NotificationService.load();

    // Real community posts, replacing the hardcoded stock-photo
    // carousel this section used to show.
    final posts = await PostService.feed(limit: 8);

    final companions = await CompanionTripService.browse(limit: 30);
    final squads = await SquadService.mySquads();

    if (!mounted) {
      return;
    }

    final today = DateTime.now();
    final startOfToday = DateTime(today.year, today.month, today.day);
    final weekOut = startOfToday.add(const Duration(days: 8));

    final upcoming = companions
        .where((t) => !t.tripDate.isBefore(startOfToday))
        .toList();

    final thisWeek = upcoming
        .where((t) => t.tripDate.isBefore(weekOut))
        .toList();

    final activeSquads =
        squads.where((s) => !s.isDirect && !s.isFinished).toList()
          ..sort((a, b) {
            final ad = a.startDate;
            final bd = b.startDate;

            if (ad == null && bd == null) return 0;
            if (ad == null) return 1;
            if (bd == null) return -1;

            return ad.compareTo(bd);
          });

    setState(() {
      companionsThisWeek = thisWeek.isNotEmpty;
      companionTrips = (thisWeek.isNotEmpty ? thisWeek : upcoming)
          .take(8)
          .toList();
      mySquads = activeSquads.take(6).toList();
      recentPosts = posts;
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

    // Trips and unread counts can both change while away.
    setState(() {});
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

    final sections = searching ? _searchResults() : _feed();

    return ListView(
      padding: EdgeInsets.only(
        bottom: 28 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Rise(child: _header()),

        for (var i = 0; i < sections.length; i++)
          Rise(index: i + 1, child: sections[i]),
      ],
    );
  }

  // ============================================================
  // HEADER
  // ============================================================

  Widget _header() {
    final unread = NotificationService.unreadCount;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.of(context).padding.top + 14,
        20,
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
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _g.ink2,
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
                        style: GlassTheme.heading(26, color: _g.ink),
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
                          color: _g.glass,
                          shape: BoxShape.circle,
                          border: Border.all(color: _g.glassLine),
                        ),
                        child: Icon(
                          Icons.notifications_none,
                          size: 20,
                          color: _g.ink,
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
                              color: _g.danger,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: _g.groundSolid,
                                width: 2,
                              ),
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
                    border: Border.all(color: _g.glassLine, width: 1.5),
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
            style: TextStyle(fontSize: 14.5, color: _g.ink),
            decoration: InputDecoration(
              hintText: "Search places, activities or budget…",
              hintStyle: TextStyle(fontSize: 14, color: _g.ink3),
              prefixIcon: Icon(Icons.search, size: 21, color: _g.ink3),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      color: _g.ink2,
                      onPressed: () {
                        searchController.clear();
                        setState(() => query = "");
                      },
                    ),
              filled: true,
              fillColor: _g.glass,
              isDense: false,
              contentPadding: const EdgeInsets.symmetric(vertical: 19),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide: BorderSide(color: _g.glassLine),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide: BorderSide(color: _g.glassLine),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide: BorderSide(color: _g.sky, width: 1.5),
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
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: _g.ink2,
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
      _companions(),
      const TrendingPlacesRow(padding: EdgeInsets.fromLTRB(16, 22, 16, 0)),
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
  Widget _companions() {
    if (companionTrips.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  companionsThisWeek ? "This weekend" : "Coming up",
                  style: GlassTheme.heading(21, color: _g.ink),
                ),
              ),

              TextButton(
                onPressed: () => _openAndRefresh(const ConnectScreen()),
                child: const Text("See all"),
              ),
            ],
          ),

          Text(
            companionsThisWeek
                ? "Leaving in the next 7 days. Join one - accepted trips "
                      "become a squad with a chat and a cost split."
                : "The next trips people have posted. Join them and "
                      "split the cost.",
            style: TextStyle(fontSize: 12.5, color: _g.ink2),
          ),

          const SizedBox(height: 12),

          // 168 for the card (it overflowed at 128, and Glass's title
          // and price pill are a little taller), plus room above and
          // below so the cards' shadows aren't clipped into hard lines.
          SizedBox(
            height: 168 + 28,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: const EdgeInsets.only(top: 6, bottom: 22),
              itemCount: companionTrips.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                return _companionCard(companionTrips[index]);
              },
            ),
          ),

          const SizedBox(height: 4),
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
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("Your squads", style: GlassTheme.heading(21, color: _g.ink)),

          const SizedBox(height: 4),

          SizedBox(
            height: 78 + 28,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: const EdgeInsets.only(top: 6, bottom: 22),
              itemCount: mySquads.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final squad = mySquads[index];
                final label = when(squad);

                return PressScale(
                  child: GlassCard(
                    radius: 22,
                    soft: true,
                    onTap: () async {
                      await SquadChatScreen.open(context, squad);

                      if (mounted) _load();
                    },
                    child: Container(
                      width: 200,
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              gradient: _g.navyGlass,
                              shape: BoxShape.circle,
                              border: Border.all(color: _g.navyBorder),
                            ),
                            child: Icon(
                              Icons.groups,
                              color: _g.navyInk,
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
                                  style: TextStyle(
                                    color: _g.ink,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  label ?? (squad.destination ?? "Open chat"),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: _g.ink2,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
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

  Widget _companionCard(CompanionTrip trip) {
    final where = (trip.destination == null || trip.destination!.trim().isEmpty)
        ? trip.city
        : trip.destination!;

    final spotsLeft = trip.spotsTotal - trip.spotsFilled;

    return PressScale(
      child: GlassCard(
        radius: 22,
        soft: true,
        onTap: () =>
            _openAndRefresh(CompanionTripDetailScreen(tripId: trip.id)),
        child: Container(
          width: 210,
          padding: const EdgeInsets.all(14),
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
                    backgroundColor: _g.chip,
                    backgroundImage:
                        (trip.creatorAvatarUrl?.isNotEmpty ?? false)
                        ? NetworkImage(trip.creatorAvatarUrl!)
                        : null,
                    child: (trip.creatorAvatarUrl?.isNotEmpty ?? false)
                        ? null
                        : Icon(Icons.person, color: _g.sky, size: 16),
                  ),

                  const SizedBox(width: 8),

                  Expanded(
                    child: Text(
                      trip.creatorName ?? "A traveller",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _g.ink,
                      ),
                    ),
                  ),

                  if (trip.creatorVerified)
                    Icon(Icons.verified, size: 15, color: _g.sky),
                ],
              ),

              const SizedBox(height: 10),

              Text(
                where,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GlassTheme.heading(17, color: _g.ink),
              ),

              const SizedBox(height: 3),

              Text(
                "${trip.tripDate.day}/${trip.tripDate.month} · "
                "${spotsLeft > 0 ? "$spotsLeft left" : "full"}",
                style: TextStyle(fontSize: 11.5, color: _g.ink2),
              ),

              const Spacer(),

              if (trip.costPerPerson > 0)
                GlassPill(
                  fill: _g.successWash,
                  borderColor: _g.success.withValues(alpha: 0.28),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  child: Text(
                    "About ₹${trip.costPerPerson.round()} each",
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: _g.success,
                    ),
                  ),
                ),
            ],
          ),
        ),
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
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: PressScale(
        child: GlassSurface(
          radius: 24,
          gradient: _g.planGlass,
          borderColor: const Color.fromRGBO(170, 198, 255, 0.45),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _openAndRefresh(const PlanTripScreen()),
              borderRadius: BorderRadius.circular(24),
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
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Plan a trip",
                                    style: GlassTheme.heading(
                                      19,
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
                            Icon(Icons.chevron_right, color: _g.gold),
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
      ),
    );
  }

  // ============================================================
  // QUICK ACTIONS
  // ============================================================

  Widget _quickActions() {
    // Green Safety, blue Nearby, pink Post, navy My trips, gold Bikers.
    final pink = _g.isDark ? const Color(0xFFF472B6) : const Color(0xFFDB2777);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Row(
        children: [
          _action(
            "Safety",
            Icons.shield_outlined,
            _g.success.withValues(alpha: 0.16),
            _g.success,
            () => _openAndRefresh(const SafetyScreen()),
          ),
          const SizedBox(width: 10),
          _action(
            "Nearby",
            Icons.near_me_outlined,
            _g.sky.withValues(alpha: 0.16),
            _g.sky,
            _openNearby,
          ),
          const SizedBox(width: 10),
          _action(
            // Opens Travel Humour, which now has a "+" for creating a
            // real post as well as the curated feed.
            "Post",
            Icons.auto_awesome_outlined,
            pink.withValues(alpha: 0.16),
            pink,
            () => _openAndRefresh(const MemeFeedScreen()),
          ),
          const SizedBox(width: 10),
          _action(
            "My trips",
            Icons.luggage_outlined,
            _g.brand.withValues(alpha: _g.isDark ? 0.18 : 0.12),
            _g.brand,
            () => _openAndRefresh(const MyTripsScreen()),
          ),
          const SizedBox(width: 10),
          _action(
            // Rides, clubs and rentals in one place - see
            // bikers_screen.dart.
            "Bikers",
            Icons.two_wheeler_outlined,
            _g.gold.withValues(alpha: 0.20),
            _g.isDark ? _g.gold : _g.gold2,
            () => _openAndRefresh(const BikersScreen()),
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
      child: PressScale(
        child: GlassCard(
          radius: 22,
          soft: true,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
            child: Column(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: tint,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: fg.withValues(alpha: 0.18)),
                  ),
                  child: Icon(icon, size: 20, color: fg),
                ),
                const SizedBox(height: 7),
                // Shrinks a little rather than cut the word at a large
                // text size.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _g.ink,
                    ),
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
      padding: const EdgeInsets.fromLTRB(17, 22, 17, 0),
      child: SizedBox(
        // Room below the card so its shadow isn't cut off.
        height: 268 + 22,
        child: PageView.builder(
          clipBehavior: Clip.none,
          controller: PageController(viewportFraction: 0.98),
          itemCount: recentPosts.length,
          itemBuilder: (context, index) => _meme(recentPosts[index]),
        ),
      ),
    );
  }

  Widget _meme(TravelMeme meme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(3, 0, 3, 22),
      child: PressScale(
        child: GlassSurface(
          radius: 28,
          soft: true,
          child: InkWell(
            onTap: () => _openAndRefresh(const MemeFeedScreen()),
            borderRadius: BorderRadius.circular(28),
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  SlowZoom(
                    child: NetworkPhoto(
                      url: meme.imageUrl,
                      height: 268,
                      width: double.infinity,
                      radius: 0,
                      fallbackIcon: Icons.sentiment_very_satisfied,
                    ),
                  ),

                  Positioned(
                    top: 12,
                    left: 12,
                    child: GlassPill(
                      blur: true,
                      fill: Colors.black.withValues(alpha: 0.32),
                      borderColor: Colors.white.withValues(alpha: 0.22),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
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
                    left: 10,
                    right: 10,
                    bottom: 10,
                    child: GlassSurface(
                      blur: true,
                      sigma: 16,
                      radius: 18,
                      shadow: false,
                      fill: Colors.black.withValues(alpha: 0.34),
                      borderColor: Colors.white.withValues(alpha: 0.18),
                      padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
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
          ),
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Batasari trip guides",
                  style: GlassTheme.heading(21, color: _g.ink),
                ),
                SizedBox(height: 3),
                // Gulbarga is in Karnataka, so not "Telangana & Andhra
                // Pradesh" alone.
                Text(
                  "Day-by-day guides: Telangana, Andhra Pradesh and nearby.",
                  style: TextStyle(fontSize: 11.5, color: _g.ink2),
                ),
              ],
            ),
          ),

          const SizedBox(height: 6),

          SizedBox(
            height: 232 + 28,
            child: ListView.separated(
              controller: _popularScrollController,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 22),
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
                    color: active ? _g.sky : _g.sky.withValues(alpha: 0.25),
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
