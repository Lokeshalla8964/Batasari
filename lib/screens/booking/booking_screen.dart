import 'package:flutter/material.dart';

import '../../models/trip_plan_model.dart';
import '../../routing/route_names.dart';
import '../payment/payment_screen.dart';

class BookingScreen extends StatelessWidget {
  final TripPlan trip;

  const BookingScreen({super.key, required this.trip});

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

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),

      // ========================================================
      // APP BAR
      // ========================================================
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,

        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          color: const Color(0xFF172033),
          onPressed: () {
            Navigator.pop(context);
          },
        ),

        title: const Text(
          "Review & Book",
          style: TextStyle(
            color: Color(0xFF172033),
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),

        centerTitle: true,
      ),

      // ========================================================
      // BODY
      // ========================================================
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),

        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),

            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),

              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  // ==================================================
                  // HEADER
                  // ==================================================
                  const Text(
                    "Review your trip",
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF172033),
                    ),
                  ),

                  const SizedBox(height: 7),

                  Text(
                    "Check the services applied to your trip "
                    "before continuing to payment.",
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade600,
                      height: 1.4,
                    ),
                  ),

                  const SizedBox(height: 24),

                  // ==================================================
                  // ROUTE
                  // ==================================================
                  _buildRouteCard(),

                  const SizedBox(height: 20),

                  // ==================================================
                  // TRAVEL DETAILS
                  // ==================================================
                  _buildSectionTitle(Icons.people_outline, "Travel Details"),

                  const SizedBox(height: 12),

                  _buildTravelDetailsCard(),

                  const SizedBox(height: 20),

                  // ==================================================
                  // APPLIED SERVICES
                  // ==================================================
                  _buildSectionTitle(
                    Icons.check_circle_outline,
                    "Services Applied",
                  ),

                  const SizedBox(height: 7),

                  Text(
                    "These are the services selected for this trip.",
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),

                  const SizedBox(height: 12),

                  _buildServicesCard(),

                  const SizedBox(height: 20),

                  // ==================================================
                  // PRICE SUMMARY
                  // ==================================================
                  _buildPriceSummary(),

                  const SizedBox(height: 20),

                  // ==================================================
                  // IMPORTANT NOTICE
                  // ==================================================
                  _buildNotice(),

                  const SizedBox(height: 26),

                  // ==================================================
                  // PAYMENT BUTTON
                  // ==================================================
                  SizedBox(
                    width: double.infinity,
                    height: 56,

                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            settings: const RouteSettings(
                              name: kPaymentRouteName,
                            ),
                            builder: (_) => PaymentScreen(trip: trip),
                          ),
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
                          Icon(Icons.lock_outline, size: 19),

                          SizedBox(width: 9),

                          Text(
                            "Continue to Payment",
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),

                          SizedBox(width: 8),

                          Icon(Icons.arrow_forward, size: 20),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  Center(
                    child: Text(
                      "You will see the final payable amount before payment.",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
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
  // SECTION TITLE
  // ============================================================

  Widget _buildSectionTitle(IconData icon, String title) {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,

          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(11),
          ),

          child: Icon(icon, color: const Color(0xFF2563EB), size: 20),
        ),

        const SizedBox(width: 10),

        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Color(0xFF172033),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // ROUTE CARD
  // ============================================================

  Widget _buildRouteCard() {
    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(22),

      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFEEF4FF), Colors.white],
        ),

        borderRadius: BorderRadius.circular(22),

        border: Border.all(color: const Color(0xFFDCE6FA)),
      ),

      child: Column(
        children: [
          _locationRow(
            icon: Icons.my_location,
            label: "FROM",
            location: trip.fromCity,
          ),

          const SizedBox(height: 16),

          _locationRow(
            icon: Icons.location_on,
            label: "DESTINATION",
            location: trip.destination,
          ),

          const SizedBox(height: 20),

          Container(
            padding: const EdgeInsets.all(13),

            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(13),
            ),

            child: Row(
              children: [
                const Icon(
                  Icons.calendar_month_outlined,
                  size: 19,
                  color: Color(0xFF2563EB),
                ),

                const SizedBox(width: 9),

                Expanded(
                  child: Text(
                    "${formatDate(trip.departureDate)} → "
                    "${formatDate(trip.returnDate)}",
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                ),

                Text(
                  "${trip.tripDays} "
                  "${trip.tripDays == 1 ? "day" : "days"}",
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF2563EB),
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
  // LOCATION ROW
  // ============================================================

  Widget _locationRow({
    required IconData icon,
    required String label,
    required String location,
  }) {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,

          decoration: BoxDecoration(
            color: const Color(0xFF2563EB),
            borderRadius: BorderRadius.circular(12),
          ),

          child: Icon(icon, color: Colors.white, size: 20),
        ),

        const SizedBox(width: 13),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: Colors.grey.shade600,
                  letterSpacing: 0.8,
                ),
              ),

              const SizedBox(height: 3),

              Text(
                location,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF172033),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ============================================================
  // TRAVEL DETAILS CARD
  // ============================================================

  Widget _buildTravelDetailsCard() {
    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(18),

      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),

      child: Column(
        children: [
          _detailRow(
            Icons.people_outline,
            "Travelers",
            trip.travelers.toString(),
          ),

          _divider(),

          _detailRow(
            Icons.calendar_today_outlined,
            "Trip duration",
            "${trip.tripDays} "
                "${trip.tripDays == 1 ? "day" : "days"}",
          ),

          _divider(),

          _detailRow(
            Icons.nights_stay_outlined,
            "Nights",
            (trip.tripDays > 1 ? trip.tripDays - 1 : 0).toString(),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SERVICES CARD
  // ============================================================

  Widget _buildServicesCard() {
    final services = <Widget>[];

    // ----------------------------------------------------------
    // TRANSPORT
    // ----------------------------------------------------------

    if (_isSelected(trip.transport)) {
      services.add(
        _serviceRow(
          icon: Icons.directions_bus_outlined,
          title: "Transport",
          value: trip.transport,
          amount: trip.transportCost,
        ),
      );
    }

    // ----------------------------------------------------------
    // HOTEL
    // ----------------------------------------------------------

    if (_isSelected(trip.hotel)) {
      if (services.isNotEmpty) {
        services.add(const SizedBox(height: 17));
      }

      services.add(
        _serviceRow(
          icon: Icons.hotel_outlined,
          title: "Stay",
          value: trip.hotel,
          amount: trip.hotelCost,
        ),
      );
    }

    // ----------------------------------------------------------
    // ACTIVITIES
    // ----------------------------------------------------------

    if (trip.activitiesCost > 0) {
      if (services.isNotEmpty) {
        services.add(const SizedBox(height: 17));
      }

      services.add(
        _serviceRow(
          icon: Icons.local_activity_outlined,
          title: "Activities",
          value: "Activities applied",
          amount: trip.activitiesCost,
        ),
      );
    }

    // ----------------------------------------------------------
    // NOTHING SELECTED
    // ----------------------------------------------------------

    if (services.isEmpty) {
      return Container(
        width: double.infinity,

        padding: const EdgeInsets.all(18),

        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),

        child: Row(
          children: [
            const Icon(Icons.info_outline, color: Color(0xFF64748B)),

            const SizedBox(width: 10),

            Expanded(
              child: Text(
                "No bookable services have been selected.",
                style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(18),

      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),

      child: Column(children: services),
    );
  }

  // ============================================================
  // SERVICE ROW
  // ============================================================

  Widget _serviceRow({
    required IconData icon,
    required String title,
    required String value,
    required double amount,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,

      children: [
        Container(
          width: 44,
          height: 44,

          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(12),
          ),

          child: Icon(icon, color: const Color(0xFF2563EB), size: 21),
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
            ],
          ),
        ),

        if (amount > 0)
          Text(
            "₹${amount.round()}",
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: Color(0xFF172033),
            ),
          ),

        const SizedBox(width: 8),

        const Icon(Icons.check_circle, color: Colors.green, size: 21),
      ],
    );
  }

  // ============================================================
  // CHECK WHETHER SERVICE IS SELECTED
  // ============================================================

  bool _isSelected(String value) {
    final cleaned = value.trim().toLowerCase();

    if (cleaned.isEmpty) {
      return false;
    }

    if (cleaned == "not selected") {
      return false;
    }

    return true;
  }

  // ============================================================
  // PRICE SUMMARY
  // ============================================================

  Widget _buildPriceSummary() {
    final rows = <Widget>[];

    // ----------------------------------------------------------
    // TRANSPORT
    // ----------------------------------------------------------

    if (_isSelected(trip.transport) && trip.transportCost > 0) {
      rows.add(
        _priceRow(
          Icons.directions_bus_outlined,
          "Transport",
          trip.transportCost,
        ),
      );
    }

    // ----------------------------------------------------------
    // HOTEL
    // ----------------------------------------------------------

    if (_isSelected(trip.hotel) && trip.hotelCost > 0) {
      rows.add(_priceRow(Icons.hotel_outlined, "Stay", trip.hotelCost));
    }

    // ----------------------------------------------------------
    // ACTIVITIES
    // ----------------------------------------------------------

    if (trip.activitiesCost > 0) {
      rows.add(
        _priceRow(
          Icons.local_activity_outlined,
          "Activities",
          trip.activitiesCost,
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

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          const Text(
            "Estimated trip cost",
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: Color(0xFF172033),
            ),
          ),

          const SizedBox(height: 5),

          Text(
            "Calculated from the services applied to your trip.",
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),

          const SizedBox(height: 18),

          if (rows.isEmpty)
            Text(
              "No service cost has been added.",
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            )
          else
            ...rows,

          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(),
          ),

          // ------------------------------------------------------
          // TOTAL
          // ------------------------------------------------------
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Estimated total",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF172033),
                      ),
                    ),

                    SizedBox(height: 3),

                    Text(
                      "Final price may change",
                      style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),

              Text(
                "₹${trip.estimatedTotal.round()}",
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF2563EB),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // PRICE ROW
  // ============================================================

  Widget _priceRow(IconData icon, String title, double amount) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),

      child: Row(
        children: [
          Icon(icon, size: 19, color: const Color(0xFF64748B)),

          const SizedBox(width: 10),

          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Color(0xFF334155),
              ),
            ),
          ),

          Text(
            "₹${amount.round()}",
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xFF172033),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // NOTICE
  // ============================================================

  Widget _buildNotice() {
    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(17),

      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),

      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          const Icon(Icons.info_outline, color: Color(0xFFD97706), size: 22),

          const SizedBox(width: 11),

          Expanded(
            child: Text(
              "The amount shown here is an estimate based on "
              "the services currently applied. Actual provider "
              "prices and availability will be confirmed before payment.",
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: Colors.grey.shade700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // DETAIL ROW
  // ============================================================

  Widget _detailRow(IconData icon, String title, String value) {
    return Row(
      children: [
        Icon(icon, size: 20, color: const Color(0xFF64748B)),

        const SizedBox(width: 12),

        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF334155),
            ),
          ),
        ),

        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: Color(0xFF172033),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // DIVIDER
  // ============================================================

  Widget _divider() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 13),
      child: Divider(height: 1, color: Color(0xFFF0F2F5)),
    );
  }
}
