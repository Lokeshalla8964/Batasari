import 'package:flutter/material.dart';

import '../../data/destination_data.dart';
import '../../models/companion_trip_model.dart';
import '../../services/companion_trip_service.dart';
import '../../widgets/destination_card.dart';
import '../../widgets/companion_trip_card.dart';
import 'companion_trip_detail_screen.dart';
import 'create_companion_trip_screen.dart';
import 'destination_details_screen.dart';
import '../../widgets/glass/glass.dart';
import '../../services/verified_gate.dart';

/// Now stateful (was stateless): a second tab, "Find Companions",
/// needs a TabController alongside the original destination list,
/// which is otherwise unchanged - see the first TabBarView child.
class CategoryScreen extends StatefulWidget {
  final String categoryName;

  const CategoryScreen({super.key, required this.categoryName});

  @override
  State<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends State<CategoryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        centerTitle: true,
        title: Text(
          widget.categoryName,
          style: GlassTheme.heading(22, color: context.glass.ink),
        ),
        // The same two tabs on a glass track, driven by the same
        // controller.
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(66),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: SlidingSegment(
              controller: _tabController,
              labels: const ["Destinations", "Find Companions"],
            ),
          ),
        ),
      ),

      body: TabBarView(
        controller: _tabController,
        children: [
          _DestinationsTab(categoryName: widget.categoryName),
          _CompanionsTab(categoryName: widget.categoryName),
        ],
      ),
    );
  }
}

// ============================================================
// DESTINATIONS TAB - unchanged behaviour from before the tabs existed
// ============================================================

class _DestinationsTab extends StatelessWidget {
  final String categoryName;

  const _DestinationsTab({required this.categoryName});

  @override
  Widget build(BuildContext context) {
    // isInCategory replaces `d.category == categoryName` - a
    // destination now carries several categories, so Ananthagiri
    // Hills can be both a Weekend Trip and an Adventure Trip.
    final matches = destinations
        .where((d) => d.isInCategory(categoryName))
        .toList();

    if (matches.isEmpty) {
      return _emptyState(
        context,
        icon: Icons.travel_explore_outlined,
        title: "Nothing here yet",
        body:
            "We have not added any $categoryName destinations yet. "
            "More are on the way.",
      );
    }

    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: matches.length,
      itemBuilder: (context, index) {
        final destination = matches[index];

        return DestinationCard(
          destination: destination,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  DestinationDetailsScreen(destination: destination),
            ),
          ),
        );
      },
    );
  }
}

// ============================================================
// FIND COMPANIONS TAB
// ============================================================

class _CompanionsTab extends StatefulWidget {
  final String categoryName;

  const _CompanionsTab({required this.categoryName});

  @override
  State<_CompanionsTab> createState() => _CompanionsTabState();
}

class _CompanionsTabState extends State<_CompanionsTab> {
  List<CompanionTrip>? trips;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await CompanionTripService.browse(
      category: widget.categoryName,
    );

    if (!mounted) return;

    setState(() => trips = result);
  }

  Future<void> _openCreate() async {
    if (!await VerifiedGate.ensureVerified(context) || !mounted) return;

    final posted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CreateCompanionTripScreen(category: widget.categoryName),
      ),
    );

    if (posted == true) {
      setState(() => trips = null);
      _load();
    }
  }

  void _openDetail(CompanionTrip trip) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CompanionTripDetailScreen(tripId: trip.id),
      ),
    );

    // A request may have been sent, or the trip may have filled up,
    // while that screen was open - refresh so cards reflect it.
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        if (trips == null)
          const Center(child: CircularProgressIndicator())
        else if (trips!.isEmpty)
          _emptyState(
            context,
            icon: Icons.groups_outlined,
            title: "No open trips yet",
            body:
                "Be the first to post a ${widget.categoryName.toLowerCase()} "
                "trip and let others join you.",
          )
        else
          ListView.builder(
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              90 + MediaQuery.paddingOf(context).bottom,
            ),
            itemCount: trips!.length,
            itemBuilder: (context, index) {
              final trip = trips![index];

              return CompanionTripCard(
                trip: trip,
                onTap: () => _openDetail(trip),
              );
            },
          ),

        Positioned(
          right: 20,
          bottom: 16 + MediaQuery.paddingOf(context).bottom,
          child: GlassButton.icon(
            onPressed: _openCreate,
            icon: const Icon(Icons.add),
            label: const Text("Post a trip"),
          ),
        ),
      ],
    );
  }
}

/// Shared by both tabs - same visual language as the original
/// destinations-only empty state, generalised to take its copy as
/// parameters instead of being destination-specific.
Widget _emptyState(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String body,
}) {
  return Center(
    child: SingleChildScrollView(
      child: GlassEmpty(icon: icon, title: title, body: body),
    ),
  );
}
