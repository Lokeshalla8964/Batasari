import 'package:flutter/material.dart';

import '../../data/destination_data.dart';
import '../../models/companion_trip_model.dart';
import '../../models/destination_model.dart';
import '../../services/companion_trip_service.dart';
import '../../services/package_operator_service.dart';
import '../../widgets/verified_badge_chip.dart';
import '../../widgets/destination_card.dart';
import '../../widgets/network_photo.dart';
import 'category_screen.dart';
import 'companion_trip_detail_screen.dart';
import 'destination_details_screen.dart';
import '../../data/india_places.dart';
import '../../widgets/place_discovery.dart';
import '../../widgets/famous_places.dart';
import '../../services/user_location.dart';
import '../../widgets/glass/glass.dart';

/// Categories a user can browse.
///
/// "Long Vacations" was removed: every destination in the data is a
/// two-day trip, so that tile could only ever open an empty screen.
/// Each remaining category is checked against real data by
/// [_ExploreScreenState._countFor] - a tile is never shown empty.
const List<_ExploreCategory> _categories = [
  _ExploreCategory("Weekend Trips", Icons.landscape),
  _ExploreCategory("Budget Trips", Icons.savings),
  _ExploreCategory("Adventure Trips", Icons.hiking),
  _ExploreCategory("Spiritual Trips", Icons.temple_hindu),
  _ExploreCategory("Hidden Gems", Icons.explore),
];

/// Quick filters over the destinations, named the way people decide
/// where to go rather than the way a travel catalogue files them. Each
/// is a rule over data the destinations already carry - distance,
/// budget, category - so none can promise something that is not there.
class _Vibe {
  final String label;
  final IconData icon;
  final bool Function(Destination d) test;

  const _Vibe(this.label, this.icon, this.test);
}

int _budgetRupees(Destination d) {
  final digits = RegExp(
    r"\d+",
  ).firstMatch(d.budget.replaceAll(",", ""))?.group(0);

  return int.tryParse(digits ?? "") ?? 1 << 30;
}

final List<_Vibe> _vibes = [
  _Vibe("All", Icons.apps, (_) => true),
  _Vibe("Go today", Icons.bolt, (d) => (d.tripKm ?? 9999) <= 120),
  _Vibe("Under ₹1.5k", Icons.savings_outlined, (d) => _budgetRupees(d) <= 1500),
  _Vibe("Ride-worthy", Icons.two_wheeler, (d) => (d.tripKm ?? 9999) <= 250),
  _Vibe(
    "Temples",
    Icons.temple_hindu_outlined,
    (d) => d.isInCategory("Spiritual Trips"),
  ),
  _Vibe(
    "Heritage",
    Icons.account_balance_outlined,
    (d) => d.isInCategory("Heritage"),
  ),
  _Vibe("Outdoors", Icons.hiking, (d) => d.isInCategory("Adventure Trips")),
  _Vibe(
    "Hidden gems",
    Icons.diamond_outlined,
    (d) => d.isInCategory("Hidden Gems"),
  ),
];

class _ExploreCategory {
  final String name;
  final IconData icon;

