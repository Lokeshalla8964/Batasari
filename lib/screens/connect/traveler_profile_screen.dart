import 'package:flutter/material.dart';
import '../../models/traveler_model.dart';

class TravelerProfileScreen extends StatelessWidget {
  final Traveler traveler;

  const TravelerProfileScreen({super.key, required this.traveler});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(traveler.name)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const CircleAvatar(radius: 55, child: Icon(Icons.person, size: 55)),

            const SizedBox(height: 20),

            Text(
              traveler.name,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 8),

            Text(
              "${traveler.fromCity} → ${traveler.destination}",
              style: const TextStyle(fontSize: 16),
            ),

            const SizedBox(height: 20),

            ListTile(
              leading: const Icon(Icons.person),
              title: const Text("Gender"),
              subtitle: Text(traveler.gender),
            ),

            ListTile(
              leading: const Icon(Icons.info),
              title: const Text("About"),
              subtitle: Text(traveler.about),
            ),

            ListTile(
              leading: const Icon(Icons.favorite),
              title: const Text("Interests"),
              subtitle: Text(traveler.interests.join(", ")),
            ),
          ],
        ),
      ),
    );
  }
}
