import 'package:flutter/material.dart';

import '../../data/destination_data.dart';
import '../../data/india_places.dart';
import '../../services/launch_service.dart';
import '../../widgets/famous_places.dart';
import '../../widgets/going_there_section.dart';
import '../../widgets/network_photo.dart';
import '../../widgets/secret_places.dart';
import '../nearby/live_nearby_screen.dart';
import 'destination_details_screen.dart';
import '../../widgets/glass/glass.dart';

/// Any place in India - its famous sights, who's going there, and
/// posting a trip there.
///
/// Reached from search suggestions and "Trending now". Places with a
/// full guide link to it.
class PlaceTripsScreen extends StatelessWidget {
  const PlaceTripsScreen({super.key, required this.place, this.info});

  final String place;

  /// The place as search found it - with its Wikidata id, so its sights
  /// are looked up for exactly this place. Found by name when not given.
  final IndiaPlace? info;

  @override
  Widget build(BuildContext context) {
    final info = this.info ?? IndiaPlaceIndex.named(place);

    final guide = destinations
        .where(
          (d) =>
              d.name.toLowerCase() == place.toLowerCase() ||
              d.name.toLowerCase().startsWith(place.toLowerCase()),
        )
        .firstOrNull;

    return Scaffold(
      appBar: AppBar(title: Text(place)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (info?.photoUrl(640) case final photo?) ...[
            NetworkPhoto(
              url: photo,
              height: 190,
              width: double.infinity,
              radius: 28,
              fallbackIcon: Icons.landscape_outlined,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => LaunchService.openLink(info!.photoPage),
                style: TextButton.styleFrom(
                  foregroundColor: context.glass.ink2,
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.open_in_new, size: 13),
                label: const Text(
                  "Photo: Wikimedia Commons",
                  style: TextStyle(fontSize: 11.5),
                ),
              ),
            ),
          ],

          if (info != null)
            Text(
              info.worldHeritage
                  ? "${info.subtitle} · World Heritage"
                  : info.subtitle,
              style: TextStyle(color: context.glass.ink2),
            ),

          if (guide != null) ...[
            const SizedBox(height: 14),
            GlassButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => DestinationDetailsScreen(destination: guide),
                ),
              ),
              tone: GlassTone.quiet,
              expand: true,
              height: 50,
              icon: const Icon(Icons.menu_book_outlined, size: 18),
              label: Text("Open the ${guide.name} guide"),
            ),
          ],

          const SizedBox(height: 18),

          // What there is to see, so a place picked from search is more
          // than a name.
          FamousSearchResults(
            query: place,
            place: info ?? IndiaPlace(place, "", PlaceKind.city),
            immediate: true,
          ),

          if (info?.lat != null && info?.lng != null) ...[
            // Every place around it, the small ones locals know too.
            GlassButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => LiveNearbyScreen.around(
                    title: place,
                    lat: info!.lat!,
                    lng: info.lng!,
                    initialCategory: "all",
                  ),
                ),
              ),
              tone: GlassTone.quiet,
              expand: true,
              height: 50,
              icon: const Icon(Icons.travel_explore, size: 18),
              label: Text(
                "See all places around $place",
                textAlign: TextAlign.center,
              ),
            ),

            const SizedBox(height: 18),

            SecretPlacesNear(placeName: place, lat: info!.lat!, lng: info.lng!),
          ],

          const SizedBox(height: 8),

          GoingThereSection(destination: place),
        ],
      ),
    );
  }
}
