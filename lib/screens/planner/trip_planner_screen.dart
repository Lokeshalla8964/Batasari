import 'package:flutter/material.dart';
import '../../services/api_services.dart';
import '../../services/trip_store.dart';
import '../../models/trip_plan_model.dart';
import '../../models/passenger_model.dart';
import '../../models/transport_model.dart';
import '../../models/nearby_place_model.dart';
import '../../routing/route_names.dart';
import '../../widgets/passenger_card.dart';
import 'nearby_places_screen.dart';
import '../trip_results_screen.dart';
import '../payment/add_passenger_screen.dart';
import '../transport/transport_selection_screen.dart';
import '../planner/hotel_selection_screen.dart';
import '../../widgets/place_autocomplete_field.dart';

class TripPlannerScreen extends StatefulWidget {
  /// Pre-fills the destination field, used when arriving from a
  /// destination page in Explore.
  final String? initialDestination;

  const TripPlannerScreen({super.key, this.initialDestination});

  @override
  State<TripPlannerScreen> createState() => _TripPlannerScreenState();
}

class _TripPlannerScreenState extends State<TripPlannerScreen> {
  // ============================================================
  // BASIC TRIP DETAILS
  // ============================================================

  final TextEditingController fromController = TextEditingController();
  final TextEditingController destinationController = TextEditingController();

  @override
  void initState() {
    super.initState();

    final preset = widget.initialDestination;

    if (preset != null && preset.trim().isNotEmpty) {
      destinationController.text = preset.trim();
    }
  }

  DateTime? departureDate;
  DateTime? returnDate;

  // ============================================================
  // TRAVELLERS
  // ============================================================

  int adults = 1;
  int children = 0;

  // ============================================================
  // PASSENGERS
  // ============================================================

  final List<Passenger> passengers = [];

  // ============================================================
  // TRANSPORT MODE
  // ============================================================

  // Defaults to Bus, which is what the app hardcoded before the
  // chooser existed - so behaviour is unchanged for anyone who
  // ignores it.
  TransportMode selectedMode = TransportMode.bus;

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

