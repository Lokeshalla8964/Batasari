import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class TripHeaderCard extends StatelessWidget {
  final String destination;
  final String budget;
  final DateTime departureDate;
  final DateTime returnDate;

  const TripHeaderCard({
    super.key,
    required this.destination,
    required this.budget,
    required this.departureDate,
    required this.returnDate,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(16),
      elevation: 5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        padding: const EdgeInsets.all(20),
        width: double.infinity,
        child: Column(
          children: [
            const Icon(Icons.travel_explore, size: 60, color: AppTheme.primary),

            const SizedBox(height: 10),

            Text(
              destination,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 10),

            Text(
              "${departureDate.day}/${departureDate.month}/${departureDate.year}"
              " - "
              "${returnDate.day}/${returnDate.month}/${returnDate.year}",
            ),

            const SizedBox(height: 10),

            Text("Budget: ₹$budget", style: const TextStyle(fontSize: 18)),
          ],
        ),
      ),
    );
  }
}
