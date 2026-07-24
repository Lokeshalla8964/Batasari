import 'package:flutter/material.dart';
import '../trip_results_screen.dart';

class TripPlannerScreen extends StatefulWidget {
  const TripPlannerScreen({super.key});

  @override
  State<TripPlannerScreen> createState() => _TripPlannerScreenState();
}

class _TripPlannerScreenState extends State<TripPlannerScreen> {
  String? fromCity;
  String? destination;

  DateTime? departureDate;
  DateTime? returnDate;

  String tripType = "Solo";

  int adults = 1;
  int children = 0;
  int infants = 0;

  String stayPreference = "No Preference";
  String transportPreference = "Cheapest Available";
  String foodPreference = "No Preference";

  List<String> interests = [];

  final TextEditingController customFromCityController =
      TextEditingController();

  final TextEditingController customDestinationController =
      TextEditingController();

  final TextEditingController budgetController = TextEditingController();

  final List<String> interestOptions = [
    "🏖 Beaches",
    "🏔 Mountains",
    "🌿 Nature",
    "🥾 Trekking",
    "🛍 Shopping",
    "🎉 Nightlife",
    "🏛 Historical Places",
    "📸 Photography",
    "🍜 Food Tour",
    "🎢 Adventure",
    "🙏 Temples",
    "👨‍👩‍👧 Family Fun",
  ];

