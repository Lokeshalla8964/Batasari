import 'package:flutter/material.dart';

import '../../models/destination_model.dart';
import '../../models/nearby_place_model.dart';
import '../../data/destination_coordinates.dart';
import '../../services/launch_service.dart';
import '../../widgets/going_there_section.dart';
import '../nearby/live_nearby_screen.dart';
import '../../widgets/network_photo.dart';
import '../planner/plan_trip_screen.dart';
import '../../widgets/glass/glass.dart';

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
    // About half the screen; it still collapses into the pinned bar.
    final photoHeight = (MediaQuery.sizeOf(context).height * 0.5).clamp(
      300.0,
      460.0,
    );

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          // ======================================================
          // HERO GALLERY
          // ======================================================
          SliverAppBar(
            expandedHeight: photoHeight,
            pinned: true,
            backgroundColor: context.glass.groundSolid.withValues(alpha: 0.94),
            flexibleSpace: FlexibleSpaceBar(
              background: PhotoGallery(
                photos: destination.galleryImages,
                height: photoHeight,
                fallbackIcon: Icons.landscape,
                // Full screen, starting at the photo showing. This page
                // shows no photo credit, so the viewer shows none.
                onOpen: (index) => PhotoViewer.open(
                  context,
                  photos: destination.galleryImages,
                  title: destination.name,
                  initialIndex: index,
                ),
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
                          style: GlassTheme.heading(
                            26,
                            color: context.glass.ink,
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
                      return GlassPill(
                        fill: context.glass.skyWash,
                        borderColor: context.glass.sky.withValues(alpha: 0.25),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        child: Text(
                          c,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: context.glass.sky,
                          ),
                        ),
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 18),

                  // ================================================
                  // FACTS
                  // ================================================
                  GlassSurface(
                    radius: 24,
                    soft: true,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Row(
                      children: [
                        _fact(
                          context,
                          Icons.schedule,
                          "Duration",
                          destination.duration,
                        ),
                        _divider(context),
                        // From the traveller; left out until their
                        // location is known rather than showing the
                        // distance from Hyderabad to everyone.
                        if (destination.kmFromYou case final km?) ...[
                          _fact(
                            context,
                            Icons.location_on_outlined,
                            "From you",
                            km < 10 ? "Under 10 km" : "$km km",
                          ),
                          _divider(context),
                        ],
                        _fact(
                          context,
                          Icons.account_balance_wallet_outlined,
                          "Budget",
                          destination.budget,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ================================================
                  // ABOUT
                  // ================================================
                  Text(
                    "About",
                    style: GlassTheme.heading(21, color: context.glass.ink),
                  ),

                  const SizedBox(height: 8),

                  // The destination's own description, instead of the
                  // one-size-fits-all "weekend trips" blurb.
                  Text(
                    destination.description,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.6,
                      color: context.glass.ink2,
                    ),
                  ),

                  const SizedBox(height: 14),

                  GlassButton.icon(
                    onPressed: () => _openMap(context),
                    tone: GlassTone.quiet,
                    expand: true,
                    height: 50,
                    icon: const Icon(Icons.map_outlined, size: 19),
                    label: const Text("View on Google Maps"),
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
                        Text(
                          "Places to visit",
                          style: GlassTheme.heading(
                            21,
                            color: context.glass.ink,
                          ),
                        ),

                        const SizedBox(width: 8),

                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: context.glass.chip,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            "${destination.nearbyPlaces.length}",
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: context.glass.sky,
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

                    GlassButton.icon(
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
                      tone: GlassTone.quiet,
                      expand: true,
                      height: 50,
                      icon: const Icon(Icons.map_outlined),
                      label: const Text(
                        "More places, food, stays & hospitals nearby",
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],

                  const SizedBox(height: 26),

                  // ================================================
                  // PLAN
                  // ================================================
                  GlassButton.icon(
                    onPressed: () => _planTrip(context),
                    expand: true,
                    icon: const Icon(Icons.map),
                    label: const Text("Plan a trip here"),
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

  Widget _fact(
    BuildContext context,
    IconData icon,
    String label,
    String value,
  ) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 19, color: context.glass.sky),

          const SizedBox(height: 6),

          Text(
            label,
            style: TextStyle(fontSize: 11, color: context.glass.ink2),
          ),

          const SizedBox(height: 3),

          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }

  Widget _divider(BuildContext context) {
    return Container(height: 42, width: 1, color: context.glass.line);
  }

  Widget _placeRow(BuildContext context, NearbyPlace place) {
    return GlassSurface(
      margin: const EdgeInsets.only(bottom: 11),
      radius: 22,
      soft: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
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
                      style: GlassTheme.heading(17, color: context.glass.ink),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      "${place.type} · ${place.distance}",
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.glass.ink2,
                      ),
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
                            ? context.glass.orange
                            : context.glass.success,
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
              icon: Icon(
                Icons.map_outlined,
                size: 20,
                color: context.glass.sky,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
