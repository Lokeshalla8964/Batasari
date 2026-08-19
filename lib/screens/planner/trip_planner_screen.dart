import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/trip_plan.dart';
import '../trip_results_screen.dart';

class TripPlannerScreen extends StatefulWidget {
  /// Pre-fills the destination when the planner is opened from a suggestion
  /// on the home screen.
  final String? initialDestination;

  /// True when the planner sits inside the home screen's tab bar, which
  /// already provides an app bar of its own.
  final bool embedded;

  const TripPlannerScreen({
    super.key,
    this.initialDestination,
    this.embedded = false,
  });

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

  final TextEditingController departureDateController = TextEditingController();

  final TextEditingController returnDateController = TextEditingController();

  static const List<String> destinationOptions = [
    "Goa",
    "Manali",
    "Kerala",
    "Ooty",
    "Jaipur",
    "Rishikesh",
  ];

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

  @override
  void initState() {
    super.initState();

    final initial = widget.initialDestination?.trim();
    if (initial == null || initial.isEmpty) return;

    if (destinationOptions.contains(initial)) {
      destination = initial;
    } else {
      destination = "Custom";
      customDestinationController.text = initial;
    }
  }

  @override
  void dispose() {
    customFromCityController.dispose();
    customDestinationController.dispose();
    budgetController.dispose();
    departureDateController.dispose();
    returnDateController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime date) => "${date.day}/${date.month}/${date.year}";

  Future<void> _selectDepartureDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: departureDate ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime(2035),
    );

    if (picked != null) {
      setState(() {
        departureDate = picked;
        departureDateController.text = _formatDate(picked);

        if (returnDate != null && returnDate!.isBefore(departureDate!)) {
          returnDate = null;
          returnDateController.clear();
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
      initialDate: returnDate ?? departureDate!,
      firstDate: departureDate!,
      lastDate: DateTime(2035),
    );

    if (picked != null) {
      setState(() {
        returnDate = picked;
        returnDateController.text = _formatDate(picked);
      });
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _generateTrip() {
    final from = fromCity == "Custom"
        ? customFromCityController.text.trim()
        : fromCity ?? "";

    final to = destination == "Custom"
        ? customDestinationController.text.trim()
        : destination ?? "";

    if (from.isEmpty) {
      _showMessage("Please choose the city you are travelling from.");
      return;
    }

    if (to.isEmpty) {
      _showMessage("Please choose a destination.");
      return;
    }

    final budget = int.tryParse(budgetController.text.trim()) ?? 0;
    if (budget <= 0) {
      _showMessage("Please enter a budget greater than 0.");
      return;
    }

    if (departureDate == null || returnDate == null) {
      _showMessage("Please pick both a departure and a return date.");
      return;
    }

    final plan = TripPlan(
      fromCity: from,
      destination: to,
      budget: budget.toString(),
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
    );

    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => TripResultsScreen(plan: plan)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(title: const Text("AI Trip Planner")),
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
              items: [
                for (final option in destinationOptions)
                  DropdownMenuItem(value: option, child: Text(option)),
                const DropdownMenuItem(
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
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(8),
              ],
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
            TextField(
              controller: departureDateController,
              readOnly: true,
              onTap: _selectDepartureDate,
              decoration: InputDecoration(
                labelText: "Departure Date",
                hintText: "Tap to pick a date",
                prefixIcon: const Icon(Icons.calendar_today),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Return Date
            TextField(
              controller: returnDateController,
              readOnly: true,
              onTap: _selectReturnDate,
              decoration: InputDecoration(
                labelText: "Return Date",
                hintText: "Tap to pick a date",
                prefixIcon: const Icon(Icons.event),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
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
                onPressed: _generateTrip,
              ),
            ),

            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }
}
