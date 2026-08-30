import 'package:flutter/material.dart';
import 'package:batasari/screens/trip/my_trips_screen.dart';

class PaymentSuccessScreen extends StatelessWidget {
  final double amount;
  final String paymentMethod;

  final String fromCity;
  final String destination;
  final DateTime departureDate;
  final DateTime returnDate;
  final int totalPassengers;

  const PaymentSuccessScreen({
    super.key,
    required this.amount,
    required this.paymentMethod,
    required this.fromCity,
    required this.destination,
    required this.departureDate,
    required this.returnDate,
    required this.totalPassengers,
  });

  @override
  Widget build(BuildContext context) {
    final bookingId =
        "TC${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}";

    return Scaffold(
      appBar: AppBar(
        title: const Text("Payment Successful"),
        centerTitle: true,
        automaticallyImplyLeading: false,
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),

        child: Column(
          children: [
            const SizedBox(height: 20),

            const CircleAvatar(
              radius: 45,
              backgroundColor: Colors.green,
              child: Icon(Icons.check, color: Colors.white, size: 55),
            ),

            const SizedBox(height: 20),

            const Text(
              "Payment Successful",
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: Colors.green,
              ),
            ),

            const SizedBox(height: 10),

            const Text(
              "Your trip has been booked successfully.",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16),
            ),

            const SizedBox(height: 30),

            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),

              child: Padding(
                padding: const EdgeInsets.all(18),

                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.confirmation_number),
                      title: const Text("Booking ID"),
                      subtitle: Text(bookingId),
                    ),

                    const Divider(),

                    ListTile(
                      leading: const Icon(Icons.currency_rupee),
                      title: const Text("Amount Paid"),
                      subtitle: Text("₹${amount.toStringAsFixed(0)}"),
                    ),

                    const Divider(),

                    ListTile(
                      leading: const Icon(Icons.payment),
                      title: const Text("Payment Method"),
                      subtitle: Text(paymentMethod),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 40),
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.card_travel),
                label: const Text(
                  "View My Trips",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                onPressed: () {
                  // Replace with MyTripsScreen after we create it
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MyTripsScreen(
                        fromCity: fromCity,
                        destination: destination,
                        travelDate:
                            "${departureDate.day}/${departureDate.month}/${departureDate.year}",
                        passengers: totalPassengers,
                        amount: amount,
                        bookingId: bookingId,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 15),

            SizedBox(
              width: double.infinity,
              height: 55,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.home),
                label: const Text(
                  "Back to Home",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                onPressed: () {
                  Navigator.popUntil(context, (route) => route.isFirst);
                },
              ),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
