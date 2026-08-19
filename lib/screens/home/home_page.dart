import 'package:flutter/material.dart';
import '../planner/trip_planner_screen.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String getGreeting() {
    final hour = DateTime.now().hour;

    if (hour < 12) {
      return "Good Morning 👋";
    } else if (hour < 17) {
      return "Good Afternoon ☀️";
    } else {
      return "Good Evening 🌙";
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 25, 20, 35),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF2196F3), Color(0xFF64B5F6)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(30),
                bottomRight: Radius.circular(30),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  getGreeting(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 8),

                const Text(
                  "Lokesh",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                  ),
                ),

                const SizedBox(height: 6),

                const Row(
                  children: [
                    Icon(Icons.location_on, color: Colors.white, size: 18),
                    SizedBox(width: 5),
                    Text(
                      "Hyderabad, Telangana",
                      style: TextStyle(color: Colors.white70, fontSize: 15),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                Text(
                  "Where would you like to travel today?",
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  decoration: InputDecoration(
                    hintText: "Search destinations...",
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: Colors.grey.shade100,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),

                const SizedBox(height: 30),

                const SizedBox(height: 30),

                // ========================
                // ✨ Trip Planner
                // ========================
                Card(
                  elevation: 5,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.travel_explore,
                              color: Colors.blue,
                              size: 32,
                            ),
                            SizedBox(width: 10),
                            Text(
                              "Trip Planner",
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 15),

                        Text(
                          "Plan your perfect trip based on your budget, travel style and preferences.",
                          style: TextStyle(
                            color: Colors.grey.shade700,
                            fontSize: 16,
                          ),
                        ),

                        const SizedBox(height: 20),

                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const TripPlannerScreen(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.arrow_forward),
                            label: const Text(
                              "Start Planning",
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 30),

                // ========================
                // 🔥 Popular Destinations
                // ========================
                const Text(
                  "🔥 Popular Destinations",
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 20),

                SizedBox(
                  height: 170,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _destinationCard(
                        "Goa",
                        Icons.beach_access,
                        "Beaches & Nightlife",
                      ),
                      _destinationCard(
                        "Manali",
                        Icons.landscape,
                        "Snow & Mountains",
                      ),
                      _destinationCard("Kerala", Icons.water, "Backwaters"),
                      _destinationCard(
                        "Jaipur",
                        Icons.castle,
                        "Royal Heritage",
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 30),

                // ========================
                // ⭐ Recommended Trips
                // ========================
                const Text(
                  "⭐ Recommended Trips",
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 20),

                Card(
                  elevation: 4,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const ListTile(
                    leading: CircleAvatar(
                      radius: 28,
                      backgroundColor: Color(0xFFE3F2FD),
                      child: Icon(
                        Icons.recommend,
                        color: Colors.blue,
                        size: 30,
                      ),
                    ),
                    title: Text(
                      "Goa Weekend Escape",
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      "3 Days • ₹12,500 • Beaches • Hotels Included",
                    ),
                    trailing: Icon(Icons.arrow_forward_ios),
                  ),
                ),

                const SizedBox(height: 30),

                // ========================
                // 🤝 Nearby Travelers
                // ========================
                const Text(
                  "🤝 Nearby Travelers",
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 20),

                Card(
                  elevation: 4,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: ListTile(
                    leading: const CircleAvatar(
                      radius: 28,
                      backgroundColor: Color(0xFFE3F2FD),
                      child: Icon(Icons.person, color: Colors.blue),
                    ),
                    title: const Text(
                      "Rahul",
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text("Going to Goa • 2 km away"),
                    trailing: ElevatedButton(
                      onPressed: () {},
                      child: const Text("Connect"),
                    ),
                  ),
                ),

                const SizedBox(height: 30),

                // ========================
                // 🧳 Upcoming Trips
                // ========================
                const Text(
                  "🧳 Upcoming Trips",
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 15),

                Card(
                  color: Colors.blue.shade50,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(18),
                    child: Row(
                      children: [
                        Icon(
                          Icons.flight_takeoff,
                          color: Colors.blue,
                          size: 40,
                        ),
                        SizedBox(width: 15),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "No trips planned yet",
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              SizedBox(height: 5),
                              Text(
                                "Tap 'Start Planning' to create your first trip.",
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 30),

                // ========================
                // 🚀 Coming Soon
                // ========================
                const Text(
                  "🚀 Coming Soon",
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),

                const SizedBox(height: 20),

                Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const ListTile(
                    leading: Icon(
                      Icons.smart_toy,
                      color: Colors.blue,
                      size: 34,
                    ),
                    title: Text(
                      "AI Travel Assistant",
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      "Get smart trip planning, budget suggestions & personalized recommendations.",
                    ),
                    trailing: Chip(label: Text("Coming Soon")),
                  ),
                ),

                const SizedBox(height: 15),

                Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const ListTile(
                    leading: Icon(
                      Icons.wb_sunny,
                      color: Colors.orange,
                      size: 34,
                    ),
                    title: Text(
                      "Live Weather",
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text("Weather updates for your destination."),
                    trailing: Chip(label: Text("Coming Soon")),
                  ),
                ),

                const SizedBox(height: 30), 
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _destinationCard(String title, IconData icon, String subtitle) {
    return Container(
      width: 150,
      margin: const EdgeInsets.only(right: 15),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [Color(0xFF42A5F5), Color(0xFF1E88E5)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Colors.white, size: 42),
            const Spacer(),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              subtitle,
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}
