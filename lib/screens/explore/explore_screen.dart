import 'package:flutter/material.dart';

import '../../data/destination_data.dart';
import '../../models/destination_model.dart';
import '../../widgets/destination_card.dart';
import '../../widgets/network_photo.dart';
import 'category_screen.dart';
import 'destination_details_screen.dart';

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

  String query = "";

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
      ],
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
                        Icon(category.icon, size: 18, color: Colors.blue),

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
