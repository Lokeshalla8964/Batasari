import 'package:flutter/material.dart';

import '../../data/destination_data.dart';
import '../../models/destination_model.dart';
import '../../services/package_operator_service.dart';
import '../../widgets/verified_badge_chip.dart';
import '../../widgets/destination_card.dart';
import '../../widgets/network_photo.dart';
import 'category_screen.dart';
import 'destination_details_screen.dart';
import '../../theme/app_theme.dart';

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

  @override
  void initState() {
    super.initState();
    _loadOperators();
  }

  Future<void> _loadOperators() async {
    final found = await PackageOperatorService.browse();

    if (!mounted) return;

    setState(() => operators = found);
  }

  @override
  void dispose() {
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

    return matches
        .reduce((a, b) => rupees(b) < rupees(a) ? b : a)
        .budget;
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

  List<Destination> get featured {
    final sorted = [...destinations]
      ..sort((a, b) => b.rating.compareTo(a.rating));

    return sorted.take(3).toList();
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
      backgroundColor: const Color(0xFFF7F8FC),

      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          "Explore",
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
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
              decoration: InputDecoration(
                hintText: "Search places, activities or budget...",
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: Colors.white,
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
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
              ),
            ),

            const SizedBox(height: 20),

            if (isSearching) _searchResults() else _browse(),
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

    if (found.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 50),
        child: Center(
          child: Column(
            children: [
              Icon(
                Icons.search_off,
                size: 55,
                color: Colors.grey.shade400,
              ),

              const SizedBox(height: 14),

              Text(
                "Nothing matches \"$query\"",
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),

              const SizedBox(height: 8),

              Text(
                "Try a place, an activity like \"caves\", "
                "or a category such as \"budget\".",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.5,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "${found.length} ${found.length == 1 ? "result" : "results"}",
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),

        const SizedBox(height: 14),

        ...found.map(
          (d) => DestinationCard(
            destination: d,
            onTap: () => openDestination(d),
          ),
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
        // FEATURED
        // ================================================
        const Text(
          "Top rated",
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),

        const SizedBox(height: 4),

        Text(
          "The highest rated places on Batasari.",
          style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
        ),

        const SizedBox(height: 14),

        SizedBox(
          height: 232,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: featured.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final d = featured[index];

              return DestinationCard(
                destination: d,
                compact: true,
                onTap: () => openDestination(d),
              );
            },
          ),
        ),

        const SizedBox(height: 26),

        // ================================================
        // CATEGORIES
        // ================================================
        const Text(
          "Browse by category",
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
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

        const Text(
          "Private packages",
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),

        const SizedBox(height: 4),

        Text(
          found.isEmpty
              ? "Tour operators who plan the whole trip for you."
              : "Tour operators on Batasari who plan the whole trip - "
                    "travel, stay and sightseeing together.",
          style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
        ),

        const SizedBox(height: 14),

        if (found.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.card_travel_outlined,
                      size: 20,
                      color: Colors.indigo.shade400,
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
                    color: Colors.grey.shade600,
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

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 21,
            backgroundColor: Colors.indigo.shade50,
            child: Icon(
              Icons.card_travel,
              size: 20,
              color: Colors.indigo.shade400,
            ),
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
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.grey.shade600,
                    ),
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

  Widget _categoryTile(
    _ExploreCategory category,
    List<Destination> matches,
    Destination hero,
  ) {
    return GestureDetector(
      onTap: () => openCategory(category.name),
      child: Container(
        height: 110,
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.grey.shade200),
        ),
        clipBehavior: Clip.antiAlias,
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
                        Icon(category.icon, size: 18, color: AppTheme.primary),

                        const SizedBox(width: 8),

                        Expanded(
                          child: Text(
                            category.name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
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
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Icon(Icons.chevron_right, color: Colors.grey.shade400),
            ),
          ],
        ),
      ),
    );
  }
}
