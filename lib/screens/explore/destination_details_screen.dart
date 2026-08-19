import 'package:flutter/material.dart';

import '../planner/plan_trip_screen.dart';
import '../../models/trip_plan_model.dart';

class DestinationDetailsScreen extends StatelessWidget {
  final String destinationName;

  const DestinationDetailsScreen({super.key, required this.destinationName});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(destinationName), centerTitle: true),

      body: Padding(
        padding: const EdgeInsets.all(16),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            // ============================================================
            // DESTINATION IMAGE AREA
            // ============================================================
            Container(
              height: 220,
              width: double.infinity,

              decoration: BoxDecoration(
                color: Colors.blue.shade100,
                borderRadius: BorderRadius.circular(20),
              ),

              child: const Icon(Icons.landscape, size: 90, color: Colors.blue),
            ),

            const SizedBox(height: 20),

            // ============================================================
            // DESTINATION NAME
            // ============================================================
            Text(
              destinationName,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 10),

            // ============================================================
            // RATING
            // ============================================================
            const Row(
              children: [
                Icon(Icons.star, color: Colors.orange),

                SizedBox(width: 5),

                Text("4.8", style: TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),

            const SizedBox(height: 20),

            // ============================================================
            // ABOUT
            // ============================================================
            const Text(
              "About",
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 8),

            const Text(
              "This is one of the best tourist destinations "
              "for weekend trips. Enjoy nature, viewpoints, "
              "local food, and unforgettable experiences.",
            ),

            const Spacer(),

            // ============================================================
            // PLAN MY TRIP BUTTON
            // ============================================================
            SizedBox(
              width: double.infinity,
              height: 55,

              child: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,

                    MaterialPageRoute(
                      builder: (_) => PlanTripScreen(
                        destination: destinationName,

                        trip: TripPlan(
                          fromCity: "",

                          destination: destinationName,

                          travelers: 1,

                          departureDate: DateTime.now(),

                          returnDate: DateTime.now().add(
                            const Duration(days: 1),
                          ),

                          transport: "Train",

                          hotel: "",

                          transportCost: 0,

                          hotelCost: 0,

                          activitiesCost: 0,

                          autoBooking: false,
                        ),
                      ),
                    ),
                  );
                },

                child: const Text(
                  "Plan My Trip",
                  style: TextStyle(fontSize: 18),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
