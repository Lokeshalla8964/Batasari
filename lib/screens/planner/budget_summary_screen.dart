import 'package:flutter/material.dart';

import '../../models/trip_plan_model.dart';
import '../../widgets/budget_bar.dart';
import '../../widgets/book_bus_sheet.dart';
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

            // This used to be "Proceed to Payment", which charged the
            // full estimated total through Razorpay and returned a PDF
            // with a booking reference on it.
            //
            // Nothing was booked by that. Bus fares here are
            // demonstration data - ZuelPay, the only aggregator wired
            // up, is unreachable and charges for API access - and the
            // hotels come from a bundled list, not from any system that
            // can hold a room. So the money was real and the booking
            // was not: a traveller who paid and turned up at the bus
            // stand had no seat, and the reference on their PDF matched
            // nothing at any operator.
            //
            // Until there is inventory Batasari can actually sell, the
            // honest version of this screen is a plan and a route to
            // the people who can sell it.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: AppTheme.line),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Book your trip",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                    ),
                  ),

                  const SizedBox(height: 6),

                  const Text(
                    "Batasari plans the trip and splits the cost - it "
                    "does not sell the tickets. The figures above are "
                    "estimates; book each part with the operator and "
                    "the real prices are theirs.",
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: AppTheme.muted,
                    ),
                  ),

                  const SizedBox(height: 14),

                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.directions_bus, size: 20),
                      label: const Text(
                        "Book the bus",
                        style: TextStyle(fontSize: 15),
                      ),
                      onPressed: () {
                        BookBusSheet.show(
                          context,
                          fromCity: trip.fromCity,
                          destination: trip.destination,
                          departureDate: trip.departureDate,
                        );
                      },
                    ),
                  ),
                ],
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
