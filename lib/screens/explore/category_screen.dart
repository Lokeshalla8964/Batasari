import 'package:flutter/material.dart';

import '../../data/destination_data.dart';
import '../../models/destination_model.dart';
import '../../widgets/destination_card.dart';
import 'destination_details_screen.dart';

class CategoryScreen extends StatelessWidget {
  final String categoryName;

  const CategoryScreen({super.key, required this.categoryName});

  @override
  Widget build(BuildContext context) {
    // isInCategory replaces `d.category == categoryName` - a
    // destination now carries several categories, so Ananthagiri
    // Hills can be both a Weekend Trip and an Adventure Trip.
    final matches = destinations
        .where((d) => d.isInCategory(categoryName))
        .toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),

      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Text(
          categoryName,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),

      body: matches.isEmpty
          ? _emptyState()
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: matches.length,
              itemBuilder: (context, index) {
                final destination = matches[index];

                return DestinationCard(
                  destination: destination,
                  onTap: () => _open(context, destination),
                );
              },
            ),
    );
  }

  void _open(BuildContext context, Destination destination) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DestinationDetailsScreen(destination: destination),
      ),
    );
  }

  /// Explore hides empty categories, so this should be unreachable -
  /// but a category with no matches previously rendered a blank white
  /// screen with no explanation, so never leave that possible.
  Widget _emptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.travel_explore_outlined,
              size: 60,
              color: Colors.grey.shade400,
            ),

            const SizedBox(height: 14),

            const Text(
              "Nothing here yet",
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),

            const SizedBox(height: 8),

            Text(
              "We have not added any $categoryName destinations yet. "
              "More are on the way.",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
