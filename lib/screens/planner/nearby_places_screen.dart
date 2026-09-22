import 'package:flutter/material.dart';

import '../../data/destination_data.dart';
import '../../models/destination_model.dart';
import '../../models/nearby_place_model.dart';
import '../../services/launch_service.dart';
import '../../widgets/network_photo.dart';
import '../../theme/app_theme.dart';

/// Things to do at the destination.
///
/// Pops the selected places so the caller can price them. The earlier
/// version pushed straight to BudgetSummaryScreen and dropped its own
/// selection list, so nothing the user picked ever reached the trip.
class NearbyPlacesScreen extends StatefulWidget {
  final String destinationName;

  /// Used to price entry fees.
  final int travellers;

  /// Places already chosen, so re-entering the screen keeps them.
  final List<NearbyPlace> initialSelection;

  const NearbyPlacesScreen({
    super.key,
    required this.destinationName,
    this.travellers = 1,
    this.initialSelection = const [],
  });

  @override
  State<NearbyPlacesScreen> createState() => _NearbyPlacesScreenState();
}

class _NearbyPlacesScreenState extends State<NearbyPlacesScreen> {
  final List<NearbyPlace> selectedPlaces = [];

  Destination? destination;

  @override
  void initState() {
    super.initState();

    selectedPlaces.addAll(widget.initialSelection);

    final name = widget.destinationName.trim().toLowerCase();

    // Match loosely - a trip to "Araku Valley, Andhra Pradesh" should
    // still find "Araku Valley".
    for (final item in destinations) {
      final candidate = item.name.trim().toLowerCase();

      if (candidate == name ||
          candidate.contains(name) ||
          name.contains(candidate)) {
        destination = item;
        break;
      }
    }
  }

  List<NearbyPlace> get places => destination?.nearbyPlaces ?? const [];

  int get totalCost {
    return selectedPlaces.fold(
      0,
      (sum, place) => sum + place.costFor(widget.travellers),
    );
  }

  void toggle(NearbyPlace place) {
    setState(() {
      if (selectedPlaces.contains(place)) {
        selectedPlaces.remove(place);
      } else {
        selectedPlaces.add(place);
      }
    });
  }

  Future<void> openMap(NearbyPlace place) async {
    final ok = await LaunchService.openMap(
      placeName: place.address.isNotEmpty ? place.address : place.name,
      destination: destination?.name,
    );

    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Could not open Google Maps."),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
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
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              "Things to do",
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),

            if (destination != null)
              Text(
                destination!.name,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Colors.grey.shade600,
                ),
              ),
          ],
        ),
      ),

      body: places.isEmpty ? _emptyState() : _placesList(),

      bottomNavigationBar: places.isEmpty ? null : _bottomBar(),
    );
  }

  // ============================================================
  // EMPTY
  // ============================================================

  Widget _emptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.explore_off_outlined,
              size: 60,
              color: Colors.grey.shade400,
            ),

            const SizedBox(height: 14),

            const Text(
              "No activities listed yet",
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),

            const SizedBox(height: 8),

            Text(
              "We do not have activity information for "
              "${widget.destinationName} yet. You can still continue "
              "with the rest of your trip.",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: Colors.grey.shade600,
              ),
            ),

            const SizedBox(height: 22),

            OutlinedButton(
              onPressed: () => Navigator.pop(context, <NearbyPlace>[]),
              child: const Text("Continue"),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // LIST
  // ============================================================

  Widget _placesList() {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
      itemCount: places.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return _notice();

        return _placeCard(places[index - 1]);
      },
    );
  }

  Widget _notice() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.primaryWash,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        "Pick the places you want to visit. Entry fees are paid at the "
        "location to the operator, not through Batasari - we only "
        "use them to estimate your budget.",
        style: TextStyle(
          fontSize: 12.5,
          height: 1.5,
          color: Colors.grey.shade800,
        ),
      ),
    );
  }

  Widget _placeCard(NearbyPlace place) {
    final selected = selectedPlaces.contains(place);

    final cost = place.costFor(widget.travellers);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: selected ? AppTheme.primary : Colors.grey.shade200,
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ------------------------------------------------------
          // PHOTO
          // ------------------------------------------------------
          Stack(
            children: [
              NetworkPhoto(
                url: place.coverImage,
                height: 160,
                width: double.infinity,
                radius: 0,
                fallbackIcon: place.icon,
              ),

              Positioned(
                top: 10,
                left: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: place.isPaid
                        ? Colors.orange.shade700
                        : Colors.green.shade600,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    place.isPaid
                        ? (place.price != null
                              ? "₹${place.price}/person"
                              : "Paid")
                        : "Free entry",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),

          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(place.icon, size: 20, color: AppTheme.primary),

                    const SizedBox(width: 8),

                    Expanded(
                      child: Text(
                        place.name,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 6),

                Text(
                  "${place.type} · ${place.distance} away",
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),

                const SizedBox(height: 10),

                Text(
                  place.description,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: Colors.grey.shade700,
                  ),
                ),

                if (selected && cost > 0) ...[
                  const SizedBox(height: 10),

                  Text(
                    "₹$cost for ${widget.travellers} "
                    "${widget.travellers == 1 ? "person" : "people"}",
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.orange.shade800,
                    ),
                  ),
                ],

                const SizedBox(height: 14),

                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: ElevatedButton.icon(
                          onPressed: () => toggle(place),
                          icon: Icon(
                            selected ? Icons.check_circle : Icons.add,
                            size: 18,
                          ),
                          label: Text(
                            selected ? "Added" : "Add to trip",
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: selected
                                ? Colors.green.shade600
                                : AppTheme.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(width: 10),

                    SizedBox(
                      height: 44,
                      child: OutlinedButton.icon(
                        onPressed: () => openMap(place),
                        icon: const Icon(Icons.map_outlined, size: 17),
                        label: const Text(
                          "Map",
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // BOTTOM BAR
  // ============================================================

  Widget _bottomBar() {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Colors.grey.shade200)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "${selectedPlaces.length} selected",
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),

                  Text(
                    totalCost == 0
                        ? "No entry fees"
                        : "≈ ₹$totalCost in entry fees",
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),

            SizedBox(
              height: 50,
              child: ElevatedButton(
                // Hand the selection back so it can be priced. The
                // old version pushed onward and dropped it.
                onPressed: () => Navigator.pop(context, selectedPlaces),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                child: const Text(
                  "Continue",
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
