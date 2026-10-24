import 'package:flutter/material.dart';

import '../../data/destination_data.dart';
import '../../data/india_places.dart';
import '../../widgets/famous_places.dart';
import '../../widgets/going_there_section.dart';
import '../../widgets/network_photo.dart';
import '../../widgets/photo_credit.dart';
import '../../widgets/secret_places.dart';
import '../../widgets/place_website_card.dart';
import '../../widgets/temple_official_card.dart';
import '../../widgets/trending_tag.dart';
import '../nearby/live_nearby_screen.dart';
import 'destination_details_screen.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

/// Any place in India - its famous sights, who's going there, and
/// posting a trip there.
///
/// Reached from search suggestions. Places with a full guide link to
/// it.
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
      backgroundColor: context.look.canvas,
      appBar: const LookBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          LookPageTitle(
            place,
            hint: info == null
                ? null
                : info.worldHeritage
                ? "${info.subtitle} · World Heritage"
                : info.subtitle,
            padding: EdgeInsets.zero,
          ),

          const SizedBox(height: 18),

          if (info?.photoUrl(640) case final photo?) ...[
            Stack(
              children: [
                NetworkPhoto(
                  url: photo,
                  height: 200,
                  width: double.infinity,
                  radius: 24,
                  fallbackIcon: Icons.landscape_outlined,
                ),
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: PhotoCreditBadge(page: info!.photoPage),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],

          Align(
            alignment: Alignment.centerLeft,
            child: TrendingTag(
              place: place,
              padding: const EdgeInsets.only(top: 8),
            ),
          ),

          if (guide != null) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => DestinationDetailsScreen(destination: guide),
                ),
              ),
              icon: const Icon(Icons.menu_book_outlined, size: 18),
              label: Text("Open the ${guide.name} guide"),
            ),
          ],

          // A temple's own app or booking site (Tirupati, Shirdi, a
          // temple picked from search). Nothing for other places.
          TempleOfficialCard(place: place, wikidata: info?.wikidata),

          // Any other place's own website, to book or check timings.
          PlaceWebsiteCard(
            place: place,
            wikidata: info?.wikidata,
            lat: info?.lat,
            lng: info?.lng,
          ),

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
            OutlinedButton.icon(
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
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                backgroundColor: context.look.surface,
              ),
              icon: const Icon(Icons.travel_explore, size: 18),
              label: Text("See all places around $place"),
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
