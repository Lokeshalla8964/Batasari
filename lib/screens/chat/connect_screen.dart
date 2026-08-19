import 'package:flutter/material.dart';

import '../../models/traveler_model.dart';
import '../connect/traveler_profile_screen.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final TextEditingController customCityController = TextEditingController();

  final TextEditingController customDestinationController =
      TextEditingController();

  // ============================================================
  // TRAVELERS
  // ============================================================

  final List<Traveler> travelers = [
    Traveler(
      id: "TC100001",
      username: "@rahul",
      name: "Rahul",
      fromCity: "Hyderabad",
      destination: "Goa",
      gender: "Male",
      about: "Love beaches and photography.",
      interests: ["Beaches", "Scuba Diving", "Photography"],
    ),
    Traveler(
      id: "TC100002",
      username: "@priya",
      name: "Priya",
      fromCity: "Hyderabad",
      destination: "Goa",
      gender: "Female",
      about: "Foodie and travel lover.",
      interests: ["Food", "Shopping", "Beach"],
    ),
    Traveler(
      id: "TC100003",
      username: "@arjun",
      name: "Arjun",
      fromCity: "Bangalore",
      destination: "Goa",
      gender: "Male",
      about: "Adventure enthusiast.",
      interests: ["Trekking", "Camping", "Photography"],
    ),
    Traveler(
      id: "TC100004",
      username: "@sneha",
      name: "Sneha",
      fromCity: "Khammam",
      destination: "Hyderabad",
      gender: "Female",
      about: "Weekend traveler.",
      interests: ["Food", "Movies"],
    ),
  ];

  List<Traveler> filteredTravelers = [];

  // ============================================================
  // FILTER VALUES
  // ============================================================

  String? selectedCity;
  String? selectedDestination;
  String selectedGender = "Everyone";

  final List<String> cities = [
    "Hyderabad",
    "Bangalore",
    "Chennai",
    "Mumbai",
    "Delhi",
    "Khammam",
    "Other",
  ];

  final List<String> destinations = [
    "Goa",
    "Manali",
    "Kerala",
    "Ooty",
    "Jaipur",
    "Hyderabad",
    "Other",
  ];

  // ============================================================
  // SEARCH TRAVELERS
  // ============================================================

  void searchTravelers() {
    FocusScope.of(context).unfocus();

    final String fromCity = selectedCity == "Other"
        ? customCityController.text.trim()
        : (selectedCity ?? "");

    final String destination = selectedDestination == "Other"
        ? customDestinationController.text.trim()
        : (selectedDestination ?? "");

    debugPrint("ConnectScreen: searching travelers");
    debugPrint("From City: $fromCity");
    debugPrint("Destination: $destination");
    debugPrint("Gender: $selectedGender");

    // ------------------------------------------------------------
    // VALIDATION
    // ------------------------------------------------------------

    if (fromCity.isEmpty || destination.isEmpty) {
      debugPrint("ConnectScreen: search validation failed");

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please select From City and Destination."),
          behavior: SnackBarBehavior.floating,
        ),
      );

      return;
    }

    if (fromCity.toLowerCase() == destination.toLowerCase()) {
      debugPrint("ConnectScreen: same city and destination");

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("From City and Destination cannot be the same."),
          behavior: SnackBarBehavior.floating,
        ),
      );

      return;
    }

    // ------------------------------------------------------------
    // FILTER
    // ------------------------------------------------------------

    setState(() {
      filteredTravelers = travelers.where((traveler) {
        final bool cityMatch =
            traveler.fromCity.toLowerCase() == fromCity.toLowerCase();

        final bool destinationMatch =
            traveler.destination.toLowerCase() == destination.toLowerCase();

        final bool genderMatch =
            selectedGender == "Everyone" ||
            traveler.gender.toLowerCase() == selectedGender.toLowerCase();

        return cityMatch && destinationMatch && genderMatch;
      }).toList();
    });

    debugPrint("ConnectScreen: ${filteredTravelers.length} traveler(s) found");
  }

  // ============================================================
  // OPEN TRAVELER PROFILE
  // ============================================================

  void openTravelerProfile(Traveler traveler) {
    debugPrint("ConnectScreen: opening profile for ${traveler.name}");

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TravelerProfileScreen(traveler: traveler),
      ),
    );
  }

  // ============================================================
  // CONNECT
  // ============================================================

  void connectWithTraveler(Traveler traveler) {
    debugPrint("ConnectScreen: connection request sent to ${traveler.name}");

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("Connection request sent to ${traveler.name}."),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ============================================================
  // DISPOSE
  // ============================================================

  @override
  void dispose() {
    customCityController.dispose();
    customDestinationController.dispose();

    super.dispose();
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Connect Travelers"), centerTitle: true),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            // ========================================================
            // TITLE
            // ========================================================
            const Text(
              "Find Travelers",
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 20),

            // ========================================================
            // FROM CITY
            // ========================================================
            DropdownButtonFormField<String>(
              initialValue: selectedCity,

              decoration: const InputDecoration(
                labelText: "From City",
                border: OutlineInputBorder(),
              ),

              items: cities.map((city) {
                return DropdownMenuItem<String>(value: city, child: Text(city));
              }).toList(),

              onChanged: (value) {
                if (value == null) {
                  return;
                }

                setState(() {
                  selectedCity = value;
                });

                debugPrint("ConnectScreen: From City = $value");
              },
            ),

            // ========================================================
            // CUSTOM FROM CITY
            // ========================================================
            if (selectedCity == "Other") ...[
              const SizedBox(height: 10),

              TextField(
                controller: customCityController,

                textCapitalization: TextCapitalization.words,

                decoration: const InputDecoration(
                  labelText: "Enter From City",
                  border: OutlineInputBorder(),
                ),
              ),
            ],

            const SizedBox(height: 16),

            // ========================================================
            // DESTINATION
            // ========================================================
            DropdownButtonFormField<String>(
              initialValue: selectedDestination,

              decoration: const InputDecoration(
                labelText: "Destination",
                border: OutlineInputBorder(),
              ),

              items: destinations.map((destination) {
                return DropdownMenuItem<String>(
                  value: destination,
                  child: Text(destination),
                );
              }).toList(),

              onChanged: (value) {
                if (value == null) {
                  return;
                }

                setState(() {
                  selectedDestination = value;
                });

                debugPrint("ConnectScreen: Destination = $value");
              },
            ),

            // ========================================================
            // CUSTOM DESTINATION
            // ========================================================
            if (selectedDestination == "Other") ...[
              const SizedBox(height: 10),

              TextField(
                controller: customDestinationController,

                textCapitalization: TextCapitalization.words,

                decoration: const InputDecoration(
                  labelText: "Enter Destination",
                  border: OutlineInputBorder(),
                ),
              ),
            ],

            const SizedBox(height: 16),

            // ========================================================
            // GENDER
            // ========================================================
            DropdownButtonFormField<String>(
              initialValue: selectedGender,

              decoration: const InputDecoration(
                labelText: "Gender",
                border: OutlineInputBorder(),
              ),

              items: const [
                DropdownMenuItem<String>(
                  value: "Everyone",
                  child: Text("Everyone"),
                ),
                DropdownMenuItem<String>(value: "Male", child: Text("Male")),
                DropdownMenuItem<String>(
                  value: "Female",
                  child: Text("Female"),
                ),
                DropdownMenuItem<String>(
                  value: "Prefer not to say",
                  child: Text("Prefer not to say"),
                ),
              ],

              onChanged: (value) {
                if (value == null) {
                  return;
                }

                setState(() {
                  selectedGender = value;
                });

                debugPrint("ConnectScreen: Gender = $value");
              },
            ),

            const SizedBox(height: 25),

            // ========================================================
            // SEARCH BUTTON
            // ========================================================
            SizedBox(
              width: double.infinity,
              height: 55,

              child: ElevatedButton.icon(
                onPressed: searchTravelers,

                icon: const Icon(Icons.search),

                label: const Text(
                  "Find Travelers",
                  style: TextStyle(fontSize: 16),
                ),
              ),
            ),

            const SizedBox(height: 30),

            // ========================================================
            // MATCHING TRAVELERS
            // ========================================================
            const Text(
              "Matching Travelers",
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 15),

            if (filteredTravelers.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),

                  child: Text(
                    "No travelers found.\n"
                    "Try another city or destination.",
                    textAlign: TextAlign.center,

                    style: TextStyle(fontSize: 16),
                  ),
                ),
              )
            else
              Column(
                children: filteredTravelers
                    .map((traveler) => _travelerCard(traveler))
                    .toList(),
              ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // TRAVELER CARD
  // ============================================================

  Widget _travelerCard(Traveler traveler) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),

      elevation: 4,

      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),

      child: Padding(
        padding: const EdgeInsets.all(16),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            // ========================================================
            // PROFILE HEADER
            // ========================================================
            ListTile(
              contentPadding: EdgeInsets.zero,

              leading: const CircleAvatar(
                radius: 28,

                child: Icon(Icons.person),
              ),

              title: Text(
                traveler.name,

                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),

              subtitle: Text(
                "${traveler.fromCity} → "
                "${traveler.destination}",
              ),
            ),

            const SizedBox(height: 10),

            // ========================================================
            // GENDER
            // ========================================================
            Text(
              "Gender: ${traveler.gender}",

              style: const TextStyle(fontWeight: FontWeight.w600),
            ),

            const SizedBox(height: 12),

            // ========================================================
            // ABOUT
            // ========================================================
            const Text(
              "About Me",

              style: TextStyle(fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 5),

            Text(traveler.about),

            const SizedBox(height: 15),

            // ========================================================
            // INTERESTS
            // ========================================================
            const Text(
              "Interests",

              style: TextStyle(fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 8),

            Wrap(
              spacing: 8,
              runSpacing: 8,

              children: traveler.interests.map((interest) {
                return Chip(label: Text(interest));
              }).toList(),
            ),

            const SizedBox(height: 20),

            // ========================================================
            // ACTION BUTTONS
            // ========================================================
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      openTravelerProfile(traveler);
                    },

                    child: const Text("View Profile"),
                  ),
                ),

                const SizedBox(width: 10),

                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      connectWithTraveler(traveler);
                    },

                    child: const Text("Connect"),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
