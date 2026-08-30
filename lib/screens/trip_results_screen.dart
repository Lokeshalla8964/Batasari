import 'package:flutter/material.dart';

import '../models/trip_plan_model.dart';
import 'booking/booking_screen.dart';

class TripResultsScreen extends StatelessWidget {
  final String fromCity;
  final String destination;

  final DateTime departureDate;
  final DateTime returnDate;

  final String tripType;
  final int adults;
  final int children;
  final int infants;

  final String stayPreference;
  final String transportPreference;

  // Kept temporarily so existing TripPlannerScreen
  // does not cause constructor errors.

  final List<String> interests;

  final Map<String, dynamic>? selectedTransport;

  /// Entry fees for the activities actually chosen. Null means the
  /// user skipped the activities step, in which case we fall back to
  /// the old flat estimate.
  final double? activitiesCost;

  /// Real total for the selected hotel. Null when no hotel was
  /// chosen, in which case the stay-type estimate is used.
  final double? hotelCost;

  /// Real total for the selected transport.
  final double? transportCost;

  /// Real AI-generated itinerary, one entry per day, shaped like
  /// backend/trip-planner.js's `days` response
  /// (`{"day": 1, "entries": [{"time","placeName","note"}]}`). Null
  /// when AI planning wasn't available for this destination/date - the
  /// screen falls back to its own generic itinerary in that case, so
  /// this is never required.
  final List<dynamic>? aiItinerary;

  const TripResultsScreen({
    super.key,
    required this.fromCity,
    required this.destination,
    required this.departureDate,
    required this.returnDate,
    required this.tripType,
    required this.adults,
    required this.children,
    required this.infants,
    required this.stayPreference,
    required this.transportPreference,
    required this.interests,
    this.selectedTransport,
    this.activitiesCost,
    this.hotelCost,
    this.transportCost,
    this.aiItinerary,
  });

  // ============================================================
  // TRIP CALCULATIONS
  // ============================================================

  int get tripDays {
    final difference = returnDate.difference(departureDate).inDays;

    if (difference < 0) {
      return 1;
    }

    return difference + 1;
  }

  int get tripNights {
    return tripDays > 1 ? tripDays - 1 : 0;
  }

  int get totalTravelers {
    return adults + children + infants;
  }

  // ============================================================
  // DATE FORMAT
  // ============================================================

  String formatDate(DateTime date) {
    const months = [
      "Jan",
      "Feb",
      "Mar",
      "Apr",
      "May",
      "Jun",
      "Jul",
      "Aug",
      "Sep",
      "Oct",
      "Nov",
      "Dec",
    ];

    return "${date.day} ${months[date.month - 1]} ${date.year}";
  }

  String weekday(DateTime date) {
    const days = [
      "Monday",
      "Tuesday",
      "Wednesday",
      "Thursday",
      "Friday",
      "Saturday",
      "Sunday",
    ];

    return days[date.weekday - 1];
  }

  // ============================================================
  // RECOMMENDED TRANSPORT
  // ============================================================

  String get recommendedTransport {
    if (transportPreference == "Not Selected") {
      return "Not Selected";
    }

    if (transportPreference == "Cheapest Available") {
      return "Bus";
    }

    return transportPreference;
  }

  // ============================================================
  // RECOMMENDED STAY
  // ============================================================

  String get recommendedStay {
    if (stayPreference == "Not Selected") {
      return "Not Selected";
    }

    if (stayPreference == "No Preference") {
      return "Budget Hotel";
    }

    return stayPreference;
  }

  // ============================================================
  // TRANSPORT REASON
  // ============================================================

  String get transportReason {
    if (transportPreference == "Cheapest Available") {
      return "Selected as the most affordable transport option.";
    }

    if (transportPreference == "Train") {
      return "Good balance of comfort and travel cost.";
    }

    if (transportPreference == "Flight") {
      return "Fast travel option for longer journeys.";
    }

    if (transportPreference == "Car") {
      return "Flexible option with convenient travel.";
    }

    if (transportPreference == "Bus") {
      return "Affordable option for your journey.";
    }

    return "Based on your selected preference.";
  }

