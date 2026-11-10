import 'package:flutter/material.dart';

import '../../models/destination_model.dart';
import '../../models/nearby_place_model.dart';
import '../../data/destination_coordinates.dart';
import '../../services/launch_service.dart';
import '../../widgets/going_there_section.dart';
import '../nearby/live_nearby_screen.dart';
import '../../widgets/network_photo.dart';
import '../../widgets/temple_official_card.dart';
import '../../widgets/read_more_text.dart';
import '../../widgets/tirumala_live_card.dart';
import '../../services/temple_music.dart';
import '../planner/plan_trip_screen.dart';
import '../../widgets/guide_budget_sheet.dart';
import '../../theme/look.dart';
import '../../theme/place_colours.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

/// Full page for one destination.
///
/// This used to take only a `String` name and never look the record
/// up, so it hardcoded a 4.8 rating and a "best for weekend trips"
/// blurb - shown even on Tirupati, a spiritual trip - and displayed
/// strictly less than the card that opened it. It now takes the real
/// [Destination] and renders everything the data already holds,
/// including the nearby places that were previously invisible.
///
/// In the look, the photos melt into the place's own deep colour, which
/// carries its name and facts; the sections follow on the page.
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
    final l = context.look;
    final colour = placeColour(destination.name);
    final top = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: l.canvas,

      body: CustomScrollView(
        slivers: [
          // ======================================================
          // HERO GALLERY: the photos melt into the place's own
          // colour, and the bar is that colour once it's pinned
          // ======================================================
          SliverAppBar(
            expandedHeight: 290,
            pinned: true,
            automaticallyImplyLeading: false,
            leadingWidth: 68,
            leading: const Padding(
              padding: EdgeInsets.only(left: 16),
              child: Center(child: LookBackButton()),
            ),
            // The temple music's only control: a small speaker to mute.
            actions: [
              if (_isTirumala)
                const Padding(
                  padding: EdgeInsets.only(right: 16),
                  child: Center(child: TempleSoundButton()),
                ),
            ],
            backgroundColor: colour,
            surfaceTintColor: colour,
            elevation: 0,
            scrolledUnderElevation: 0,
            flexibleSpace: FlexibleSpaceBar(
              background: PhotoGallery(
                photos: destination.galleryImages,
                height: 290 + top,
                fallbackIcon: Icons.landscape,
                fadeTo: colour,
                topInset: top,
              ),
            ),
          ),

          // Tucked 1px up under the photo, so no hairline shows between
          // them on any screen (Lokesh, 10 Nov 2026).
          SliverToBoxAdapter(
            child: Transform.translate(
              offset: const Offset(0, -1),
              child: _header(context, colour),
            ),
          ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ================================================
                  // ABOUT
                  // ================================================
                  const LookSection(
                    title: "About",
                    rule: false,
                    padding: EdgeInsets.only(top: 28),
                  ),

                  const SizedBox(height: 10),

                  // The destination's own description, instead of the
                  // one-size-fits-all "weekend trips" blurb - two lines,
                  // the rest on "Read more" (Lokesh, 10 Nov 2026).
                  ReadMoreText(
                    destination.description,
                    style: TextStyle(fontSize: 15.5, height: 1.6, color: l.ink),
                  ),

                  const SizedBox(height: 16),

                  OutlinedButton.icon(
                    onPressed: () => _openMap(context),
                    icon: const Icon(Icons.map_outlined, size: 19),
                    label: const Text("View on Google Maps"),
                  ),

                  // A temple's own app or booking site (Tirupati: TTD's
                  // app). Nothing for other places.
                  TempleOfficialCard(place: destination.name),

                  // Tirupati: TTD's live status, today's timings and the
                  // darshan tickets, right under TTD's box - and the
                  // temple music, which plays with the page (Lokesh,
                  // 10 Nov 2026).
                  if (_isTirumala) ...[
                    const TirumalaLiveCard(embedded: true),
                    const TempleMusicAutoplay(),
                  ],

                  // ================================================
                  // WHO'S GOING
                  // ================================================
                  // Above the sights on purpose: the reason to open a
                  // destination in Batasari rather than a search engine
                  // is finding people heading there.
                  GoingThereSection(destination: destination.name),

                  // ================================================
                  // PLACES TO VISIT
                  // ================================================
                  if (destination.nearbyPlaces.isNotEmpty) ...[
                    const LookSection(
                      title: "Places to visit",
                      padding: EdgeInsets.only(top: 14),
                    ),

                    const SizedBox(height: 16),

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
                    const SizedBox(height: 4),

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
                      icon: const Icon(Icons.map_outlined),
                      label: const Text(
                        "More places, food, stays & hospitals nearby",
                      ),
                    ),
                  ],

                  const SizedBox(height: 28),

                  // ================================================
                  // PLAN
                  // ================================================
                  ElevatedButton.icon(
                    onPressed: () => _planTrip(context),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(54),
                    ),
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

  /// Tirupati / Tirumala: the page with TTD's live status and the music.
  bool get _isTirumala {
    final name = destination.name.toLowerCase();
    return name.contains("tirupati") || name.contains("tirumala");
  }

  /// The place's name and facts on its own colour, under the photos.
  Widget _header(BuildContext context, Color colour) {
    final soft = Colors.white.withValues(alpha: 0.72);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
      child: ColoredBox(
        color: colour,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (destination.categories.isNotEmpty) ...[
                CapsLabel(
                  destination.categories.join("  ·  "),
                  color: Colors.white.withValues(alpha: 0.8),
                ),
                const SizedBox(height: 6),
              ],

              Semantics(
                header: true,
                child: Text(
                  destination.name,
                  style: LookText.heading(
                    38,
                    color: Colors.white,
                    height: 1.02,
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // ================================================
              // FACTS
              // ================================================
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _fact("Duration", destination.duration, soft),
                    // From the traveller; left out until their location
                    // is known rather than showing the distance from
                    // Hyderabad to everyone.
                    if (destination.kmFromYou case final km?) ...[
                      _rule(),
                      _fact(
                        "From you",
                        km < 10 ? "Under 10 km" : "$km km",
                        soft,
                      ),
                    ],
                    _rule(),
                    _budgetFact(context, soft),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fact(String label, String value, Color soft) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CapsLabel(label, color: soft),
          const SizedBox(height: 5),
          Text(
            value,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  /// Worked out from where the traveller is, per person - tap to see how
  /// (Lokesh's list, item 18).
  Widget _budgetFact(BuildContext context, Color soft) {
    final bright = Colors.white.withValues(alpha: 0.9);

    return Expanded(
      flex: 2,
      child: InkWell(
        onTap: () => showGuideBudget(context, destination),
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CapsLabel("Budget", color: soft),
            const SizedBox(height: 5),
            Text(
              destination.budgetFromYou.label,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 3),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "per person",
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: bright,
                    decoration: TextDecoration.underline,
                    decorationColor: bright,
                  ),
                ),
                Icon(Icons.chevron_right, size: 15, color: bright),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _rule() {
    return Container(
      width: 1,
      margin: const EdgeInsets.symmetric(horizontal: 14),
      color: Colors.white.withValues(alpha: 0.22),
    );
  }

  Widget _placeRow(BuildContext context, NearbyPlace place) {
    final l = context.look;

    return LookCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          NetworkPhoto(
            url: place.coverImage,
            height: 78,
            width: 78,
            radius: 16,
            fallbackIcon: place.icon,
          ),

          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  place.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: LookText.heading(17.5, color: l.ink),
                ),

                const SizedBox(height: 3),

                Text(
                  "${place.type} · ${place.distance}",
                  style: TextStyle(fontSize: 12.5, color: l.soft),
                ),

                const SizedBox(height: 6),

                Text(
                  place.isPaid
                      ? (place.price != null
                            ? "₹${place.price} per person"
                            : "Entry fee applies")
                      : "Free entry",
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: place.isPaid ? l.accent : l.success,
                  ),
                ),
              ],
            ),
          ),

          IconButton(
            tooltip: "Open in Maps",
            onPressed: () => _openMap(
              context,
              place: place.address.isNotEmpty ? place.address : place.name,
            ),
            icon: Icon(Icons.map_outlined, size: 20, color: l.navy),
          ),
        ],
      ),
    );
  }
}
