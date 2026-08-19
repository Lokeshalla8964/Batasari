import 'package:flutter/material.dart';
import '../../services/api_services.dart';
import '../../models/trip_plan_model.dart';
import '../trip_results_screen.dart';
import '../payment/add_passenger_screen.dart';
import '../transport/transport_selection_screen.dart';
import '../planner/hotel_selection_screen.dart';

class TripPlannerScreen extends StatefulWidget {
  const TripPlannerScreen({super.key});

  @override
  State<TripPlannerScreen> createState() => _TripPlannerScreenState();
}

class _TripPlannerScreenState extends State<TripPlannerScreen> {
  // ============================================================
  // BASIC TRIP DETAILS
  // ============================================================

  final TextEditingController fromController = TextEditingController();

  final TextEditingController destinationController = TextEditingController();

  DateTime? departureDate;
  DateTime? returnDate;

  // ============================================================
  // TRAVELLERS
  // ============================================================

  int adults = 1;
  int children = 0;
  int infants = 0;

  // ============================================================
  // PASSENGERS
  // ============================================================

  final List<Map<String, dynamic>> passengers = [];

  // ============================================================
  // TRIP TYPE
  // ============================================================

  String? tripType;

  // ============================================================
  // SERVICES
  // ============================================================

  bool needTransport = true;
  bool needHotel = true;
  bool needActivities = false;

  // ============================================================
  // ACTIVITIES
  // ============================================================

  final List<String> selectedInterests = [];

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

  // ============================================================
  // AI PLANNING
  // ============================================================

  bool aiPlanning = true;

  // ============================================================
  // SELECTED TRANSPORT
  // ============================================================

  Map<String, dynamic>? selectedTransport;

  // ============================================================
  // SELECTED HOTEL
  // ============================================================

  Map<String, dynamic>? selectedHotel;

  // ============================================================
  // SELECT DATES
  // ============================================================

  Future<void> selectDates() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime(2035),
      initialDateRange: departureDate != null && returnDate != null
          ? DateTimeRange(start: departureDate!, end: returnDate!)
          : null,
      builder: (context, child) {
        return Theme(
          data: Theme.of(
            context,
          ).copyWith(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue)),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );

    if (!mounted || picked == null) {
      return;
    }