  // ============================================================
  // STAY REASON
  // ============================================================

  String get stayReason {
    if (stayPreference == "No Preference") {
      return "Batasari selected a budget-friendly stay.";
    }

    if (stayPreference == "Hostel") {
      return "Affordable stay suitable for budget travel.";
    }

    if (stayPreference == "Homestay") {
      return "Comfortable and local accommodation experience.";
    }

    if (stayPreference == "Budget Hotel") {
      return "Comfortable stay while keeping costs reasonable.";
    }

    if (stayPreference.contains("3-Star")) {
      return "Good balance between comfort and price.";
    }

    if (stayPreference.contains("4-Star")) {
      return "Higher comfort with additional facilities.";
    }

    if (stayPreference.contains("5-Star")) {
      return "Premium accommodation experience.";
    }

    if (stayPreference == "Resort") {
      return "Relaxed stay with resort-style facilities.";
    }

    return "Based on your selected preference.";
  }

  // ============================================================
  // ESTIMATED TRANSPORT COST
  // ============================================================

  double get estimatedTransportCost {
    // Same problem as the hotel: recommendedTransport holds the
    // operator name ("TGSRTC Express"), which matches none of the
    // "bus"/"train"/"flight" cases below, so the fallback returned 0.
    if (transportCost != null && transportCost! > 0) {
      return transportCost!;
    }

    if (recommendedTransport == "Not Selected") {
      return 0;
    }

    // ==========================================================
    // USE ACTUAL SELECTED TRANSPORT FIRST
    // ==========================================================

    if (selectedTransport != null) {
      final transport = selectedTransport!;

      // --------------------------------------------------------
      // 1. totalPrice
      // --------------------------------------------------------

      final dynamic totalPrice = transport["totalPrice"];

      if (totalPrice is num) {
        return totalPrice.toDouble();
      }

      final parsedTotalPrice = _parsePrice(totalPrice);

      if (parsedTotalPrice != null) {
        return parsedTotalPrice;
      }

      // --------------------------------------------------------
      // 2. price
      // --------------------------------------------------------

      final dynamic price = transport["price"];

      if (price is num) {
        return price.toDouble();
      }

      final parsedPrice = _parsePrice(price);

      if (parsedPrice != null) {
        return parsedPrice;
      }

      // --------------------------------------------------------
      // 3. fare
      // --------------------------------------------------------

      final dynamic fare = transport["fare"];

      if (fare is num) {
        return fare.toDouble();
      }

      final parsedFare = _parsePrice(fare);

      if (parsedFare != null) {
        return parsedFare;
      }

      // --------------------------------------------------------
      // 4. amount
      // --------------------------------------------------------

      final dynamic amount = transport["amount"];

      if (amount is num) {
        return amount.toDouble();
      }

      final parsedAmount = _parsePrice(amount);

      if (parsedAmount != null) {
        return parsedAmount;
      }

      // --------------------------------------------------------
      // 5. ticketPrice
      // --------------------------------------------------------

      final dynamic ticketPrice = transport["ticketPrice"];

      if (ticketPrice is num) {
        return ticketPrice.toDouble();
      }

      final parsedTicketPrice = _parsePrice(ticketPrice);

      if (parsedTicketPrice != null) {
        return parsedTicketPrice;
      }
    }

    // ==========================================================
    // FALLBACK ESTIMATE
    // ==========================================================

    double pricePerTraveler;

    switch (recommendedTransport.toLowerCase()) {
      case "flight":
        pricePerTraveler = 4500;
        break;

      case "train":
        pricePerTraveler = 1200;
        break;

      case "bus":
        pricePerTraveler = 800;
        break;

      case "car":
      case "car/cab":
        pricePerTraveler = 2500;
        break;

      default:
        pricePerTraveler = 0;
    }

    return pricePerTraveler * totalTravelers;
  }

  // ============================================================
  // PRICE PARSER
  // ============================================================

