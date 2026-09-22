import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class MyTripsScreen extends StatelessWidget {
  final String fromCity;
  final String destination;
  final String travelDate;
  final int passengers;
  final double amount;
  final String bookingId;

  const MyTripsScreen({
    super.key,
    required this.fromCity,
    required this.destination,
    required this.travelDate,
    required this.passengers,
    required this.amount,
    required this.bookingId,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("My Trips"), centerTitle: true),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),

        child: Card(
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),

          child: Padding(
            padding: const EdgeInsets.all(18),

            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                Row(
                  children: [
                    const Icon(Icons.flight_takeoff, color: AppTheme.primary),

                    const SizedBox(width: 10),

                    Expanded(
                      child: Text(
                        destination,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),

                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),

                      decoration: BoxDecoration(
                        color: Colors.green.shade100,
                        borderRadius: BorderRadius.circular(20),
                      ),

                      child: const Text(
                        "Confirmed",
                        style: TextStyle(
                          color: Colors.green,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.location_on),
                  title: const Text("From"),
                  subtitle: Text(fromCity),
                ),

                ListTile(
                  leading: const Icon(Icons.calendar_today),
                  title: const Text("Travel Date"),
                  subtitle: Text(travelDate),
                ),

                ListTile(
                  leading: const Icon(Icons.people),
                  title: const Text("Passengers"),
                  subtitle: Text("$passengers"),
                ),

                ListTile(
                  leading: const Icon(Icons.currency_rupee),
                  title: const Text("Amount Paid"),
                  subtitle: Text("₹${amount.toStringAsFixed(0)}"),
                ),

                ListTile(
                  leading: const Icon(Icons.confirmation_number),
                  title: const Text("Booking ID"),
                  subtitle: Text(bookingId),
                ),

                const SizedBox(height: 20),

                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.receipt_long),
                    label: const Text(
                      "View Ticket",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text("Ticket Screen will be added next."),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.popUntil(context, (route) => route.isFirst);
        },
        icon: const Icon(Icons.add),
        label: const Text("Book Another Trip"),
      ),
    );
  }
}
