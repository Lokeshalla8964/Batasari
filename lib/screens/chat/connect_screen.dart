import 'package:flutter/material.dart';

import '../../models/traveler_model.dart';
import '../connect/traveler_profile_screen.dart';
import '../../services/connection_service.dart';
import '../../services/premium_gate.dart';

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

  // Empty until a real traveller directory exists. This used to be a
  // hardcoded list of invented people (name, age, destination, dates)
  // that the UI presented as real travellers you could connect with -
  // tapping through led to a profile for someone who does not exist.
  // The filters and the rest of this screen stay, ready for real rows.
  final List<Traveler> travelers = const [];

  List<Traveler> filteredTravelers = [];

  // ============================================================
  // FILTER VALUES
  // ============================================================

  String? selectedCity;
  String? selectedDestination;
  String selectedGender = "Everyone";

  /// How many connection requests a free account has left. Null once
  /// premium, which has no cap.
  int? connectionsLeft;

  bool isPremium = false;

  @override
  void initState() {
    super.initState();
    _loadLimits();
  }

  Future<void> _loadLimits() async {
    await PremiumGate.refresh();

    final left = await ConnectionService.remaining();

    if (!mounted) {
      return;
    }

    setState(() {
      isPremium = PremiumGate.isPremium;
      connectionsLeft = left;
    });
  }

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

  Future<void> connectWithTraveler(Traveler traveler) async {
    // Free accounts get a limited number of introductions; premium
    // removes the cap. Checked before sending rather than after, so
    // nobody is told their request went out when it did not.
    if (!await ConnectionService.canConnect()) {
      if (!mounted) {
        return;
      }

      await PremiumGate.require(
        context,
        feature: "unlimited connections",
        benefit:
            "Free accounts can connect with "
            "${PremiumGate.freeConnectionLimit} travellers. Premium members "
            "can reach out to everyone heading their way, with no limit.",
      );

      await _loadLimits();

      return;
    }

    await ConnectionService.record();

    if (!mounted) {
      return;
    }

    await _loadLimits();

    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("Connection request sent to ${traveler.name}."),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }


  // ============================================================
  // HERO
  // ============================================================

  /// The screen's header, styled to match Batasari Premium - this is
  /// a paid-tier feature, and it should look like one rather than
  /// like a plain form.
  ///
  /// Also carries the honest count of what a free account has left,
  /// so the limit is visible before someone runs into it rather than
  /// being sprung on them at the moment they try to connect.
  Widget _connectHero() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF132A4C), Color(0xFF25406B)],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.groups_outlined,
                  color: Color(0xFFDB8A3A),
                  size: 22,
                ),
              ),

              const SizedBox(width: 12),

              const Expanded(
                child: Text(
                  "Find travel companions",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),

              if (isPremium)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDB8A3A),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    "PREMIUM",
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 10),

          Text(
            "Travelling the same route as someone else? Share the "
            "journey and split the cost.",
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              fontSize: 13,
              height: 1.5,
            ),
          ),

          const SizedBox(height: 16),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Row(
              children: [
                Icon(
                  isPremium ? Icons.all_inclusive : Icons.info_outline,
                  size: 16,
                  color: const Color(0xFFDB8A3A),
                ),

                const SizedBox(width: 8),

                Expanded(
                  child: Text(
                    isPremium
                        ? "Unlimited connections with Premium."
                        : connectionsLeft == null
                        ? "Free accounts get "
                              "${PremiumGate.freeConnectionLimit} connections."
                        : "$connectionsLeft of "
                              "${PremiumGate.freeConnectionLimit} free "
                              "connections left.",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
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
            _connectHero(),

            const SizedBox(height: 22),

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
