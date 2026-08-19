import 'package:flutter/material.dart';

import 'hotel_selection_screen.dart';
import '../../models/trip_plan_model.dart';

class PlanTripScreen extends StatefulWidget {
  final TripPlan trip;
  final String destination;

  const PlanTripScreen({
    super.key,
    required this.trip,
    required this.destination,
  });

  @override
  State<PlanTripScreen> createState() => _PlanTripScreenState();
}

class _PlanTripScreenState extends State<PlanTripScreen> {
  DateTime? selectedDate;

  int travelers = 1;

  String transport = "Train";

  String stay = "Hotel";

  bool autoBooking = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Plan Your Trip"), centerTitle: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.destination,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 25),

            const Text(
              "Travel Date",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 10),

            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
              tileColor: Colors.grey.shade100,
              leading: const Icon(Icons.calendar_month),
              title: Text(
                selectedDate == null
                    ? "Choose Date"
                    : "${selectedDate!.day}/${selectedDate!.month}/${selectedDate!.year}",
              ),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  firstDate: DateTime.now(),
                  lastDate: DateTime(2030),
                  initialDate: DateTime.now(),
                );

                if (picked != null) {
                  setState(() {
                    selectedDate = picked;
                  });
                }
              },
            ),

            const SizedBox(height: 25),

            const Text(
              "Number of Travelers",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 10),

            Row(
              children: [
                IconButton(
                  onPressed: () {
                    if (travelers > 1) {
                      setState(() {
                        travelers--;
                      });
                    }
                  },
                  icon: const Icon(Icons.remove_circle, size: 32),
                ),

                Text(
                  travelers.toString(),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                IconButton(
                  onPressed: () {
                    setState(() {
                      travelers++;
                    });
                  },
                  icon: const Icon(Icons.add_circle, size: 32),
                ),
              ],
            ),
            const SizedBox(height: 25),

            const Text(
              "Transport",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 10),

            DropdownButtonFormField<String>(
              initialValue: transport,
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.grey.shade100,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              items: const [
                DropdownMenuItem(value: "Train", child: Text("🚆 Train")),
                DropdownMenuItem(value: "Bus", child: Text("🚌 Bus")),
                DropdownMenuItem(
                  value: "Rental Car",
                  child: Text("🚗 Rental Car"),
                ),
                DropdownMenuItem(
                  value: "Self Drive",
                  child: Text("🚘 Self Drive"),
                ),
                DropdownMenuItem(value: "Bike", child: Text("🏍 Bike")),
              ],
              onChanged: (value) {
                setState(() {
                  transport = value!;
                });
              },
            ),

            const SizedBox(height: 25),

            const Text(
              "Stay",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 10),

            DropdownButtonFormField<String>(
              initialValue: stay,
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.grey.shade100,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              items: const [
                DropdownMenuItem(value: "Hotel", child: Text("🏨 Hotel")),
                DropdownMenuItem(value: "Resort", child: Text("🌴 Resort")),
                DropdownMenuItem(value: "Homestay", child: Text("🏡 Homestay")),
                DropdownMenuItem(value: "Camping", child: Text("🏕 Camping")),
              ],
              onChanged: (value) {
                setState(() {
                  stay = value!;
                });
              },
            ),

            const SizedBox(height: 25),

            SwitchListTile(
              value: autoBooking,
              title: const Text(
                "Auto Booking",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text(
                "Automatically choose the lowest-priced booking options",
              ),
              secondary: const Icon(Icons.auto_mode),
              onChanged: (value) {
                setState(() {
                  autoBooking = value;
                });
              },
            ),
            const SizedBox(height: 25),

            Card(
              elevation: 3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Trip Summary",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 12),

                    Text("📍 Destination : ${widget.destination}"),
                    Text("👥 Travelers : $travelers"),
                    Text("🚆 Transport : $transport"),
                    Text("🏨 Stay : $stay"),
                    Text(
                      "🤖 Auto Booking : ${autoBooking ? "Enabled" : "Disabled"}",
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 30),

            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton(
                onPressed: () {
                  widget.trip.travelers = travelers;
                  widget.trip.travelDate = selectedDate;
                  widget.trip.transport = transport;
                  widget.trip.autoBooking = autoBooking;

                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => HotelSelectionScreen(trip: widget.trip),
                    ),
                  );
                },
                child: const Text("Continue", style: TextStyle(fontSize: 18)),
              ),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
