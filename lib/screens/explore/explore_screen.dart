import 'package:flutter/material.dart';

import '../../data/destination_data.dart';
import '../../models/companion_trip_model.dart';
import '../../models/destination_model.dart';
import '../../models/trip_estimate.dart';
import '../../services/companion_trip_service.dart';
import '../../services/auth_service.dart';
import '../../services/package_operator_service.dart';
import '../../services/package_service.dart';
import '../../widgets/package_card.dart';
import '../packages/my_package_bookings_screen.dart';
import '../packages/package_detail_screen.dart';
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
import '../../theme/look.dart';
import '../../theme/place_colours.dart';
import '../../widgets/look_widgets.dart';
import '../../widgets/place_image.dart';
import '../../widgets/day_plan_search.dart';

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

/// The low end of what a trip there costs per person from where the
/// traveller is (or the costs there, without their location).
int _budgetRupees(Destination d) => d.budgetFromYou.total.$1;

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

  /// Live private packages, cheapest first (v17). Null while loading.
  List<TripPackage>? packages;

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
    _loadPackages();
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

  Future<void> _loadPackages() async {
    final found = await PackageService.browse();

    if (!mounted) return;

    setState(() => packages = found);
  }

  void _openPackage(TripPackage package) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PackageDetailScreen(package: package)),
    );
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
    final cheapest = matches.map(_budgetRupees).reduce((a, b) => a < b ? a : b);
    return formatRupees(cheapest);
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
      backgroundColor: context.look.canvas,

      // The page's own title, not a second bar under the app's.
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const LookPageTitle("Explore"),

            // ================================================
            // SEARCH
            // ================================================
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: LookSearchField(
                controller: searchController,
                hint: "Search places, activities or budget",
                showClear: isSearching,
                onChanged: (value) {
                  setState(() {
                    query = value;
                  });
                },
                onSubmitted: (value) => setState(() {
                  _submittedQuery = value.trim();
                  _submitted++;
                }),
                onClear: () {
                  searchController.clear();
                  setState(() {
                    query = "";
                  });
                },
              ),
            ),

            if (isSearching)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: _searchResults(),
              )
            else
              _browse(),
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

        // Day plans with a stop matching the search ("zoo").
        DayPlanSearchResults(query: query),

        if (found.isNotEmpty) ...[
          const SizedBox(height: 22),

          Text(
            "${found.length} Batasari ${found.length == 1 ? "guide" : "guides"}",
            style: LookText.heading(21, color: context.look.ink),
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

    final l = context.look;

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

        if (upcomingTrips != null && upcomingTrips!.isNotEmpty) ...[
          const LookSection(
            title: "Leaving soon",
            hint: "Trips people have posted. Ask to join one.",
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 140,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: upcomingTrips!.length.clamp(0, 10),
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, index) => _tripChip(upcomingTrips![index]),
            ),
          ),
        ],

        // ================================================
        // PICK A VIBE
        // ================================================
        const LookSection(title: "Pick a vibe"),
        const SizedBox(height: 14),
        SizedBox(
          height: 42,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: _vibes.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final v = _vibes[i];
              final on = i == _vibe;

              return ChoiceChip(
                avatar: Icon(v.icon, size: 17, color: on ? l.onNavy : l.ink),
                label: Text(v.label),
                selected: on,
                showCheckmark: false,
                labelStyle: TextStyle(
                  color: on ? l.onNavy : l.ink,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (_) => setState(() => _vibe = i),
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _vibeGrid(),
        ),

        // ================================================
        // CATEGORIES
        // ================================================
        const LookSection(title: "Browse by category"),

        const SizedBox(height: 14),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            children: [
              ..._categories.map((category) {
                final matches = _inCategory(category.name);

                // A category with nothing in it would open a blank
                // screen, so it is not offered at all.
                if (matches.isEmpty) return const SizedBox.shrink();

                return _categoryTile(category, matches, _heroFor(matches));
              }),
            ],
          ),
        ),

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
  /// Packages on sale when there are any (v17: an approved operator
  /// lists them in the partner portal, and they are booked and paid in
  /// the app). Until one is live it shows the operators, and says so -
  /// presenting names as a catalogue of buyable trips would be
  /// inventing a product.
  Widget _privatePackages() {
    // Packages on sale come first: once an operator has one live, the
    // section is a shelf of trips to book rather than a list of names.
    final onSale = packages;

    if (onSale != null && onSale.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LookSection(
            title: "Private packages",
            hint:
                "Whole trips from verified tour operators - travel, stay "
                "and sightseeing, booked and paid in the app.",
            action: AuthService.isSignedIn ? "Your bookings" : null,
            onAction: AuthService.isSignedIn
                ? () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const MyPackageBookingsScreen(),
                    ),
                  )
                : null,
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                ...onSale.map(
                  (p) => PackageCard(package: p, onTap: () => _openPackage(p)),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final found = operators;

    // Nothing at all while the first load runs. A heading with a
    // spinner under it, on a screen the traveller came to browse
    // destinations on, is noise.
    if (found == null) return const SizedBox.shrink();

    final l = context.look;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LookSection(
          title: "Private packages",
          hint: found.isEmpty
              ? "Tour operators who plan the whole trip for you."
              : "Tour operators on Batasari who plan the whole trip - "
                    "travel, stay and sightseeing together.",
        ),

        const SizedBox(height: 14),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: found.isEmpty
              ? LookCard(
                  padding: const EdgeInsets.all(18),
                  child: SizedBox(
                    width: double.infinity,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.card_travel_outlined,
                              size: 20,
                              color: l.navy,
                            ),
                            const SizedBox(width: 9),
                            // Wraps at 200% text (Android 14+) instead of
                            // running 29 pixels off the card (14 Nov 2026).
                            Flexible(
                              child: Text(
                                "No operators yet",
                                style: LookText.heading(19, color: l.ink),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 8),

                        Text(
                          "We are signing up tour operators now. Until one "
                          "is verified, plan your own trip from the "
                          "destinations above - or find travellers already "
                          "going your way.",
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.45,
                            color: l.soft,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(children: [...found.map(_operatorCard)]),
        ),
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

    final l = context.look;

    return LookCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: l.wash,
            child: Icon(Icons.card_travel, size: 20, color: l.navy),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(operator.name, style: LookText.heading(18, color: l.ink)),

                if (where.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(where, style: TextStyle(fontSize: 13, color: l.soft)),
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

    // A day out is in its city, under its own name - not its first stop.
    final where =
        trip.isCityPlan ||
            trip.destination == null ||
            trip.destination!.trim().isEmpty
        ? trip.city
        : trip.destination!;
    final title = trip.isCityPlan ? trip.headline : where;
    final spots = trip.spotsTotal - trip.spotsFilled;
    final date = "${trip.tripDate.day} ${months[trip.tripDate.month - 1]}";

    // The trip in its place's colour, the place's photo fading in from
    // the right.
    return SizedBox(
      width: 280,
      child: Material(
        color: placeColour(PlaceImage.guideFor(where)?.name ?? where),
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openTrip(trip),
          child: Stack(
            children: [
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: 150,
                child: ShaderMask(
                  shaderCallback: (rect) => const LinearGradient(
                    colors: [Colors.transparent, Colors.black],
                    stops: [0, 0.6],
                  ).createShader(rect),
                  blendMode: BlendMode.dstIn,
                  child: PlaceImage(place: where),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: 172,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            trip.category == "Bike Rides"
                                ? Icons.two_wheeler
                                : Icons.directions_walk,
                            size: 15,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            date.toUpperCase(),
                            style: LookText.caps(color: Colors.white),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: LookText.heading(21, color: Colors.white),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        trip.isCityPlan
                            ? "Day out · ${trip.city}"
                            : "from ${trip.city}",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.white.withValues(alpha: 0.88),
                        ),
                      ),
                      const Spacer(),
                      GlassPill(spots > 0 ? "$spots more can join" : "Full"),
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
          style: TextStyle(height: 1.4, color: context.look.soft),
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
    final l = context.look;

    // The photo darkens into the place's own colour at the foot, where
    // the name sits.
    final colour = placeColour(d.name);

    return InkWell(
      onTap: () => openDestination(d),
      borderRadius: BorderRadius.circular(20),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          fit: StackFit.expand,
          children: [
            NetworkPhoto(
              url: d.coverImage,
              radius: 0,
              placeholderColor: colour,
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    colour.withValues(alpha: 0),
                    colour.withValues(alpha: 0.94),
                  ],
                  stops: const [0.38, 0.92],
                ),
              ),
            ),
            if (going > 0)
              Positioned(
                top: 10,
                left: 10,
                child: Container(
                  height: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: l.surface,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.people, size: 14, color: l.navy),
                      const SizedBox(width: 5),
                      Text(
                        "$going going",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: l.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 14,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    d.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: LookText.heading(
                      19,
                      color: Colors.white,
                      height: 1.12,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [?d.fromYouLabel, d.budgetFromYou.label].join("\n"),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.88),
                      fontSize: 12.5,
                      height: 1.35,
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

  Widget _categoryTile(
    _ExploreCategory category,
    List<Destination> matches,
    Destination hero,
  ) {
    final l = context.look;

    return LookCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(10),
      onTap: () => openCategory(category.name),
      child: Row(
        children: [
          // A destination in the category doubles as the tile
          // artwork, so tiles never need their own assets.
          NetworkPhoto(
            url: hero.coverImage,
            height: 92,
            width: 108,
            radius: 18,
            fallbackIcon: category.icon,
            placeholderColor: placeColour(hero.name),
          ),

          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(category.icon, size: 17, color: l.navy),

                      const SizedBox(width: 7),

                      Expanded(
                        child: Text(
                          category.name,
                          style: LookText.heading(19, color: l.ink),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 6),

                  Text(
                    "${matches.length} "
                    "${matches.length == 1 ? "place" : "places"} · "
                    "from ${_fromBudget(matches)}",
                    style: TextStyle(fontSize: 13, color: l.soft),
                  ),
                ],
              ),
            ),
          ),

          Icon(Icons.chevron_right_rounded, color: l.faint),
          const SizedBox(width: 2),
        ],
      ),
    );
  }
}
