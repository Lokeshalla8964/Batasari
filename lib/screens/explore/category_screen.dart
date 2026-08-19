import 'package:flutter/material.dart';
import 'destination_details_screen.dart';
import '../../models/destination_model.dart';
import '../../data/destination_data.dart';

class CategoryScreen extends StatelessWidget {
  final String categoryName;

  const CategoryScreen({super.key, required this.categoryName});

  String getImage(String place) {
    switch (place) {
      case "Ananthagiri Hills":
        return "https://images.unsplash.com/photo-1506744038136-46273834b3fb";

      case "Nagarjuna Sagar":
        return "https://images.unsplash.com/photo-1500530855697-b586d89ba3ee";

      case "Araku Valley":
        return "https://images.unsplash.com/photo-1470770903676-69b98201ea1c";

      case "Goa":
        return "https://images.unsplash.com/photo-1507525428034-b723cf961d3e";

      case "Tirupati":
        return "https://images.unsplash.com/photo-1512632578888-169bbbc64f33";

      case "Arunachalam":
        return "https://images.unsplash.com/photo-1518509562904-e7ef99cdcc86";

      default:
        return "https://images.unsplash.com/photo-1500530855697-b586d89ba3ee";
    }
  }

  @override
  Widget build(BuildContext context) {
    final filteredDestinations = destinations
        .where((d) => d.category == categoryName)
        .toList();

    return Scaffold(
      appBar: AppBar(title: Text(categoryName), centerTitle: true),

      body: ListView.builder(
        padding: const EdgeInsets.all(16),

        itemCount: filteredDestinations.length,

        itemBuilder: (context, index) {
          final destination = filteredDestinations[index];

          return tripCard(context, destination);
        },
      ),
    );
  }

  Widget tripCard(BuildContext context, Destination destination) {
    return Card(
      margin: const EdgeInsets.only(bottom: 18),

      elevation: 4,

      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),

      child: Padding(
        padding: const EdgeInsets.all(15),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(15),

              child: Image.network(
                getImage(destination.name),

                height: 200,

                width: double.infinity,

                fit: BoxFit.cover,
              ),
            ),

            const SizedBox(height: 15),

            Text(
              destination.name,

              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.schedule, color: Colors.blue, size: 18),
                const SizedBox(width: 6),
                Text(destination.duration),
              ],
            ),

            const SizedBox(height: 8),

            Row(
              children: [
                const Icon(Icons.location_on, color: Colors.red, size: 18),
                const SizedBox(width: 6),
                Text(destination.distance),
              ],
            ),

            const SizedBox(height: 8),

            Row(
              children: [
                const Icon(Icons.star, color: Colors.orange, size: 18),
                const SizedBox(width: 6),
                Text(
                  destination.rating.toString(),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),

            const SizedBox(height: 8),

            Text(
              destination.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.grey),
            ),

            const SizedBox(height: 15),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  destination.budget,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.green,
                  ),
                ),

                ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => DestinationDetailsScreen(
                          destinationName: destination.name,
                        ),
                      ),
                    );
                  },
                  child: const Text("View Details"),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
