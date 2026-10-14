import 'package:flutter/material.dart';

import '../../models/destination_model.dart';
import '../../models/nearby_place_model.dart';
import '../../data/destination_coordinates.dart';
import '../../services/launch_service.dart';
import '../../widgets/going_there_section.dart';
import '../nearby/live_nearby_screen.dart';
import '../../widgets/network_photo.dart';
import '../planner/plan_trip_screen.dart';
import '../../widgets/guide_budget_sheet.dart';
import '../../theme/look.dart';

/// Full page for one destination.
///
/// This used to take only a `String` name and never look the record
/// up, so it hardcoded a 4.8 rating and a "best for weekend trips"
/// blurb - shown even on Tirupati, a spiritual trip - and displayed
/// strictly less than the card that opened it. It now takes the real
/// [Destination] and renders everything the data already holds,
/// including the nearby places that were previously invisible.
class DestinationDetailsScreen extends StatelessWidget {
  final Destination destination;

  const DestinationDetailsScreen({super.key, required this.destination});

  Future<void> _openMap(BuildContext context, {String? place}) async {
    final ok = await LaunchService.openMap(
      placeName: place ?? destination.name,
      destination: place == null ? null : destination.name,
    );

    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Could not open Google Maps."),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _planTrip(BuildContext context) {
    // Goes to the real planner. The old path used PlanTripScreen,
    // which silently dropped the user's stay choice, could leave the
    // date defaulted to today, and never saved the trip to the
    // backend.
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlanTripScreen(initialDestination: destination.name),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.look.canvas,

      body: CustomScrollView(
        slivers: [
          // ======================================================
          // HERO GALLERY
          // ======================================================
          SliverAppBar(
            expandedHeight: 270,
            pinned: true,
            backgroundColor: context.look.surface,
            surfaceTintColor: context.look.surface,
            flexibleSpace: FlexibleSpaceBar(
              background: PhotoGallery(
                photos: destination.galleryImages,
                height: 270,
                fallbackIcon: Icons.landscape,
              ),
            ),
          ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ================================================
                  // NAME + RATING
                  // ================================================
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          destination.name,
                          style: TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.w800,
                            color: context.look.ink,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  // ================================================
                  // CATEGORIES
                  // ================================================
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: destination.categories.map((c) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: context.look.wash,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          c,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: context.look.navy,
                          ),
                        ),
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 18),

                  // ================================================
                  // FACTS
                  // ================================================
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      color: context.look.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: context.look.rule),
                    ),
                    child: Row(
                      children: [
                        _fact(Icons.schedule, "Duration", destination.duration),
                        _divider(),
                        // From the traveller; left out until their
                        // location is known rather than showing the
                        // distance from Hyderabad to everyone.
                        if (destination.kmFromYou case final km?) ...[
                          _fact(
                            Icons.location_on_outlined,
                            "From you",
                            km < 10 ? "Under 10 km" : "$km km",
                          ),
                          _divider(),
                        ],
                        _budgetFact(context),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ================================================
                  // ABOUT
                  // ================================================
                  const Text(
                    "About",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),

                  const SizedBox(height: 8),

                  // The destination's own description, instead of the
                  // one-size-fits-all "weekend trips" blurb.
                  Text(
                    destination.description,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.6,
                      color: context.look.soft,
                    ),
                  ),

                  const SizedBox(height: 14),

                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton.icon(
                      onPressed: () => _openMap(context),
                      icon: const Icon(Icons.map_outlined, size: 19),
                      label: const Text(
                        "View on Google Maps",
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                    ),
                  ),

                  // ================================================
                  // WHO'S GOING
                  // ================================================
                  // Above the sights on purpose: the reason to open a
                  // destination in Batasari rather than a search engine
                  // is finding people heading there.
                  const SizedBox(height: 26),

                  GoingThereSection(destination: destination.name),

                  // ================================================
                  // PLACES TO VISIT
                  // ================================================
                  if (destination.nearbyPlaces.isNotEmpty) ...[
                    const SizedBox(height: 26),

                    Row(
                      children: [
                        const Text(
                          "Places to visit",
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),

                        const SizedBox(width: 8),

                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: context.look.wash,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            "${destination.nearbyPlaces.length}",
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: context.look.navy,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    ...destination.nearbyPlaces.map(
                      (place) => _placeRow(context, place),
                    ),
                  ],

                  // Live, from OpenStreetMap: every mapped sight, eating
                  // place, stay and hospital around here, with exact
                  // distances. The list above is the handful worth the
                  // trip; this is everything else, including where the
                  // nearest hospital is.
                  if (coordinatesFor(destination.name) != null) ...[
                    const SizedBox(height: 10),

                    OutlinedButton.icon(
                      onPressed: () {
                        final c = coordinatesFor(destination.name)!;

                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => LiveNearbyScreen.around(
                              title: "Around ${destination.name}",
                              lat: c.lat,
                              lng: c.lng,
                            ),
                          ),
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      icon: const Icon(Icons.map_outlined),
                      label: const Text(
                        "More places, food, stays & hospitals nearby",
                      ),
                    ),
                  ],

                  const SizedBox(height: 26),

                  // ================================================
                  // PLAN
                  // ================================================
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton.icon(
                      onPressed: () => _planTrip(context),
                      icon: const Icon(Icons.map),
                      label: const Text(
                        "Plan a trip here",
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.look.brand,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // PIECES
  // ============================================================

  Widget _fact(IconData icon, String label, String value) {
    return Builder(
      builder: (context) => Expanded(
        child: Column(
          children: [
            Icon(icon, size: 19, color: context.look.navy),

            const SizedBox(height: 6),

            Text(
              label,
              style: TextStyle(fontSize: 11, color: context.look.soft),
            ),

            const SizedBox(height: 3),

            Text(
              value,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }

  /// Worked out from where the traveller is, per person - tap to see how
  /// (Lokesh's list, item 18).
  Widget _budgetFact(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: () => showGuideBudget(context, destination),
        borderRadius: BorderRadius.circular(12),
        child: Column(
          children: [
            Icon(
              Icons.account_balance_wallet_outlined,
              size: 19,
              color: context.look.navy,
            ),
            const SizedBox(height: 6),
            Text(
              "Budget",
              style: TextStyle(fontSize: 11, color: context.look.soft),
            ),
            const SizedBox(height: 3),
            Text(
              destination.budgetFromYou.label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "per person",
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: context.look.navy,
                  ),
                ),
                Icon(Icons.chevron_right, size: 14, color: context.look.navy),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _divider() {
    return Builder(
      builder: (context) =>
          Container(height: 42, width: 1, color: context.look.raised),
    );
  }

  Widget _placeRow(BuildContext context, NearbyPlace place) {
    return Container(
      margin: const EdgeInsets.only(bottom: 11),
      decoration: BoxDecoration(
        color: context.look.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: context.look.rule),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          NetworkPhoto(
            url: place.coverImage,
            height: 92,
            width: 92,
            radius: 0,
            fallbackIcon: place.icon,
          ),

          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    place.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),

                  const SizedBox(height: 4),

                  Text(
                    "${place.type} · ${place.distance}",
                    style: TextStyle(fontSize: 11.5, color: context.look.soft),
                  ),

                  const SizedBox(height: 6),

                  Text(
                    place.isPaid
                        ? (place.price != null
                              ? "₹${place.price} per person"
                              : "Entry fee applies")
                        : "Free entry",
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: place.isPaid
                          ? Colors.orange.shade800
                          : Colors.green.shade700,
                    ),
                  ),
                ],
              ),
            ),
          ),

          IconButton(
            tooltip: "Open in Maps",
            onPressed: () => _openMap(
              context,
              place: place.address.isNotEmpty ? place.address : place.name,
            ),
            icon: Icon(Icons.map_outlined, size: 20, color: context.look.navy),
          ),
        ],
      ),
    );
  }
}
