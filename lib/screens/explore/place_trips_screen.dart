import 'package:flutter/material.dart';

import '../../data/destination_data.dart';
import '../../data/india_places.dart';
import '../../theme/app_theme.dart';
import '../../widgets/going_there_section.dart';
import 'destination_details_screen.dart';

/// Any place in India - who's going there, and posting a trip there.
///
/// Reached from search suggestions and "Trending now". Places with a
/// full guide link to it; for the rest this is about the people, which
/// is what Batasari is for.
class PlaceTripsScreen extends StatelessWidget {
  const PlaceTripsScreen({super.key, required this.place});

  final String place;

  @override
  Widget build(BuildContext context) {
    final info = indiaPlaces
        .where((p) => p.name.toLowerCase() == place.toLowerCase())
        .firstOrNull;

    final guide = destinations
        .where(
          (d) =>
              d.name.toLowerCase() == place.toLowerCase() ||
              d.name.toLowerCase().startsWith(place.toLowerCase()),
        )
        .firstOrNull;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: Text(place)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          if (info != null)
            Text(
              "${info.kindLabel} · ${info.state}",
              style: const TextStyle(color: AppTheme.muted),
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

          const SizedBox(height: 18),

          GoingThereSection(destination: place),
        ],
      ),
    );
  }
}