  /// Places chosen on NearbyPlacesScreen. Kept here so re-entering
  /// the screen preserves the selection.
  final List<NearbyPlace> selectedPlaces = [];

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
    return adults + children;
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
      showMessage(
        "Please add passenger details for your ${selectedMode.label} booking.",
      );
      return false;
    }

    // A hotel is booked in somebody's name too, so a stay-only trip
    // still needs at least the guest details - it just does not need
    // the ticket-specific fields a transport booking asks for.
    if (!needTransport && needHotel && passengers.isEmpty) {
      showMessage("Please add guest details for your hotel booking.");
      return false;
    }

    // Catches the case where the user filled the form in for one
    // transport and then switched mode - those passengers are
    // missing the fields the new mode requires.
    if (needTransport &&
        passengers.any((p) => p.needsUpdateFor(selectedMode))) {
      showMessage(
        "Some passenger details were entered for a different transport. "
        "Please update them.",
      );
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
  // TRANSPORT MODE
  // ============================================================

  void onModeChanged(TransportMode mode) {
    if (mode == selectedMode) return;

    setState(() {
      selectedMode = mode;
    });

    // Deliberately keep the existing passengers and their old
    // per-mode fields. Clearing them would throw away the user's
    // typing, and keeping them means switching back restores the
    // data for free. validateTrip() blocks Create until they are
    // reviewed.
    if (passengers.isNotEmpty) {
      showMessage(
        "Transport changed to ${mode.label}. Please review passenger details.",
      );
    }
  }

  // ============================================================
  // ADD PASSENGER
  // ============================================================

  Future<void> addPassenger() async {
    if (passengers.length >= totalTravellers) {
      showMessage("You have already added details for all travellers.");
      return;
    }

    final result = await Navigator.push<Passenger>(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: kPaymentRouteName),
        builder: (_) => AddPassengerScreen(
          mode: needTransport ? selectedMode : TransportMode.none,
          passengerNumber: passengers.length + 1,
        ),
      ),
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
    final result = await Navigator.push<Passenger>(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: kPaymentRouteName),
        builder: (_) => AddPassengerScreen(
          mode: needTransport ? selectedMode : TransportMode.none,
          passenger: passengers[index],
          passengerNumber: index + 1,
        ),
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
    final name = passengers[index].fullName;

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
      // No budget is collected any more - the field was removed from
      // Create Trip, so every plan is "no budget set". BudgetBar
      // renders nothing when this is null.
      budget: null,
      autoBooking: false,
    );

    // ==========================================================
    // ACTIVITIES
    // ==========================================================

    // activitiesCost is set in STEP 3 from the places the user
    // actually picks. It used to be a flat 500 per traveller per day
    // regardless of selection, which meant choosing one interest cost
    // the same as choosing twelve.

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
            transportType: selectedMode.label,
            passengerCount: totalTravellers,
            passengers: passengers,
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

      // --------------------------------------------------------
      // BACK-FILL BOARDING / DROPPING POINT
      // --------------------------------------------------------
      //
      // The point is chosen once for the whole booking (everyone on
      // one ticket boards at the same stop), so copy it onto every
      // passenger rather than asking each of them for it.

      final boarding = transportResult["selectedBoardingPoint"];

      final dropping = transportResult["selectedDroppingPoint"];

      if (boarding != null || dropping != null) {
        setState(() {
          for (int i = 0; i < passengers.length; i++) {
            passengers[i] = passengers[i].copyWith(
              boardingPointName: boarding is BoardingPoint
                  ? boarding.name
                  : null,
              boardingPointTime: boarding is BoardingPoint
                  ? boarding.time
                  : null,
              droppingPointName: dropping is DroppingPoint
                  ? dropping.name
                  : null,
              droppingPointTime: dropping is DroppingPoint
                  ? dropping.time
                  : null,
            );
          }
        });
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
    // STEP 3 — ACTIVITIES
    // ==========================================================

    if (needActivities) {
      final placesResult = await Navigator.push<List<NearbyPlace>>(
        context,
        MaterialPageRoute(
          builder: (_) => NearbyPlacesScreen(
            destinationName: trip.destination,
            travellers: totalTravellers,
            initialSelection: selectedPlaces,
          ),
        ),
      );

      if (!mounted) return;

      if (placesResult != null) {
        setState(() {
          selectedPlaces
            ..clear()
            ..addAll(placesResult);
        });

        // Real entry fees for what was chosen, rather than a flat
        // estimate. Most places are free, so this is often 0.
        trip.activitiesCost = selectedPlaces
            .fold<int>(0, (sum, p) => sum + p.costFor(totalTravellers))
            .toDouble();

        if (selectedPlaces.isNotEmpty) {
          showMessage(
            "${selectedPlaces.length} "
            "${selectedPlaces.length == 1 ? "activity" : "activities"} "
            "added to your trip.",
          );
        }
      }
    }

    // ==========================================================
    // STEP 4 — SAVE THE TRIP ON THE DEVICE
    // ==========================================================

    // Deliberately before the backend call. The backend attempt below
    // returns early on failure, so saving after it meant a user who
    // finished every step lost the whole trip whenever the server was
    // down. Home reads this store, so local has to win.

    await TripStore.save(trip);

    // ==========================================================
    // STEP 5 — SAVE TRIP TO BACKEND
    // ==========================================================

    try {
      showMessage("Saving your trip...");

      debugPrint("==========================================");

      debugPrint("CONNECTING TO BATASARI BACKEND");

      debugPrint("==========================================");

      final backendResult = await ApiServices.createTrip(
        fromCity: trip.fromCity,
        destination: trip.destination,
        departureDate: trip.departureDate,
        returnDate: trip.returnDate,
        adults: adults,
        children: children,
        infants: 0,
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
    // AI TRIP PLAN — only when the user asked for it. A failed or
    // unavailable call must never block reaching the results screen -
    // `getTripPlan` already fails soft, this just also tolerates the
    // response missing the fields it wants.
    // ==========================================================

    List<dynamic>? aiItinerary;

    if (aiPlanning) {
      final planResult = await ApiServices.getTripPlan(
        destination: trip.destination,
        departureDate: trip.departureDate,
        returnDate: trip.returnDate,
        interests: selectedInterests,
        activityBudget: needActivities ? trip.activitiesCost : 0.0,
      );

      if (planResult["available"] == true && planResult["days"] is List) {
        aiItinerary = planResult["days"] as List;
      }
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
          aiItinerary: aiItinerary,
          fromCity: trip.fromCity,
          destination: trip.destination,
          departureDate: trip.departureDate,
          returnDate: trip.returnDate,
          tripType: tripType!,
          adults: adults,
          children: children,
          infants: 0,
          stayPreference: needHotel ? trip.hotel : "Not Selected",
          transportPreference: needTransport ? trip.transport : "Not Selected",
          interests: selectedInterests,
          selectedTransport: selectedTransport,
          activitiesCost: needActivities ? trip.activitiesCost : null,
          // Real totals for what the user picked. Without these the
          // results screen re-derived prices from name strings and
          // billed every hotel at a flat 1200 a night.
          hotelCost: needHotel ? trip.hotelCost : null,
          transportCost: needTransport ? trip.transportCost : null,
        ),
      ),
    );
  }

  // ============================================================
  // SECTION TITLE
  // ============================================================

  /// A section heading, optionally numbered.
  ///
  /// The screen is long and every section used to look identical, so
  /// there was no sense of "how far through am I". A number tells the
  /// traveller this is a sequence with an end, which is most of what
  /// makes a long form feel manageable rather than endless.
  Widget sectionTitle(String title, String subtitle, {int? step}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (step != null) ...[
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.blue.shade100),
            ),
            child: Text(
              "$step",
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: Colors.blue.shade700,
              ),
            ),
          ),

          const SizedBox(width: 12),
        ],

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  height: 1.25,
                ),
              ),

              const SizedBox(height: 4),

              Text(
                subtitle,
                style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
            ],
          ),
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
                    "Let Batasari organize "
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

    // A hotel-only trip still has people in it, but they are guests
    // rather than passengers, and no ticket-specific fields apply.
    // Naming it for what the traveller actually chose avoids asking
    // for "passenger details" from someone who booked no travel.
    final bool hotelOnly = !needTransport && needHotel;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        sectionTitle(
          hotelOnly ? "Guest Details" : "Passenger Details",
          hotelOnly
              ? "Add the details of the people staying."
              : "Add the details of the people travelling.",
          step: 6,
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
            child: Column(
              children: [
                const Icon(
                  Icons.person_add_alt_1,
                  size: 35,
                  color: Colors.grey,
                ),

                const SizedBox(height: 8),

                Text(
                  hotelOnly
                      ? "No guest details added yet."
                      : "No passenger details added yet.",
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),

                const SizedBox(height: 4),

                Text(
                  needTransport
                      ? "We will ask for the details required "
                            "for your ${selectedMode.label} booking."
                      : "We will ask for the details required "
                            "for your hotel booking.",
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),

        if (passengers.isNotEmpty)
          ...passengers.asMap().entries.map((entry) {
            final index = entry.key;

            final passenger = entry.value;

            return PassengerCard(
              passenger: passenger,
              needsUpdate:
                  needTransport && passenger.needsUpdateFor(selectedMode),
              onEdit: () => editPassenger(index),
              onDelete: () => deletePassenger(index),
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
                  ? (hotelOnly ? "All Guests Added" : "All Passengers Added")
                  : passengers.isEmpty
                  ? (hotelOnly ? "Add Guest" : "Add Passenger")
                  : (hotelOnly ? "Add Another Guest" : "Add Another Passenger"),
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
      // Every card on this screen is white with a pale border. On a
      // white page those borders were the only separation, so nine
      // sections read as one flat scroll. A light ground lets each
      // card sit as its own block without restyling any of them.
      backgroundColor: const Color(0xFFF7F8FC),

      appBar: AppBar(
        title: const Text(
          "Create Your Trip",
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
        elevation: 0,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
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
                    "Tell Batasari what "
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
              step: 1,
            ),

            const SizedBox(height: 16),

            PlaceAutocompleteField(
              controller: fromController,
              decoration: inputDecoration(
                label: "From",
                hint: "Example: Hyderabad",
                icon: Icons.my_location,
              ),
            ),

            const SizedBox(height: 14),

            PlaceAutocompleteField(
              controller: destinationController,
              decoration: inputDecoration(
                label: "Destination",
                hint: "Example: Tirupati",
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
              step: 2,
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
            sectionTitle(
              "What type of trip?",
              "Select one option.",
              step: 3,
            ),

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
            sectionTitle(
              "Who's travelling?",
              "Add the number of people.",
              step: 4,
            ),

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

            const SizedBox(height: 30),

            // ==================================================
            // SERVICES
            // ==================================================
            sectionTitle(
              "What do you need?",
              "Select only the services you want from Batasari.",
              step: 5,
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

            // ==================================================
            // TRANSPORT MODE
            // ==================================================
            if (needTransport) ...[
              const SizedBox(height: 6),

              Padding(
                padding: const EdgeInsets.only(left: 12, bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "How will you travel?",
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      "We ask for different passenger details for each.",
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),

                    const SizedBox(height: 10),

                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: TransportMode.selectable.map((mode) {
                        return ChoiceChip(
                          avatar: Icon(mode.icon, size: 18),
                          label: Text(
                            mode.label,
                            style: const TextStyle(fontSize: 12),
                          ),
                          selected: selectedMode == mode,
                          onSelected: (_) => onModeChanged(mode),
                        );
                      }).toList(),
                    ),

                  ],
                ),
              ),
            ],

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

            // ==================================================
            // PASSENGERS
            // ==================================================
            //
            // Shown for transport OR hotels: a hotel needs guest names
            // just as a bus needs passenger names. Hidden only when
            // neither is selected, because then there is nobody to
            // collect details for. Placed after the services so the
            // section knows what it is collecting details for.
            if (needTransport || needHotel) ...[
              const SizedBox(height: 30),
              passengerSection(),
            ],

            const SizedBox(height: 30),

            // ==================================================
            // AI PLANNING
            // ==================================================
            sectionTitle(
              "How would you like to plan?",
              "Choose how much help you want from Batasari.",
              step: 7,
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
                    "Your Batasari plan",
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
                    ? "Batasari will build your plan around your selected services."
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
