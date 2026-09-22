import 'package:flutter/material.dart';

import '../../models/trip_plan_model.dart';
import '../../widgets/budget_bar.dart';
import '../../routing/route_names.dart';
import 'payment_screen.dart';
import '../../theme/app_theme.dart';

class BudgetSummaryScreen extends StatelessWidget {
  final TripPlan trip;

  const BudgetSummaryScreen({super.key, required this.trip});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Trip Summary"), centerTitle: true),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            const Text(
              "Your Trip Plan",
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 16),

            // Sits above the breakdown so the traveller sees where
            // they stand against their own number before reading the
            // line items.
            BudgetBar(trip: trip),

            SizedBox(height: trip.hasBudget ? 16 : 4),

            Card(
              elevation: 3,

              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),

              child: Padding(
                padding: const EdgeInsets.all(16),

                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Row(
                      children: [
                        const Icon(Icons.place, color: AppTheme.primary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            "Destination : ${trip.destination}",
                            style: const TextStyle(fontSize: 16),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    Row(
                      children: [
                        const Icon(Icons.calendar_month, color: Colors.green),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            "Departure Date • "
                            "${trip.departureDate.day}/"
                            "${trip.departureDate.month}/"
                            "${trip.departureDate.year}",
                            style: const TextStyle(fontSize: 16),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    Row(
                      children: [
                        const Icon(Icons.people, color: Colors.orange),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            "Travelers : ${trip.travelers}",
                            style: const TextStyle(fontSize: 16),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    Row(
                      children: [
                        const Icon(
                          Icons.directions_transit,
                          color: Colors.purple,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            "Transport : ${trip.transport}",
                            style: const TextStyle(fontSize: 16),
                          ),
                        ),
                      ],
                    ),

                    // Hotel rows are hidden while hotels are pulled out
                    // of the app: with nothing to select, they only ever
                    // read "Not Selected" and "Rs.0.0 / Night", which
                    // looks like something failed rather than something
                    // that was never offered. The rows come back with
                    // hotels.
                    if (trip.hotelCost > 0) ...[
                      const SizedBox(height: 12),

                      Row(
                        children: [
                          const Icon(Icons.hotel, color: Colors.red),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              "Hotel : ${trip.hotel}",
                              style: const TextStyle(fontSize: 16),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 12),

                      Row(
                        children: [
                          const Icon(Icons.currency_rupee, color: Colors.green),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              "Hotel Cost : ₹${trip.hotelCost} / Night",
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 25),

            const Text(
              "Important Information",
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 10),

            Card(
              color: Colors.amber.shade50,
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  "• Some nearby attractions may charge an entry fee.\n\n"
                  "• Activity charges (if any) are collected directly by the venue/operator.\n\n"
                  "• Hotel prices may change depending on availability.",
                  style: TextStyle(fontSize: 15),
                ),
              ),
            ),

            const SizedBox(height: 30),
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.payment),
                label: const Text(
                  "Proceed to Payment",
                  style: TextStyle(fontSize: 18),
                ),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      settings: const RouteSettings(name: kPaymentRouteName),
                      builder: (_) => PaymentScreen(trip: trip),
                    ),
                  );
                },
              ),
            ),

            const SizedBox(height: 20),

            Center(
              child: Text(
                "Thank you for choosing Batasari ❤️",
                style: TextStyle(
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.w500,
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
