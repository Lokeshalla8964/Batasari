import 'package:flutter/material.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "👋 Welcome to TripConnect",
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 20),

          TextField(
            decoration: InputDecoration(
              hintText: "Search destinations...",
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
          ),

          const SizedBox(height: 25),

          const Text(
            "Popular Destinations",
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 15),

          Card(
            elevation: 5,
            child: ListTile(
              leading: const Icon(Icons.location_on, color: Colors.blue),
              title: const Text("Goa"),
              subtitle: const Text("Beaches • Nightlife • Adventure"),
              trailing: const Icon(Icons.arrow_forward_ios),
            ),
          ),

          Card(
            elevation: 5,
            child: ListTile(
              leading: const Icon(Icons.location_on, color: Colors.blue),
              title: const Text("Manali"),
              subtitle: const Text("Mountains • Snow • Trekking"),
              trailing: const Icon(Icons.arrow_forward_ios),
            ),
          ),

          Card(
            elevation: 5,
            child: ListTile(
              leading: const Icon(Icons.location_on, color: Colors.blue),
              title: const Text("Kerala"),
              subtitle: const Text("Backwaters • Nature • Relaxation"),
              trailing: const Icon(Icons.arrow_forward_ios),
            ),
          ),
        ],
      ),
    );
  }
}