  Future<void> _selectDepartureDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime(2035),
    );

    if (picked != null) {
      setState(() {
        departureDate = picked;

        if (returnDate != null && returnDate!.isBefore(departureDate!)) {
          returnDate = null;
        }
      });
    }
  }

  Future<void> _selectReturnDate() async {
    if (departureDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Select departure date first")),
      );
      return;
    }

    final picked = await showDatePicker(
      context: context,
      initialDate: departureDate!,
      firstDate: departureDate!,
      lastDate: DateTime(2035),
    );

    if (picked != null) {
      setState(() {
        returnDate = picked;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("AI Trip Planner"), centerTitle: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Plan Your Perfect Trip ✈️",
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 8),

            const Text(
              "Tell us your budget. We'll build the best trip possible.",
              style: TextStyle(color: Colors.grey, fontSize: 15),
            ),

            const SizedBox(height: 30),
            // From (Departure City)
            DropdownButtonFormField<String>(
              initialValue: fromCity,
              decoration: InputDecoration(
                labelText: "From (Departure City)",
                prefixIcon: const Icon(Icons.my_location),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              items: const [
                DropdownMenuItem(value: "Hyderabad", child: Text("Hyderabad")),
                DropdownMenuItem(value: "Bengaluru", child: Text("Bengaluru")),
                DropdownMenuItem(value: "Chennai", child: Text("Chennai")),
                DropdownMenuItem(value: "Mumbai", child: Text("Mumbai")),
                DropdownMenuItem(value: "Delhi", child: Text("Delhi")),
                DropdownMenuItem(value: "Custom", child: Text("Custom")),
              ],
              onChanged: (value) {
                setState(() {
                  fromCity = value;
                });
              },
            ),

            const SizedBox(height: 20),

            if (fromCity == "Custom")
              TextField(
                controller: customFromCityController,
                decoration: InputDecoration(
                  labelText: "Enter Departure City",
                  prefixIcon: const Icon(Icons.location_city),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
              ),

            if (fromCity == "Custom") const SizedBox(height: 20),

            // Destination
            DropdownButtonFormField<String>(
             initialValue: destination,
              decoration: InputDecoration(
                labelText: "Destination",
                prefixIcon: const Icon(Icons.location_on),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              items: const [
                DropdownMenuItem(value: "Goa", child: Text("Goa")),
                DropdownMenuItem(value: "Manali", child: Text("Manali")),
                DropdownMenuItem(value: "Kerala", child: Text("Kerala")),
                DropdownMenuItem(value: "Ooty", child: Text("Ooty")),
                DropdownMenuItem(
                  value: "Custom",
                  child: Text("Custom Destination"),
                ),
              ],
              onChanged: (value) {
                setState(() {
                  destination = value;
                });
              },
            ),

            const SizedBox(height: 20),

            if (destination == "Custom")
              TextField(
                controller: customDestinationController,
                decoration: InputDecoration(
                  labelText: "Enter Destination",
                  prefixIcon: const Icon(Icons.edit_location_alt),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
              ),

            if (destination == "Custom") const SizedBox(height: 20),

            // Budget
            TextField(
              controller: budgetController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: "Budget",
                hintText: "Example: 7000",
                prefixText: "₹ ",
                prefixIcon: const Icon(Icons.currency_rupee),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
            ),

            const SizedBox(height: 20),
            // Departure Date
            GestureDetector(
              onTap: _selectDepartureDate,
              child: AbsorbPointer(
                child: TextFormField(
                  controller: TextEditingController(
                    text: departureDate == null
                        ? ""
                        : "${departureDate!.day}/${departureDate!.month}/${departureDate!.year}",
                  ),
                  decoration: InputDecoration(
                    labelText: "Departure Date",
                    prefixIcon: const Icon(Icons.calendar_today),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Return Date
            GestureDetector(
              onTap: _selectReturnDate,
              child: AbsorbPointer(
                child: TextFormField(
                  controller: TextEditingController(
                    text: returnDate == null
                        ? ""
                        : "${returnDate!.day}/${returnDate!.month}/${returnDate!.year}",
                  ),
                  decoration: InputDecoration(
                    labelText: "Return Date",
                    prefixIcon: const Icon(Icons.event),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Trip Type
            DropdownButtonFormField<String>(
              initialValue: tripType,
              decoration: InputDecoration(
                labelText: "Trip Type",
                prefixIcon: const Icon(Icons.luggage),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              items: const [
                DropdownMenuItem(value: "Solo", child: Text("👤 Solo")),
                DropdownMenuItem(value: "Couple", child: Text("❤️ Couple")),
                DropdownMenuItem(value: "Friends", child: Text("👥 Friends")),
                DropdownMenuItem(
                  value: "Family",
                  child: Text("👨‍👩‍👧 Family"),
                ),
              ],
              onChanged: (value) {
                setState(() {
                  tripType = value!;
                });
              },
            ),

            const SizedBox(height: 20),

            // Adults
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  "Adults",
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                Row(
                  children: [
                    IconButton(
                      onPressed: () {
                        if (adults > 1) {
                          setState(() {
                            adults--;
                          });
                        }
                      },
                      icon: const Icon(Icons.remove_circle),
                    ),
                    Text(
                      adults.toString(),
                      style: const TextStyle(fontSize: 18),
                    ),
                    IconButton(
                      onPressed: () {
                        setState(() {
                          adults++;
                        });
                      },
                      icon: const Icon(Icons.add_circle),
                    ),
                  ],
                ),
              ],
            ),

            const SizedBox(height: 15),

            // Children
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  "Children",
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                Row(
                  children: [
                    IconButton(
                      onPressed: () {
                        if (children > 0) {
                          setState(() {
                            children--;
                          });
                        }
                      },
                      icon: const Icon(Icons.remove_circle),
                    ),
                    Text(
                      children.toString(),
                      style: const TextStyle(fontSize: 18),
                    ),
                    IconButton(
                      onPressed: () {
                        setState(() {
                          children++;
                        });
                      },
                      icon: const Icon(Icons.add_circle),
                    ),
                  ],
                ),
              ],
            ),

            const SizedBox(height: 15),

            // Infants
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  "Infants",
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                Row(
                  children: [
                    IconButton(
                      onPressed: () {
                        if (infants > 0) {
                          setState(() {
                            infants--;
                          });
                        }
                      },
                      icon: const Icon(Icons.remove_circle),
                    ),
                    Text(
                      infants.toString(),
                      style: const TextStyle(fontSize: 18),
                    ),
                    IconButton(
                      onPressed: () {
                        setState(() {
                          infants++;
                        });
                      },
                      icon: const Icon(Icons.add_circle),
                    ),
                  ],
                ),
              ],
            ),

            const SizedBox(height: 20),
            // Stay Preference
            DropdownButtonFormField<String>(
              initialValue: stayPreference,
              decoration: InputDecoration(
                labelText: "Stay Preference",
                prefixIcon: const Icon(Icons.hotel),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              items: const [
                DropdownMenuItem(value: "Hostel", child: Text("🛏 Hostel")),
                DropdownMenuItem(value: "Homestay", child: Text("🏠 Homestay")),
                DropdownMenuItem(
                  value: "Budget Hotel",
                  child: Text("🏨 Budget Hotel"),
                ),
                DropdownMenuItem(
                  value: "3-Star Hotel",
                  child: Text("⭐⭐⭐ 3-Star Hotel"),
                ),
                DropdownMenuItem(
                  value: "4-Star Hotel",
                  child: Text("⭐⭐⭐⭐ 4-Star Hotel"),
                ),
                DropdownMenuItem(
                  value: "5-Star Hotel",
                  child: Text("⭐⭐⭐⭐⭐ 5-Star Hotel"),
                ),
                DropdownMenuItem(value: "Resort", child: Text("🏖 Resort")),
                DropdownMenuItem(
                  value: "No Preference",
                  child: Text("🤖 No Preference"),
                ),
              ],
              onChanged: (value) {
                setState(() {
                  stayPreference = value!;
                });
              },
            ),

            const SizedBox(height: 20),

            // Transport Preference
            DropdownButtonFormField<String>(
              initialValue: transportPreference,
              decoration: InputDecoration(
                labelText: "Transport Preference",
                prefixIcon: const Icon(Icons.directions_bus),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              items: const [
                DropdownMenuItem(value: "Bus", child: Text("🚌 Bus")),
                DropdownMenuItem(value: "Train", child: Text("🚆 Train")),
                DropdownMenuItem(value: "Flight", child: Text("✈️ Flight")),
                DropdownMenuItem(value: "Car", child: Text("🚗 Car")),
                DropdownMenuItem(
                  value: "Cheapest Available",
                  child: Text("💰 Cheapest Available"),
                ),
              ],
              onChanged: (value) {
                setState(() {
                  transportPreference = value!;
                });
              },
            ),

            const SizedBox(height: 20),

            // Food Preference
            DropdownButtonFormField<String>(
              initialValue: foodPreference,
              decoration: InputDecoration(
                labelText: "Food Preference",
                prefixIcon: const Icon(Icons.restaurant),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              items: const [
                DropdownMenuItem(value: "Veg", child: Text("🥗 Veg")),
                DropdownMenuItem(value: "Non-Veg", child: Text("🍗 Non-Veg")),
                DropdownMenuItem(value: "Vegan", child: Text("🌱 Vegan")),
                DropdownMenuItem(
                  value: "No Preference",
                  child: Text("🤖 No Preference"),
                ),
              ],
              onChanged: (value) {
                setState(() {
                  foodPreference = value!;
                });
              },
            ),

            const SizedBox(height: 25),

            const Text(
              "Interests",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 12),

            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: interestOptions.map((interest) {
                final selected = interests.contains(interest);

                return ChoiceChip(
                  label: Text(interest),
                  selected: selected,
                  onSelected: (value) {
                    setState(() {
                      if (value) {
                        interests.add(interest);
                      } else {
                        interests.remove(interest);
                      }
                    });
                  },
                );
              }).toList(),
            ),

            const SizedBox(height: 35),
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.auto_awesome),
                label: const Text(
                  "Generate AI Trip",
                  style: TextStyle(fontSize: 18),
                ),
                style: ElevatedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                onPressed: () {
                  if ((fromCity == null ||
                          (fromCity == "Custom" &&
                              customFromCityController.text.isEmpty)) ||
                      (destination == null ||
                          (destination == "Custom" &&
                              customDestinationController.text.isEmpty)) ||
                      budgetController.text.isEmpty ||
                      departureDate == null ||
                      returnDate == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("Please complete all required fields."),
                      ),
                    );
                    return;
                  }
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => TripResultsScreen(
                        fromCity: fromCity == "Custom"
                            ? customFromCityController.text
                            : fromCity!,
                        destination: destination == "Custom"
                            ? customDestinationController.text
                            : destination!,
                        budget: budgetController.text,
                        departureDate: departureDate!,
                        returnDate: returnDate!,
                        tripType: tripType,
                        adults: adults,
                        children: children,
                        infants: infants,
                        stayPreference: stayPreference,
                        transportPreference: transportPreference,
                        foodPreference: foodPreference,
                        interests: interests,
                      ),
                    ),
                  );
                },
              ),
            ),

            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }
}
