import 'package:flutter/material.dart';

import '../planner/trip_planner_screen.dart';

class _Destination {
  final String name;
  final String tagline;

  const _Destination(this.name, this.tagline);
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const List<_Destination> _destinations = [
    _Destination("Goa", "Beaches • Nightlife • Adventure"),
    _Destination("Manali", "Mountains • Snow • Trekking"),
    _Destination("Kerala", "Backwaters • Nature • Relaxation"),
    _Destination("Ooty", "Tea Gardens • Hills • Cool Weather"),
    _Destination("Jaipur", "Forts • Heritage • Shopping"),
    _Destination("Rishikesh", "Rafting • Temples • Yoga"),
  ];

  final TextEditingController searchController = TextEditingController();

  String query = "";

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  void _planTripTo(String destination) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TripPlannerScreen(initialDestination: destination),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final matches = _destinations
        .where(
          (destination) =>
              destination.name.toLowerCase().contains(query) ||
              destination.tagline.toLowerCase().contains(query),
        )
        .toList();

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
            controller: searchController,
            onChanged: (value) =>
                setState(() => query = value.trim().toLowerCase()),
            decoration: InputDecoration(
              hintText: "Search destinations...",
              prefixIcon: const Icon(Icons.search),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        searchController.clear();
                        setState(() => query = "");
                      },
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
          ),

          const SizedBox(height: 25),

          Text(
            query.isEmpty ? "Popular Destinations" : "Results",
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 15),

          if (matches.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 30),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.search_off,
                      size: 48,
                      color: Theme.of(context).hintColor,
                    ),
                    const SizedBox(height: 10),
                    const Text("No destinations match that search."),
                    const SizedBox(height: 15),
                    OutlinedButton(
                      onPressed: () =>
                          _planTripTo(searchController.text.trim()),
                      child: Text(
                        "Plan a trip to \"${searchController.text.trim()}\"",
                      ),
                    ),
                  ],
                ),
              ),
            ),

          for (final destination in matches)
            Card(
              elevation: 5,
              child: ListTile(
                leading: Icon(
                  Icons.location_on,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: Text(destination.name),
                subtitle: Text(destination.tagline),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => _planTripTo(destination.name),
              ),
            ),
        ],
      ),
    );
  }
}