  const _ExploreCategory(this.name, this.icon);
}

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final TextEditingController searchController = TextEditingController();

  /// Approved tour operators who sell finished trips. Null while the
  /// first load is in flight; empty once it has run and found none,
  /// which is the expected state until a package partner is approved.
  List<PackageOperator>? operators;

  String query = "";

  /// Bumped when the search box is submitted: famous places are looked
  /// up at once.
  int _submitted = 0;
  String _submittedQuery = "";

  /// Open trips people have posted, soonest first - the live part of
  /// Explore. Null until loaded.
  List<CompanionTrip>? upcomingTrips;

  int _vibe = 0;

  @override
  void initState() {
    super.initState();
    _loadOperators();
    _loadTrips();

    // Distances and the "Go today" filters count from the traveller
    // once their position is known. Never prompts from here.
    UserLocation.position.addListener(_onPosition);
    if (UserLocation.position.value == null) UserLocation.locate();
  }

  void _onPosition() {
    if (mounted) setState(() {});
  }

  Future<void> _loadTrips() async {
    final found = await CompanionTripService.browse(limit: 50);

    if (!mounted) return;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    setState(() {
      upcomingTrips = found.where((t) => !t.tripDate.isBefore(today)).toList();
    });
  }

  /// How many open trips are heading to [d] - the social proof on each
  /// destination tile. Matched loosely because destinations are typed
  /// in by whoever posts the trip.
  int _goingTo(Destination d) {
    final name = d.name.toLowerCase();
    final short = name.split(" ").first;

    return (upcomingTrips ?? const <CompanionTrip>[]).where((t) {
      final where = (t.destination ?? "").toLowerCase();

      return where.isNotEmpty &&
          (where.contains(name) || where.contains(short));
    }).length;
  }

  void _openTrip(CompanionTrip trip) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CompanionTripDetailScreen(tripId: trip.id),
      ),
    );

    if (mounted) _loadTrips();
  }

  Future<void> _loadOperators() async {
    final found = await PackageOperatorService.browse();

    if (!mounted) return;

    setState(() => operators = found);
  }

  @override
  void dispose() {
    UserLocation.position.removeListener(_onPosition);
    searchController.dispose();
    super.dispose();
  }

  bool get isSearching => query.trim().isNotEmpty;

  List<Destination> get results {
    return destinations.where((d) => d.matchesQuery(query)).toList();
  }

  /// Destinations in a category. Used both to build the tile and to
  /// decide whether the tile should exist at all.
  List<Destination> _inCategory(String category) {
    return destinations.where((d) => d.isInCategory(category)).toList();
  }

  /// Destinations already used as tile artwork in this build pass.
  final Set<String> _usedHeroes = {};

  /// The cheapest budget in [matches], shown as the tile's "from"
  /// figure.
  ///
  /// This read the first match's budget, which is not the same thing:
  /// Budget Trips advertised "from ₹2500+" while holding two ₹1200+
  /// destinations, because Ananthagiri Hills happened to sort first.
  String _fromBudget(List<Destination> matches) {
    // A budget with no digits in it must never win the comparison and
    // silently become the headline price.
    int rupees(Destination d) {
      final digits = RegExp(r"\d+").firstMatch(d.budget)?.group(0);

      return int.tryParse(digits ?? "") ?? 1 << 30;
    }

    return matches.reduce((a, b) => rupees(b) < rupees(a) ? b : a).budget;
  }

  /// The destination whose photo represents a category tile.
  ///
  /// Categories overlap heavily - Ananthagiri Hills alone sits in four
  /// of them - so taking `matches.first` gave four tiles in a row the
  /// same photo. Preferring a destination no earlier tile has claimed
  /// spreads the artwork as far as the data allows, and falls back to
  /// the first match once every option is spoken for.
  Destination _heroFor(List<Destination> matches) {
    final hero = matches.firstWhere(
      (d) => !_usedHeroes.contains(d.name),
      orElse: () => matches.first,
    );

    _usedHeroes.add(hero.name);

    return hero;
  }

  void openDestination(Destination destination) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DestinationDetailsScreen(destination: destination),
      ),
    );
  }

  void openCategory(String category) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CategoryScreen(categoryName: category)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        centerTitle: true,
        title: Text(
          "Explore",
          style: GlassTheme.heading(22, color: context.glass.ink),
        ),
      ),

      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          30 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ================================================
            // SEARCH
            // ================================================
            TextField(
              controller: searchController,
              textInputAction: TextInputAction.search,
              onChanged: (value) {
                setState(() {
                  query = value;
                });
              },
              onSubmitted: (value) => setState(() {
                _submittedQuery = value.trim();
                _submitted++;
              }),
              decoration: InputDecoration(
                hintText: "Search places, activities or budget...",
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: context.glass.glass,
                isDense: false,
                contentPadding: const EdgeInsets.symmetric(vertical: 19),
                suffixIcon: isSearching
                    ? IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          searchController.clear();
                          setState(() {
                            query = "";
                          });
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide(color: context.glass.glassLine),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide(color: context.glass.glassLine),
                ),
              ),
            ),

            const SizedBox(height: 20),

            Rise(index: 1, child: isSearching ? _searchResults() : _browse()),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // SEARCH RESULTS
  // ============================================================

  Widget _searchResults() {
    final found = results;
    final exact = exactIndiaPlace(query);

    // Famous places for a place named in full, or for anything once the
    // box is submitted.
    final famous = FamousSearchResults.willSearch(
      query,
      submitted: query.trim() == _submittedQuery,
      place: exact,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Places first, as each letter is typed: "ra" offers Rajasthan,
        // Raipur and Rameswaram at once. Guides used to come first, and
        // ten of them matched "ra" somewhere in their text.
        PlaceSuggestionList(
          query: query,
          otherResults: found.isNotEmpty || famous,
        ),

        if (found.isNotEmpty) ...[
          const SizedBox(height: 22),

          Text(
            "${found.length} Batasari ${found.length == 1 ? "guide" : "guides"}",
            style: GlassTheme.heading(18, color: context.glass.ink),
          ),

          const SizedBox(height: 14),

          ...found.map(
            (d) => DestinationCard(
              destination: d,
              onTap: () => openDestination(d),
            ),
          ),
        ],

        const SizedBox(height: 14),

        // The place's famous sights - "Goa", "Ooty", "Rajasthan".
        FamousSearchResults(
          key: const ValueKey("famous-search"),
          query: query,
          submitted: _submitted,
          place: exact,
        ),
      ],
    );
  }

  // ============================================================
  // BROWSE
  // ============================================================

  Widget _browse() {
    // Rebuilt every pass, so the tiles stay stable across rebuilds
    // instead of drifting as the set fills up.
    _usedHeroes.clear();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ================================================
        // LEAVING SOON
        // ================================================
        // What replaced "Top rated". Those ratings were editorial
        // numbers - the data file says as much - shown as though
        // travellers had given them. Real people posting real trips
        // is the one thing on this screen nobody else can show.
        const TrendingPlacesRow(padding: EdgeInsets.only(bottom: 26)),

        if (upcomingTrips != null && upcomingTrips!.isNotEmpty) ...[
          Text(
            "Leaving soon",
            style: GlassTheme.heading(21, color: context.glass.ink),
          ),
          const SizedBox(height: 4),
          Text(
            "Trips people have posted. Ask to join one.",
            style: TextStyle(fontSize: 12.5, color: context.glass.ink2),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 112 + 28,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: const EdgeInsets.only(top: 6, bottom: 22),
              itemCount: upcomingTrips!.length.clamp(0, 10),
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) => _tripChip(upcomingTrips![index]),
            ),
          ),
          const SizedBox(height: 4),
        ],

        // ================================================
        // PICK A VIBE
        // ================================================
        Text(
          "Pick a vibe",
          style: GlassTheme.heading(21, color: context.glass.ink),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: _vibes.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final v = _vibes[i];
              final on = i == _vibe;

              return GlassChip(
                icon: Icon(
                  v.icon,
                  size: 17,
                  color: on ? context.glass.navyInk : context.glass.sky,
                ),
                label: Text(v.label),
                selected: on,
                onSelected: (_) => setState(() => _vibe = i),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        _vibeGrid(),
        const SizedBox(height: 26),

        // ================================================
        // CATEGORIES
        // ================================================
        Text(
          "Browse by category",
          style: GlassTheme.heading(21, color: context.glass.ink),
        ),

        const SizedBox(height: 14),

        ..._categories.map((category) {
          final matches = _inCategory(category.name);

          // A category with nothing in it would open a blank
          // screen, so it is not offered at all.
          if (matches.isEmpty) return const SizedBox.shrink();

          return _categoryTile(category, matches, _heroFor(matches));
        }),

        _privatePackages(),
      ],
    );
  }

  // ============================================================
  // PRIVATE PACKAGES
  // ============================================================

  /// Tour operators who sell a finished trip - travel, stay and
  /// sightseeing as one thing - rather than a seat or a room.
  ///
  /// Its own section rather than another category tile, because the
  /// tiles above filter the destination list and this does not: it
  /// comes from the partners table, and a category tile with no
  /// matching destinations is hidden entirely (see _browse), so a
  /// "Private Packages" tile would simply never appear.
  ///
  /// Shows operators, not packages, and says so. There is no package
  /// inventory yet - an operator can tell us which destinations they
  /// cover when they apply, and nothing more - so presenting this as a
  /// catalogue of buyable trips would be inventing a product.
  Widget _privatePackages() {
    final found = operators;

    // Nothing at all while the first load runs. A heading with a
    // spinner under it, on a screen the traveller came to browse
    // destinations on, is noise.
    if (found == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 26),

        Text(
          "Private packages",
          style: GlassTheme.heading(21, color: context.glass.ink),
        ),

        const SizedBox(height: 4),

        Text(
          found.isEmpty
              ? "Tour operators who plan the whole trip for you."
              : "Tour operators on Batasari who plan the whole trip - "
                    "travel, stay and sightseeing together.",
          style: TextStyle(fontSize: 12.5, color: context.glass.ink2),
        ),

        const SizedBox(height: 14),

        if (found.isEmpty)
          GlassSurface(
            width: double.infinity,
            radius: 24,
            soft: true,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: context.glass.chip,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.card_travel_outlined,
                        size: 20,
                        color: context.glass.sky,
                      ),
                    ),
                    const SizedBox(width: 9),
                    const Text(
                      "No operators yet",
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 8),

                Text(
                  "We are signing up tour operators now. Until one is "
                  "verified, plan your own trip from the destinations "
                  "above - or find travellers already going your way.",
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: context.glass.ink2,
                  ),
                ),
              ],
            ),
          )
        else
          ...found.map(_operatorCard),
      ],
    );
  }

  Widget _operatorCard(PackageOperator operator) {
    final where = [
      if (operator.city != null && operator.city!.trim().isNotEmpty)
        operator.city!,
      if (operator.destinations != null &&
          operator.destinations!.trim().isNotEmpty)
        operator.destinations!,
    ].join(" · ");

    return GlassSurface(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      radius: 22,
      soft: true,
      child: Row(
        children: [
          CircleAvatar(
            radius: 21,
            backgroundColor: context.glass.chip,
            child: Icon(Icons.card_travel, size: 20, color: context.glass.sky),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  operator.name,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),

                if (where.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    where,
                    style: TextStyle(fontSize: 12.5, color: context.glass.ink2),
                  ),
                ],
              ],
            ),
          ),

          // Verified because Batasari staff checked this operator's
          // documents before approving them - that is the only reason
          // they are on this list at all.
          const VerifiedBadgeChip(verified: true),
        ],
      ),
    );
  }

  Widget _tripChip(CompanionTrip trip) {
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

    final where = (trip.destination == null || trip.destination!.trim().isEmpty)
        ? trip.city
        : trip.destination!;
    final spots = trip.spotsTotal - trip.spotsFilled;

    return PressScale(
      child: GlassCard(
        radius: 22,
        soft: true,
        onTap: () => _openTrip(trip),
        child: Container(
          width: 200,
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    trip.category == "Bike Rides"
                        ? Icons.two_wheeler
                        : Icons.directions_walk,
                    size: 16,
                    color: context.glass.sky,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    "${trip.tripDate.day} ${months[trip.tripDate.month - 1]}",
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: context.glass.sky,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                where,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GlassTheme.heading(17, color: context.glass.ink),
              ),
              Text(
                "from ${trip.city}",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: context.glass.ink2),
              ),
              const Spacer(),
              Text(
                spots > 0
                    ? "$spots ${spots == 1 ? "spot" : "spots"} left"
                    : "Full",
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: spots > 0 ? context.glass.success : context.glass.ink2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _vibeGrid() {
    final picks = destinations.where(_vibes[_vibe].test).toList();

    if (picks.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        // The guides are all in and around Telangana and Andhra
        // Pradesh, so from Mumbai "Go today" finds none - say what
        // will work instead.
        child: Text(
          "No Batasari guide matches that near you yet. Search any place "
          "above to see its famous sights.",
          style: TextStyle(height: 1.4, color: context.glass.ink2),
        ),
      );
    }

    // Two columns on a phone; three or four on a tablet or a wide
    // browser window, where two would make each photo enormous.
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1000 ? 4 : (width >= 680 ? 3 : 2);

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: picks.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.78,
      ),
      itemBuilder: (context, i) => _vibeTile(picks[i]),
    );
  }

  Widget _vibeTile(Destination d) {
    final going = _goingTo(d);

    return PressScale(
      child: GlassSurface(
        radius: 28,
        soft: true,
        child: InkWell(
          onTap: () => openDestination(d),
          borderRadius: BorderRadius.circular(28),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Stack(
              fit: StackFit.expand,
              children: [
                NetworkPhoto(url: d.coverImage, radius: 0),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Color(0xCC02204D)],
                      stops: [0.45, 1],
                    ),
                  ),
                ),
                if (going > 0)
                  Positioned(
                    top: 10,
                    left: 10,
                    child: GlassPill(
                      blur: true,
                      fill: Colors.white.withValues(alpha: 0.62),
                      borderColor: Colors.white.withValues(alpha: 0.85),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.people,
                            size: 13,
                            color: Color(0xFF021F4D),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            "$going going",
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF021F4D),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        d.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GlassTheme.heading(
                          17,
                          color: Colors.white,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        [?d.fromYouLabel, d.budget].join("\n"),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11.5,
                        ),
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

  Widget _categoryTile(
    _ExploreCategory category,
    List<Destination> matches,
    Destination hero,
  ) {
    return PressScale(
      child: GestureDetector(
        onTap: () => openCategory(category.name),
        child: GlassSurface(
          height: 110,
          margin: const EdgeInsets.only(bottom: 12),
          radius: 24,
          soft: true,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Row(
              children: [
                // A destination in the category doubles as the tile
                // artwork, so tiles never need their own assets.
                NetworkPhoto(
                  url: hero.coverImage,
                  height: 110,
                  width: 120,
                  radius: 0,
                  fallbackIcon: category.icon,
                ),

                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          children: [
                            Icon(
                              category.icon,
                              size: 18,
                              color: context.glass.sky,
                            ),

                            const SizedBox(width: 8),

                            Expanded(
                              child: Text(
                                category.name,
                                style: GlassTheme.heading(
                                  17,
                                  color: context.glass.ink,
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 6),

                        Text(
                          "${matches.length} "
                          "${matches.length == 1 ? "place" : "places"} · "
                          "from ${_fromBudget(matches)}",
                          style: TextStyle(
                            fontSize: 12,
                            color: context.glass.ink2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Icon(Icons.chevron_right, color: context.glass.ink3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
