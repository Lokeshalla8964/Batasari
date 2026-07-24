import 'package:flutter/material.dart';

class TripResultsScreen extends StatelessWidget {
  final String fromCity;
  final String destination;
  final String budget;
  final DateTime departureDate;
  final DateTime returnDate;

  final String tripType;

  final int adults;
  final int children;
  final int infants;

  final String stayPreference;
  final String transportPreference;
  final String foodPreference;

  final List<String> interests;

  const TripResultsScreen({
    super.key,
    required this.fromCity,
    required this.destination,
    required this.budget,
    required this.departureDate,
    required this.returnDate,
    required this.tripType,
    required this.adults,
    required this.children,
    required this.infants,
    required this.stayPreference,
    required this.transportPreference,
    required this.foodPreference,
    required this.interests,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Trip Results"), centerTitle: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // const Text(
            //   "🌍 Your Trip",
            //   style: TextStyle(
            //     fontSize: 28,
            //     fontWeight: FontWeight.bold,
            //   ),
            // ),
            const SizedBox(height: 25),
            Card(
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.my_location),
                      title: const Text("From"),
                      subtitle: Text(fromCity),
                    ),

                    const Divider(),

                    ListTile(
                      leading: const Icon(Icons.location_on),
                      title: const Text("Destination"),
                      subtitle: Text(destination),
                    ),

                    const Divider(),

                    ListTile(
                      leading: const Icon(Icons.currency_rupee),
                      title: const Text("Budget"),
                      subtitle: Text("₹$budget"),
                    ),

                    const Divider(),

                    ListTile(
                      leading: const Icon(Icons.calendar_today),
                      title: const Text("Departure"),
                      subtitle: Text(
                        "${departureDate.day}/${departureDate.month}/${departureDate.year}",
                      ),
                    ),

                    const Divider(),

                    ListTile(
                      leading: const Icon(Icons.event),
                      title: const Text("Return"),
                      subtitle: Text(
                        "${returnDate.day}/${returnDate.month}/${returnDate.year}",
                      ),
                    ),

                    const Divider(),

                    ListTile(
                      leading: const Icon(Icons.luggage),
                      title: const Text("Trip Type"),
                      subtitle: Text(tripType),
                    ),
                    const Divider(),

                    ListTile(
                      leading: const Icon(Icons.person),
                      title: const Text("Adults"),
                      subtitle: Text(adults.toString()),
                    ),

                    const Divider(),

                    ListTile(
                      leading: const Icon(Icons.child_care),
                      title: const Text("Children"),
                      subtitle: Text(children.toString()),
                    ),

                    const Divider(),

                    ListTile(
                      leading: const Icon(Icons.baby_changing_station),
                      title: const Text("Infants"),
                      subtitle: Text(infants.toString()),
                    ),

                    const Divider(),

                    ListTile(
                      leading: const Icon(Icons.hotel),
                      title: const Text("Stay Preference"),
                      subtitle: Text(stayPreference),
                    ),

                    const Divider(),

                    ListTile(
                      leading: const Icon(Icons.directions_bus),
                      title: const Text("Transport Preference"),
                      subtitle: Text(transportPreference),
                    ),

                    const Divider(),

                    ListTile(
                      leading: const Icon(Icons.restaurant),
                      title: const Text("Food Preference"),
                      subtitle: Text(foodPreference),
                    ),

                    const Divider(),

                    ListTile(
                      leading: const Icon(Icons.interests),
                      title: const Text("Interests"),
                      subtitle: Text(
                        interests.isEmpty
                            ? "No interests selected"
                            : interests.join(", "),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 25),
            Card(
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "🤖 AI Trip Summary",
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 15),

                    Text("📍 From : $fromCity"),
                    Text("📍 To : $destination"),

                    const SizedBox(height: 10),

                    Text(
                      "📅 Duration : ${returnDate.difference(departureDate).inDays + 1} Days",
                    ),

                    Text("💰 Budget : ₹$budget"),

                    Text(
                      "👥 Travelers : $adults Adult${adults > 1 ? 's' : ''}",
                    ),

                    Text("🏨 Stay : $stayPreference"),
                    Text("🚆 Transport : $transportPreference"),
                    Text("🍽 Food : $foodPreference"),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),
            const SizedBox(height: 25),

            Card(
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "💰 Budget Breakdown",
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 15),

                    ListTile(
                      leading: const Icon(Icons.train),
                      title: const Text("Transport"),
                      trailing: Text("₹${(int.parse(budget) * 0.30).toInt()}"),
                    ),

                    ListTile(
                      leading: const Icon(Icons.hotel),
                      title: const Text("Stay"),
                      trailing: Text("₹${(int.parse(budget) * 0.50).toInt()}"),
                    ),

                    ListTile(
                      leading: const Icon(Icons.restaurant),
                      title: const Text("Food"),
                      trailing: Text("₹${(int.parse(budget) * 0.15).toInt()}"),
                    ),

                    ListTile(
                      leading: const Icon(Icons.local_activity),
                      title: const Text("Activities"),
                      trailing: Text("₹${(int.parse(budget) * 0.05).toInt()}"),
                    ),

                    const Divider(),

                    ListTile(
                      title: const Text(
                        "Total",
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      trailing: Text(
                        "₹$budget",
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