    setState(() {
      departureDate = picked.start;
      returnDate = picked.end;
    });
  }

  // ============================================================
  // DATE FORMAT
  // ============================================================

  String formatDate(DateTime? date) {
    if (date == null) {
      return "";
    }

    return "${date.day}/${date.month}/${date.year}";
  }

  // ============================================================
  // TRIP DURATION
  // ============================================================

  int get tripDuration {
    if (departureDate == null || returnDate == null) {
      return 0;
    }

    final difference = returnDate!.difference(departureDate!).inDays;

    return difference + 1;
  }

  // ============================================================
  // TOTAL TRAVELLERS
  // ============================================================

  int get totalTravellers {
    return adults + children + infants;
  }

  // ============================================================
  // VALIDATION
  // ============================================================

  bool validateTrip() {
    if (fromController.text.trim().isEmpty) {
      showMessage("Please enter your starting city.");
      return false;
    }

    if (destinationController.text.trim().isEmpty) {
      showMessage("Please enter your destination.");
      return false;
    }

    if (fromController.text.trim().toLowerCase() ==
        destinationController.text.trim().toLowerCase()) {
      showMessage("Starting city and destination cannot be the same.");
      return false;
    }

    if (departureDate == null || returnDate == null) {
      showMessage("Please select your travel dates.");
      return false;
    }

    if (tripType == null) {
      showMessage("Please select your trip type.");
      return false;
    }

    if (needTransport && passengers.isEmpty) {
      showMessage("Please add passenger details before selecting transport.");
      return false;
    }

    return true;
  }

  // ============================================================
  // SNACKBAR
  // ============================================================

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  // ============================================================
  // ADD PASSENGER
  // ============================================================

  Future<void> addPassenger() async {
    if (passengers.length >= totalTravellers) {
      showMessage("You have already added details for all travellers.");
      return;
    }

    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (_) => const AddPassengerScreen()),
    );

    if (!mounted || result == null) {
      return;
    }

    setState(() {
      passengers.add(result);
    });

    showMessage("Passenger added successfully.");
  }

  // ============================================================
  // EDIT PASSENGER
  // ============================================================

  Future<void> editPassenger(int index) async {
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => AddPassengerScreen(passenger: passengers[index]),
      ),
    );

    if (!mounted || result == null) {
      return;
    }

    setState(() {
      passengers[index] = result;
    });

    showMessage("Passenger details updated.");
  }

  // ============================================================
  // DELETE PASSENGER
  // ============================================================

  void deletePassenger(int index) {
    final passenger = passengers[index];

    final firstName = passenger["firstName"]?.toString() ?? "";

    final lastName = passenger["lastName"]?.toString() ?? "";

    final name = "$firstName $lastName".trim();

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text("Remove Passenger"),
          content: Text(
            "Remove "
            "${name.isEmpty ? "this passenger" : name} "
            "from this trip?",
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext);

                setState(() {
                  passengers.removeAt(index);
                });

                showMessage("Passenger removed.");
              },
              child: const Text("Remove"),
            ),
          ],
        );
      },
    );
  }

  // ============================================================
  // CREATE TRIP
  // ============================================================

  Future<void> createTrip() async {
    // ----------------------------------------------------------
    // VALIDATE
    // ----------------------------------------------------------

    if (!validateTrip()) {
      return;
    }

    // ----------------------------------------------------------
    // RESET PREVIOUS SELECTIONS
    // ----------------------------------------------------------

    selectedTransport = null;
    selectedHotel = null;

    // ----------------------------------------------------------
    // CREATE TEMPORARY TRIP
    // ----------------------------------------------------------

    final trip = TripPlan(
      fromCity: fromController.text.trim(),
      destination: destinationController.text.trim(),
      travelers: totalTravellers,
      departureDate: departureDate!,
      returnDate: returnDate!,
      transport: "Not Selected",
      hotel: "Not Selected",
      transportCost: 0,
      hotelCost: 0,
      activitiesCost: 0,
      autoBooking: false,
    );

    // ==========================================================
    // ACTIVITIES
    // ==========================================================

    if (needActivities) {
      trip.activitiesCost = selectedInterests.isEmpty
          ? 0
          : 500.0 * totalTravellers * trip.tripDays;
    }

    // ==========================================================
    // STEP 1 — TRANSPORT
    // ==========================================================

    if (needTransport) {
      final transportResult = await Navigator.push<Map<String, dynamic>>(
        context,
        MaterialPageRoute(
          builder: (_) => TransportSelectionScreen(
            fromCity: trip.fromCity,
            destination: trip.destination,
            departureDate: trip.departureDate,
            returnDate: trip.returnDate,
            transportType: "Bus",
            passengerCount: totalTravellers,
          ),
        ),
      );

      if (!mounted || transportResult == null) {
        return;
      }

      // --------------------------------------------------------
      // SAVE TRANSPORT
      // --------------------------------------------------------

      selectedTransport = transportResult;

      final transport = transportResult["transport"];

      if (transport != null) {
        trip.transport = transport.operatorName;

        trip.transportCost = transport.price.toDouble() * totalTravellers;
      }

      showMessage("Transport added to your trip.");
    }

    // ==========================================================
    // STEP 2 — HOTEL
    // ==========================================================

    if (needHotel) {
      final hotelResult = await Navigator.push<Map<String, dynamic>>(
        context,
        MaterialPageRoute(builder: (_) => HotelSelectionScreen(trip: trip)),
      );

      if (!mounted || hotelResult == null) {
        return;
      }

      // --------------------------------------------------------
      // SAVE HOTEL
      // --------------------------------------------------------

      selectedHotel = hotelResult;

      final hotelName = hotelResult["name"]?.toString();

      final hotelTotal = hotelResult["totalPrice"];

      if (hotelName != null && hotelName.isNotEmpty) {
        trip.hotel = hotelName;
      }

      if (hotelTotal is num) {
        trip.hotelCost = hotelTotal.toDouble();
      }

      showMessage("Hotel added to your trip.");
    }

    // ==========================================================
    // STEP 3 — SAVE TRIP TO BACKEND
    // ==========================================================

    try {
      showMessage("Saving your trip...");

      debugPrint("==========================================");

      debugPrint("CONNECTING TO TRIPCONNECT BACKEND");

      debugPrint("==========================================");

      final backendResult = await ApiServices.createTrip(
        fromCity: trip.fromCity,
        destination: trip.destination,
        departureDate: trip.departureDate,
        returnDate: trip.returnDate,
        adults: adults,
        children: children,
        infants: infants,
        tripType: tripType!,
        transportPreference: needTransport ? trip.transport : "Not Selected",
        stayPreference: needHotel ? trip.hotel : "Not Selected",
        interests: selectedInterests,
      );

      debugPrint("==========================================");

      debugPrint("TRIP SAVED SUCCESSFULLY");

      debugPrint("BACKEND RESPONSE:");

      debugPrint(backendResult.toString());

      debugPrint("==========================================");
    } catch (e) {
      debugPrint("==========================================");

      debugPrint("BACKEND CONNECTION ERROR");

      debugPrint(e.toString());

      debugPrint("==========================================");

      if (!mounted) {
        return;
      }

      showMessage(
        "Could not save trip. "
        "Please make sure the backend is running.",
      );

      return;
    }

    // ==========================================================
    // STEP 4 — OPEN TRIP RESULTS
    // ==========================================================

    if (!mounted) {
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TripResultsScreen(
          fromCity: trip.fromCity,
          destination: trip.destination,
          departureDate: trip.departureDate,
          returnDate: trip.returnDate,
          tripType: tripType!,
          adults: adults,
          children: children,
          infants: infants,
          stayPreference: needHotel ? trip.hotel : "Not Selected",
          transportPreference: needTransport ? trip.transport : "Not Selected",
          interests: selectedInterests,
          selectedTransport: selectedTransport,
        ),
      ),
    );
  }

  // ============================================================
  // SECTION TITLE
  // ============================================================

  Widget sectionTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 5),
        Text(
          subtitle,
          style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
        ),
      ],
    );
  }

  // ============================================================
  // INPUT DECORATION
  // ============================================================

  InputDecoration inputDecoration({
    required String label,
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Colors.blue, width: 1.5),
      ),
    );
  }

  // ============================================================
  // TRAVELLER COUNTER
  // ============================================================

  Widget travellerCounter({
    required String title,
    required int value,
    required IconData icon,
    required VoidCallback onRemove,
    required VoidCallback onAdd,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Colors.blue.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: Colors.blue),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),

          IconButton(
            onPressed: onRemove,
            icon: const Icon(Icons.remove_circle_outline),
          ),

          SizedBox(
            width: 25,
            child: Text(
              value.toString(),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),

          IconButton(
            onPressed: onAdd,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SERVICE CARD
  // ============================================================

  Widget serviceCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: selected ? Colors.blue.withValues(alpha: 0.06) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? Colors.blue : Colors.grey.shade300,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: selected ? Colors.blue : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(
                icon,
                color: selected ? Colors.white : Colors.grey.shade700,
              ),
            ),

            const SizedBox(width: 13),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                  ),
                ],
              ),
            ),

            Icon(
              selected ? Icons.check_circle : Icons.circle_outlined,
              color: selected ? Colors.blue : Colors.grey,
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // AI PLANNING OPTION
  // ============================================================

  Widget aiPlanningOption() {
    return GestureDetector(
      onTap: () {
        setState(() {
          aiPlanning = !aiPlanning;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: aiPlanning
              ? Colors.blue.withValues(alpha: 0.06)
              : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: aiPlanning ? Colors.blue : Colors.grey.shade300,
            width: aiPlanning ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: aiPlanning
                    ? Colors.blue.withValues(alpha: 0.12)
                    : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.auto_awesome,
                color: aiPlanning ? Colors.blue : Colors.grey.shade600,
              ),
            ),

            const SizedBox(width: 14),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "AI Planning",
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 4),

                  Text(
                    "Let TripConnect organize "
                    "your journey around your "
                    "selected services.",
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 8),

            Icon(
              aiPlanning ? Icons.check_circle : Icons.circle_outlined,
              color: aiPlanning ? Colors.blue : Colors.grey,
              size: 25,
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // PASSENGER SECTION
  // ============================================================

  Widget passengerSection() {
    final bool allPassengersAdded = passengers.length >= totalTravellers;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        sectionTitle(
          "Passenger Details",
          "Add the details of the people travelling.",
        ),

        const SizedBox(height: 15),

        if (passengers.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: const Column(
              children: [
                Icon(Icons.person_add_alt_1, size: 35, color: Colors.grey),

                SizedBox(height: 8),

                Text(
                  "No passenger details added yet.",
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),

                SizedBox(height: 4),

                Text(
                  "Add passenger details once "
                  "and reuse them for bookings.",
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),

        if (passengers.isNotEmpty)
          ...passengers.asMap().entries.map((entry) {
            final index = entry.key;

            final passenger = entry.value;

            final firstName = passenger["firstName"]?.toString() ?? "";

            final lastName = passenger["lastName"]?.toString() ?? "";

            final phone = passenger["phone"]?.toString() ?? "";

            final fullName = "$firstName $lastName".trim();

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                children: [
                  const CircleAvatar(radius: 22, child: Icon(Icons.person)),

                  const SizedBox(width: 12),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fullName.isEmpty ? "Passenger" : fullName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),

                        const SizedBox(height: 3),

                        Text(
                          phone,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),

                  IconButton(
                    onPressed: () {
                      editPassenger(index);
                    },
                    icon: const Icon(Icons.edit_outlined, size: 20),
                  ),

                  IconButton(
                    onPressed: () {
                      deletePassenger(index);
                    },
                    icon: const Icon(Icons.delete_outline, size: 20),
                  ),
                ],
              ),
            );
          }),

        const SizedBox(height: 5),

        SizedBox(
          width: double.infinity,
          height: 50,
          child: OutlinedButton.icon(
            onPressed: allPassengersAdded ? null : addPassenger,
            icon: const Icon(Icons.person_add_alt_1),
            label: Text(
              allPassengersAdded
                  ? "All Passengers Added"
                  : passengers.isEmpty
                  ? "Add Passenger"
                  : "Add Another Passenger",
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,

      appBar: AppBar(
        title: const Text(
          "Create Your Trip",
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        centerTitle: true,
        elevation: 0,
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 35),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ==================================================
            // INTRO
            // ==================================================
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                  colors: [Colors.blue.shade50, Colors.white],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(color: Colors.blue.shade50),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Let's plan your journey ✈️",
                    style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
                  ),

                  SizedBox(height: 8),

                  Text(
                    "Tell TripConnect what "
                    "you need. You don't "
                    "have to book everything.",
                    style: TextStyle(color: Colors.black54, fontSize: 14),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 30),

            // ==================================================
            // WHERE
            // ==================================================
            sectionTitle(
              "Where are you going?",
              "Choose your starting point and destination.",
            ),

            const SizedBox(height: 16),

            TextField(
              controller: fromController,
              decoration: inputDecoration(
                label: "From",
                hint: "Example: Hyderabad",
                icon: Icons.my_location,
              ),
            ),

            const SizedBox(height: 14),

            TextField(
              controller: destinationController,
              decoration: inputDecoration(
                label: "Destination",
                hint: "Example: Goa",
                icon: Icons.location_on,
              ),
            ),

            const SizedBox(height: 28),

            // ==================================================
            // DATES
            // ==================================================
            sectionTitle(
              "When are you travelling?",
              "Select your complete travel period.",
            ),

            const SizedBox(height: 15),

            GestureDetector(
              onTap: selectDates,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(17),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 45,
                      height: 45,
                      decoration: BoxDecoration(
                        color: Colors.blue.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(
                        Icons.calendar_month,
                        color: Colors.blue,
                      ),
                    ),

                    const SizedBox(width: 13),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Travel Dates",
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),

                          const SizedBox(height: 5),

                          Text(
                            departureDate == null
                                ? "Select departure and return dates"
                                : "${formatDate(departureDate)} → "
                                      "${formatDate(returnDate)}",
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),

                          if (tripDuration > 0) ...[
                            const SizedBox(height: 4),
                            Text(
                              "$tripDuration "
                              "${tripDuration == 1 ? "day" : "days"} trip",
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.blue.shade700,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const Icon(
                      Icons.arrow_forward_ios,
                      size: 15,
                      color: Colors.grey,
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 28),

            // ==================================================
            // TRIP TYPE
            // ==================================================
            sectionTitle("What type of trip?", "Select one option."),

            const SizedBox(height: 15),

            DropdownButtonFormField<String>(
              initialValue: tripType,
              decoration: InputDecoration(
                labelText: "Trip Type",
                hintText: "Select one",
                prefixIcon: const Icon(Icons.luggage),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(color: Colors.grey.shade300),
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
                  tripType = value;
                });
              },
            ),

            const SizedBox(height: 28),

            // ==================================================
            // TRAVELLERS
            // ==================================================
            sectionTitle("Who's travelling?", "Add the number of people."),

            const SizedBox(height: 15),

            travellerCounter(
              title: "Adults",
              value: adults,
              icon: Icons.person,
              onRemove: () {
                if (adults > 1) {
                  setState(() {
                    adults--;
                  });
                }
              },
              onAdd: () {
                setState(() {
                  adults++;
                });
              },
            ),

            travellerCounter(
              title: "Children",
              value: children,
              icon: Icons.child_care,
              onRemove: () {
                if (children > 0) {
                  setState(() {
                    children--;
                  });
                }
              },
              onAdd: () {
                setState(() {
                  children++;
                });
              },
            ),

            travellerCounter(
              title: "Infants",
              value: infants,
              icon: Icons.baby_changing_station,
              onRemove: () {
                if (infants > 0) {
                  setState(() {
                    infants--;
                  });
                }
              },
              onAdd: () {
                setState(() {
                  infants++;
                });
              },
            ),

            const SizedBox(height: 28),

            // ==================================================
            // PASSENGERS
            // ==================================================
            passengerSection(),

            const SizedBox(height: 30),

            // ==================================================
            // SERVICES
            // ==================================================
            sectionTitle(
              "What do you need?",
              "Select only the services you want from TripConnect.",
            ),

            const SizedBox(height: 15),

            serviceCard(
              title: "Transport",
              subtitle: "Bus, train, flight, car/cab or other",
              icon: Icons.directions_bus,
              selected: needTransport,
              onTap: () {
                setState(() {
                  needTransport = !needTransport;
                });
              },
            ),

            serviceCard(
              title: "Hotels & Stay",
              subtitle: "Hotels, hostels, homestays and resorts",
              icon: Icons.hotel,
              selected: needHotel,
              onTap: () {
                setState(() {
                  needHotel = !needHotel;
                });
              },
            ),

            serviceCard(
              title: "Activities",
              subtitle: "Places, experiences, tours and adventures",
              icon: Icons.local_activity,
              selected: needActivities,
              onTap: () {
                setState(() {
                  needActivities = !needActivities;
                });
              },
            ),

            // ==================================================
            // ACTIVITIES
            // ==================================================
            if (needActivities) ...[
              const SizedBox(height: 25),

              sectionTitle("What do you enjoy?", "Choose anything you enjoy."),

              const SizedBox(height: 15),

              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: interestOptions.map((interest) {
                  final selected = selectedInterests.contains(interest);

                  return FilterChip(
                    label: Text(interest, style: const TextStyle(fontSize: 12)),
                    selected: selected,
                    onSelected: (value) {
                      setState(() {
                        if (value) {
                          if (!selectedInterests.contains(interest)) {
                            selectedInterests.add(interest);
                          }
                        } else {
                          selectedInterests.remove(interest);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
            ],

            const SizedBox(height: 30),

            // ==================================================
            // AI PLANNING
            // ==================================================
            sectionTitle(
              "How would you like to plan?",
              "Choose how much help you want from TripConnect.",
            ),

            const SizedBox(height: 15),

            aiPlanningOption(),

            const SizedBox(height: 10),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 19,
                    color: Colors.grey.shade600,
                  ),

                  const SizedBox(width: 9),

                  Expanded(
                    child: Text(
                      "AI Planning is selected "
                      "by default. Turn it off "
                      "if you want to plan your "
                      "trip manually.",
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 25),

            // ==================================================
            // SUMMARY
            // ==================================================
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Your TripConnect plan",
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 12),

                  Text(
                    "${fromController.text.trim().isEmpty ? "Starting point" : fromController.text.trim()} → "
                    "${destinationController.text.trim().isEmpty ? "Destination" : destinationController.text.trim()}",
                  ),

                  const SizedBox(height: 7),

                  Text(
                    departureDate == null
                        ? "Travel dates not selected"
                        : "${formatDate(departureDate)} → "
                              "${formatDate(returnDate)}"
                              " • $tripDuration "
                              "${tripDuration == 1 ? "day" : "days"}",
                  ),

                  const SizedBox(height: 7),

                  Text(
                    "Passengers: "
                    "${passengers.length}/"
                    "$totalTravellers",
                  ),

                  const SizedBox(height: 7),

                  Text(
                    "Planning: "
                    "${aiPlanning ? "AI Planning" : "Manual Planning"}",
                  ),

                  const SizedBox(height: 7),

                  Text(
                    "Services: "
                    "${selectedServicesText()}",
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),

            // ==================================================
            // CREATE BUTTON
            // ==================================================
            SizedBox(
              width: double.infinity,
              height: 58,
              child: ElevatedButton.icon(
                onPressed: createTrip,
                icon: Icon(aiPlanning ? Icons.auto_awesome : Icons.edit_note),
                label: Text(
                  aiPlanning
                      ? "Create AI Trip"
                      : "Continue with Manual Planning",
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 15),

            Center(
              child: Text(
                aiPlanning
                    ? "TripConnect will build your plan around your selected services."
                    : "You stay in control. Choose your services yourself.",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // SELECTED SERVICES
  // ============================================================

  String selectedServicesText() {
    final services = <String>[];

    if (needTransport) {
      services.add("Transport");
    }

    if (needHotel) {
      services.add("Hotel");
    }

    if (needActivities) {
      services.add("Activities");
    }

    if (services.isEmpty) {
      return "Nothing selected";
    }

    return services.join(", ");
  }

  // ============================================================
  // DISPOSE
  // ============================================================

  @override
  void dispose() {
    fromController.dispose();
    destinationController.dispose();
    super.dispose();
  }
}
