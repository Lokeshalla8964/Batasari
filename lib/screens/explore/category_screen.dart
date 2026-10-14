import 'package:flutter/material.dart';

import '../../data/destination_data.dart';
import '../../models/companion_trip_model.dart';
import '../../services/companion_trip_service.dart';
import '../../widgets/destination_card.dart';
import '../../widgets/companion_trip_card.dart';
import 'companion_trip_detail_screen.dart';
import 'create_companion_trip_screen.dart';
import 'destination_details_screen.dart';
import '../../services/verified_gate.dart';
import '../../theme/look.dart';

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
      backgroundColor: context.look.canvas,

      appBar: AppBar(
        backgroundColor: context.look.surface,
        surfaceTintColor: context.look.surface,
        elevation: 0,
        centerTitle: true,
        title: Text(
          widget.categoryName,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        bottom: TabBar(
          controller: _tabController,
          labelColor: context.look.navy,
          unselectedLabelColor: context.look.soft,
          indicatorColor: context.look.navy,
          tabs: const [
            Tab(text: "Destinations"),
            Tab(text: "Find Companions"),
          ],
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
        icon: Icons.travel_explore_outlined,
        title: "Nothing here yet",
        body:
            "We have not added any $categoryName destinations yet. "
            "More are on the way.",
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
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
            icon: Icons.groups_outlined,
            title: "No open trips yet",
            body:
                "Be the first to post a ${widget.categoryName.toLowerCase()} "
                "trip and let others join you.",
          )
        else
          ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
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
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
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
Widget _emptyState({
  required IconData icon,
  required String title,
  required String body,
}) {
  return Builder(
    builder: (context) => Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 60, color: context.look.faint),
            const SizedBox(height: 14),
            Text(
              title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: context.look.soft,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