  double? _parsePrice(dynamic value) {
    if (value == null) {
      return null;
    }

    if (value is num) {
      return value.toDouble();
    }

    if (value is String) {
      final cleaned = value.replaceAll("₹", "").replaceAll(",", "").trim();

      return double.tryParse(cleaned);
    }

    return null;
  }

  // ============================================================
  // ESTIMATED HOTEL COST
  // ============================================================

  double get estimatedHotelCost {
    // The real total for the hotel the user actually picked.
    //
    // Without this the switch below ran on `recommendedStay`, which
    // holds the hotel NAME ("Novotel", "Green Valley Camp"). No name
    // matches any case, so every stay fell through to the ₹1200
    // default - a ₹2800 hotel and a ₹900 camp were billed the same.
    if (hotelCost != null && hotelCost! > 0) {
      return hotelCost!;
    }

    if (recommendedStay == "Not Selected") {
      return 0;
    }

    final nights = tripNights == 0 ? 1 : tripNights;

    double pricePerNight;

    // Fallback for entry points that pass a stay TYPE rather than a
    // chosen hotel.
    switch (recommendedStay.toLowerCase()) {
      case "hostel":
        pricePerNight = 600;
        break;

      case "homestay":
        pricePerNight = 900;
        break;

      case "budget hotel":
        pricePerNight = 1200;
        break;

      case "3-star hotel":
        pricePerNight = 2000;
        break;

      case "4-star hotel":
        pricePerNight = 3500;
        break;

      case "5-star hotel":
        pricePerNight = 6000;
        break;

      case "resort":
        pricePerNight = 4500;
        break;

      default:
        pricePerNight = 1200;
    }

    return pricePerNight * nights;
  }

  // ============================================================
  // ESTIMATED ACTIVITIES COST
  // ============================================================

  double get estimatedActivitiesCost {
    // Real entry fees when the user picked places on
    // NearbyPlacesScreen.
    if (activitiesCost != null) {
      return activitiesCost!;
    }

    if (interests.isEmpty) {
      return 0;
    }

    // Fallback for entry points that skip the activities step.
    return 500.0 * totalTravelers * tripDays;
  }

  // ============================================================
  // ESTIMATED TOTAL
  // ============================================================

  double get estimatedTotal {
    return estimatedTransportCost +
        estimatedHotelCost +
        estimatedActivitiesCost;
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),

      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,

        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF172033)),
          onPressed: () {
            Navigator.pop(context);
          },
        ),

        title: const Text(
          "Your Trip Plan",
          style: TextStyle(
            color: Color(0xFF172033),
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),

        centerTitle: true,
      ),

      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),

        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),

            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),

              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  // ==================================================
                  // HEADER
                  // ==================================================
                  const Text(
                    "Your journey is ready ✨",
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF172033),
                    ),
                  ),

                  const SizedBox(height: 8),

                  Text(
                    "We've organized your trip using your selected preferences.",
                    style: TextStyle(
                      fontSize: 15,
                      color: Colors.grey.shade600,
                      height: 1.5,
                    ),
                  ),

                  const SizedBox(height: 24),

                  // ==================================================
                  // HERO CARD
                  // ==================================================
                  _buildHeroCard(),

                  const SizedBox(height: 22),

                  // ==================================================
                  // APPLIED PREFERENCES
                  // ==================================================
                  _sectionHeader(
                    Icons.check_circle_outline,
                    "Applied to your trip",
                    "These are the services and preferences you selected.",
                  ),

                  const SizedBox(height: 15),

                  _buildAppliedPreferences(),

                  const SizedBox(height: 28),

                  // ==================================================
                  // AI PLAN
                  // ==================================================
                  _sectionHeader(
                    Icons.auto_awesome,
                    "Your AI Trip Plan",
                    "A day-by-day plan based on your travel details.",
                  ),

                  const SizedBox(height: 15),

                  _buildAiBanner(),

                  const SizedBox(height: 18),

                  // ==================================================
                  // DAY-BY-DAY PLAN
                  // ==================================================
                  ...List.generate(tripDays, (index) {
                    final dayNumber = index + 1;

                    final date = departureDate.add(Duration(days: index));

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _buildDayCard(dayNumber: dayNumber, date: date),
                    );
                  }),

                  const SizedBox(height: 12),

                  // ==================================================
                  // RECOMMENDATIONS
                  // ==================================================
                  _sectionHeader(
                    Icons.lightbulb_outline,
                    "Batasari Recommendations",
                    "Suggestions based on your selected preferences.",
                  ),

                  const SizedBox(height: 15),

                  _buildRecommendations(),

                  const SizedBox(height: 28),

                  // ==================================================
                  // FINAL COST
                  // ==================================================
                  _buildFinalCostSection(),

                  const SizedBox(height: 22),

                  // ==================================================
                  // BOOKING
                  // ==================================================
                  _buildBookingButton(context),

                  const SizedBox(height: 20),

                  Center(
                    child: Text(
                      "You are always in control. Review everything before payment.",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // HERO CARD
  // ============================================================

  Widget _buildHeroCard() {
    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(25),

      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFEEF4FF), Colors.white],
        ),

        borderRadius: BorderRadius.circular(24),

        border: Border.all(color: const Color(0xFFDDE6FA)),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,

                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB),
                  borderRadius: BorderRadius.circular(16),
                ),

                child: const Icon(
                  Icons.flight_takeoff,
                  color: Colors.white,
                  size: 26,
                ),
              ),

              const SizedBox(width: 15),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    const Text(
                      "Batasari AI Plan",
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF2563EB),
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      "$fromCity → $destination",
                      style: const TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF172033),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 22),

          Container(height: 1, color: const Color(0xFFE3E8F2)),

          const SizedBox(height: 18),

          Wrap(
            spacing: 25,
            runSpacing: 15,

            children: [
              _heroInfo(
                Icons.calendar_month_outlined,
                "${formatDate(departureDate)} → ${formatDate(returnDate)}",
              ),

              _heroInfo(
                Icons.schedule_outlined,
                "$tripDays ${tripDays == 1 ? "Day" : "Days"}",
              ),

              _heroInfo(
                Icons.nights_stay_outlined,
                "$tripNights ${tripNights == 1 ? "Night" : "Nights"}",
              ),

              _heroInfo(Icons.people_outline, "$totalTravelers Travelers"),

              _heroInfo(Icons.luggage_outlined, tripType),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroInfo(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,

      children: [
        Icon(icon, size: 18, color: const Color(0xFF64748B)),

        const SizedBox(width: 7),

        Text(
          text,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFF334155),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // APPLIED PREFERENCES
  // ============================================================

  Widget _buildAppliedPreferences() {
    final items = <Widget>[];

    if (recommendedTransport != "Not Selected") {
      items.add(
        _appliedChip(Icons.directions_transit_outlined, recommendedTransport),
      );
    }

    if (recommendedStay != "Not Selected") {
      items.add(_appliedChip(Icons.hotel_outlined, recommendedStay));
    }

    // ==========================================================
    // NO RESTAURANT / FOOD CHIP
    // ==========================================================

    for (final interest in interests) {
      items.add(_appliedChip(Icons.interests_outlined, interest));
    }

    if (items.isEmpty) {
      items.add(
        const Text(
          "No additional services selected.",
          style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
        ),
      );
    }

    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(20),

      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),

      child: Wrap(spacing: 9, runSpacing: 9, children: items),
    );
  }

  Widget _appliedChip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),

      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFBBF7D0)),
      ),

      child: Row(
        mainAxisSize: MainAxisSize.min,

        children: [
          const Icon(Icons.check, size: 15, color: Color(0xFF16A34A)),

          const SizedBox(width: 6),

          Icon(icon, size: 15, color: const Color(0xFF2563EB)),

          const SizedBox(width: 6),

          Text(
            text,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFF334155),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SECTION HEADER
  // ============================================================

  Widget _sectionHeader(IconData icon, String title, String subtitle) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: [
        Container(
          width: 42,
          height: 42,

          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(13),
          ),

          child: Icon(icon, color: const Color(0xFF2563EB), size: 21),
        ),

        const SizedBox(width: 12),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF172033),
                ),
              ),

              const SizedBox(height: 4),

              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade600,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ============================================================
  // AI BANNER
  // ============================================================

  Widget _buildAiBanner() {
    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(18),

      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFEFF6FF), Color(0xFFF8FAFF)],
        ),

        borderRadius: BorderRadius.circular(18),

        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),

      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Container(
            width: 42,
            height: 42,

            decoration: BoxDecoration(
              color: const Color(0xFF2563EB),
              borderRadius: BorderRadius.circular(13),
            ),

            child: const Icon(
              Icons.auto_awesome,
              color: Colors.white,
              size: 21,
            ),
          ),

          const SizedBox(width: 13),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                const Text(
                  "AI planning is active",
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF172033),
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  "Batasari has organized your "
                  "$tripDays-day journey using your "
                  "travel dates and selected preferences.",
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade700,
                    height: 1.45,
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
  // DAY CARD
  // ============================================================

  Widget _buildDayCard({required int dayNumber, required DateTime date}) {
    final firstDay = dayNumber == 1;
    final lastDay = dayNumber == tripDays;

    final activities = _activitiesForDay(dayNumber, firstDay, lastDay);

    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(20),

      decoration: BoxDecoration(
        color: Colors.white,

        borderRadius: BorderRadius.circular(20),

        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,

                decoration: BoxDecoration(
                  color: const Color(0xFF172033),
                  borderRadius: BorderRadius.circular(14),
                ),

                alignment: Alignment.center,

                child: Text(
                  "$dayNumber",
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),

              const SizedBox(width: 13),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Text(
                      "Day $dayNumber",
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF172033),
                      ),
                    ),

                    const SizedBox(height: 3),

                    Text(
                      "${weekday(date)} • ${formatDate(date)}",
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),

              if (firstDay) _dayBadge("START"),

              if (lastDay && tripDays > 1) _dayBadge("RETURN"),
            ],
          ),

          const SizedBox(height: 18),

          Container(height: 1, color: const Color(0xFFF0F2F5)),

          const SizedBox(height: 16),

          ...activities.map((activity) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),

              child: _timelineItem(
                activity["time"] as String,
                activity["title"] as String,
                activity["subtitle"] as String,
                activity["icon"] as IconData,
              ),
            );
          }),

          const SizedBox(height: 3),

          Container(
            padding: const EdgeInsets.all(13),

            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
            ),

            child: Row(
              children: [
                const Icon(
                  Icons.lightbulb_outline,
                  size: 17,
                  color: Color(0xFF64748B),
                ),

                const SizedBox(width: 9),

                Expanded(
                  child: Text(
                    _dayTip(dayNumber),
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF475569),
                      height: 1.4,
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
  // TIMELINE
  // ============================================================

  Widget _timelineItem(
    String time,
    String title,
    String subtitle,
    IconData icon,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: [
        SizedBox(
          width: 72,

          child: Text(
            time,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFF64748B),
            ),
          ),
        ),

        Container(
          width: 34,
          height: 34,

          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(10),
          ),

          child: Icon(icon, size: 17, color: const Color(0xFF2563EB)),
        ),

        const SizedBox(width: 12),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF172033),
                ),
              ),

              const SizedBox(height: 4),

              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF64748B),
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dayBadge(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),

      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(20),
      ),

      child: Text(
        text,
        style: const TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w800,
          color: Color(0xFF2563EB),
        ),
      ),
    );
  }

  // ============================================================
  // DAY ACTIVITIES
  // ============================================================

  /// Maps one day of the real AI itinerary (if present) into the same
  /// {time, title, subtitle, icon} shape the hardcoded fallback below
  /// already renders - so `_buildDayCard` doesn't need to know which
  /// source it's drawing from.
  List<Map<String, dynamic>>? _aiEntriesForDay(int day) {
    final itinerary = aiItinerary;

    if (itinerary == null) {
      return null;
    }

    final match = itinerary.firstWhere(
      (d) => d is Map && d["day"] == day,
      orElse: () => null,
    );

    if (match == null || match["entries"] is! List) {
      return null;
    }

    return (match["entries"] as List)
        .whereType<Map>()
        .map(
          (e) => {
            "time": (e["time"] ?? "").toString(),
            "title": (e["placeName"] ?? "").toString(),
            "subtitle": (e["note"] ?? "").toString(),
            "icon": Icons.place_outlined,
          },
        )
        .toList();
  }

  List<Map<String, dynamic>> _activitiesForDay(
    int day,
    bool firstDay,
    bool lastDay,
  ) {
    final aiDay = _aiEntriesForDay(day);

    if (aiDay != null && aiDay.isNotEmpty) {
      return aiDay;
    }

    if (firstDay && lastDay) {
      return [
        {
          "time": "Morning",
          "title": "Start your journey",
          "subtitle": "$fromCity → $destination",
          "icon": Icons.flight_takeoff,
        },
        {
          "time": "Afternoon",
          "title": "Arrival & exploration",
          "subtitle": "Settle in and begin exploring $destination",
          "icon": Icons.explore_outlined,
        },
        {
          "time": "Evening",
          "title": "Local experience",
          "subtitle": "Enjoy a relaxed evening and explore the destination",
          "icon": Icons.explore,
        },
      ];
    }

    if (firstDay) {
      return [
        {
          "time": "Morning",
          "title": "Travel to $destination",
          "subtitle": "Start your journey from $fromCity",
          "icon": Icons.flight_takeoff,
        },
        {
          "time": "Afternoon",
          "title": "Arrival & check-in",
          "subtitle": "Reach your destination and settle into your stay",
          "icon": Icons.hotel_outlined,
        },
        {
          "time": "Evening",
          "title": "Easy local exploration",
          "subtitle": "Explore nearby places and enjoy your first evening",
          "icon": Icons.explore_outlined,
        },
      ];
    }

    if (lastDay) {
      return [
        {
          "time": "Morning",
          "title": "Final exploration",
          "subtitle": "Enjoy your remaining time in $destination",
          "icon": Icons.photo_camera_outlined,
        },
        {
          "time": "Afternoon",
          "title": "Check-out",
          "subtitle": "Complete your stay and prepare for departure",
          "icon": Icons.hotel_outlined,
        },
        {
          "time": "Evening",
          "title": "Return journey",
          "subtitle": "$destination → $fromCity",
          "icon": Icons.flight_land,
        },
      ];
    }

    return [
      {
        "time": "Morning",
        "title": "Morning exploration",
        "subtitle": _interestActivity(day),
        "icon": Icons.wb_sunny_outlined,
      },
      {
        "time": "Afternoon",
        "title": "Main experience",
        "subtitle": "Explore attractions and experiences around $destination",
        "icon": Icons.explore_outlined,
      },
      {
        "time": "Evening",
        "title": "Relax & local experience",
        "subtitle": "Enjoy a relaxed evening around $destination",
        "icon": Icons.nightlife_outlined,
      },
    ];
  }

  String _interestActivity(int day) {
    if (interests.isEmpty) {
      return "Discover popular places around $destination";
    }

    final index = (day - 2) % interests.length;

    return "Explore ${interests[index]} around $destination";
  }

  String _dayTip(int day) {
    if (day == 1) {
      return "Keep your first day comfortable and allow enough time for travel and check-in.";
    }

    if (day == tripDays) {
      return "Keep enough buffer time for your return journey.";
    }

    return "Activities can be adjusted before booking based on availability and opening hours.";
  }

  // ============================================================
  // RECOMMENDATIONS
  // ============================================================

  Widget _buildRecommendations() {
    final bool hasTransport = recommendedTransport != "Not Selected";

    final bool hasStay = recommendedStay != "Not Selected";

    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(21),

      decoration: BoxDecoration(
        color: Colors.white,

        borderRadius: BorderRadius.circular(20),

        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),

      child: Column(
        children: [
          if (hasTransport)
            _recommendationRow(
              Icons.directions_transit_outlined,
              "Transport",
              recommendedTransport,
              transportReason,
            ),

          if (hasTransport && hasStay) const SizedBox(height: 20),

          if (hasStay)
            _recommendationRow(
              Icons.hotel_outlined,
              "Stay",
              recommendedStay,
              stayReason,
            ),

          if (!hasTransport && !hasStay)
            const Text(
              "No additional recommendations are required for the selected services.",
              style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
            ),
        ],
      ),
    );
  }

  Widget _recommendationRow(
    IconData icon,
    String title,
    String value,
    String reason,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: [
        Container(
          width: 44,
          height: 44,

          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(12),
          ),

          child: Icon(icon, color: const Color(0xFF2563EB)),
        ),

        const SizedBox(width: 13),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.w600,
                ),
              ),

              const SizedBox(height: 3),

              Text(
                value,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF172033),
                ),
              ),

              const SizedBox(height: 4),

              Text(
                reason,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade600,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ============================================================
  // FINAL COST
  // ============================================================

  Widget _buildFinalCostSection() {
    final bool hasTransport = recommendedTransport != "Not Selected";

    final bool hasStay = recommendedStay != "Not Selected";

    final bool hasActivities = interests.isNotEmpty;

    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(24),

      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF172033), Color(0xFF263A5C)],
        ),

        borderRadius: BorderRadius.circular(24),

        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 25,
            offset: const Offset(0, 10),
          ),
        ],
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          const Text(
            "Estimated Trip Cost",
            style: TextStyle(
              color: Colors.white,
              fontSize: 23,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 7),

          Text(
            "Calculated from the services you selected.",
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.75),
              fontSize: 13,
            ),
          ),

          const SizedBox(height: 20),

          // ==================================================
          // TRANSPORT
          // ==================================================
          if (hasTransport)
            _costRow(
              Icons.directions_transit_outlined,
              "Transport",
              estimatedTransportCost,
            ),

          // ==================================================
          // HOTEL
          // ==================================================
          if (hasStay)
            _costRow(Icons.hotel_outlined, "Hotel / Stay", estimatedHotelCost),

          // ==================================================
          // ACTIVITIES
          // ==================================================
          if (hasActivities)
            _costRow(
              Icons.local_activity_outlined,
              "Activities",
              estimatedActivitiesCost,
            ),

          const SizedBox(height: 10),

          Container(height: 1, color: Colors.white.withValues(alpha: 0.15)),

          const SizedBox(height: 17),

          Row(
            children: [
              const Expanded(
                child: Text(
                  "Estimated Total",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),

              Text(
                "₹${estimatedTotal.round()}",
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          Text(
            "This is an estimated amount. Final prices may change based on real-time availability.",
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.65),
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _costRow(IconData icon, String title, double amount) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),

      child: Row(
        children: [
          Icon(icon, color: Colors.white70, size: 20),

          const SizedBox(width: 10),

          Expanded(
            child: Text(
              title,
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ),

          Text(
            "₹${amount.round()}",
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // BOOKING BUTTON
  // ============================================================

  Widget _buildBookingButton(BuildContext context) {
    final trip = TripPlan(
      fromCity: fromCity,
      destination: destination,
      travelers: totalTravelers,
      departureDate: departureDate,
      returnDate: returnDate,

      transport: recommendedTransport,
      hotel: recommendedStay,

      transportCost: estimatedTransportCost,
      hotelCost: estimatedHotelCost,

      // ========================================================
      // FOOD IS REMOVED FROM CURRENT VERSION
      // ========================================================
      activitiesCost: estimatedActivitiesCost,

      autoBooking: false,
    );

    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          height: 56,

          child: ElevatedButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => BookingScreen(trip: trip)),
              );
            },

            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              elevation: 0,

              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),

            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,

              children: [
                Text(
                  "Continue to Booking",
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),

                SizedBox(width: 8),

                Icon(Icons.arrow_forward, size: 20),
              ],
            ),
          ),
        ),

        const SizedBox(height: 10),

        Text(
          "Nothing is booked automatically.",
          style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
        ),
      ],
    );
  }
}
