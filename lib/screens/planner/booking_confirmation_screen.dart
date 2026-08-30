import 'package:flutter/material.dart';

import '../../models/trip_plan_model.dart';
import '../../services/booking_pdf_service.dart';

class BookingConfirmationScreen extends StatefulWidget {
  final TripPlan trip;

  const BookingConfirmationScreen({super.key, required this.trip});

  @override
  State<BookingConfirmationScreen> createState() =>
      _BookingConfirmationScreenState();
}

class _BookingConfirmationScreenState extends State<BookingConfirmationScreen> {
  /// Generated once, in initState.
  ///
  /// This used to be called inside build(), so every rebuild - a
  /// keyboard opening, a rotation - produced a different booking
  /// reference than the one the user had just written down.
  late final String bookingId = _generateBookingId();

  TripPlan get trip => widget.trip;

  String _generateBookingId() {
    final now = DateTime.now();

    // Keep more of the timestamp than the old substring(7), which
    // left only 6 characters and collided easily.
    final unique = now.millisecondsSinceEpoch.toString();

    return "TC"
        "${now.year}"
        "${now.month.toString().padLeft(2, '0')}"
        "${now.day.toString().padLeft(2, '0')}"
        "${unique.substring(unique.length - 8)}";
  }

  /// "Download" and "Share" both generate the same PDF and open the
  /// system share sheet - Android's sheet includes "Save to Files",
  /// which covers downloading without needing a separate file-opener
  /// package. Share additionally lets the user pick WhatsApp etc.
  /// directly, same mechanism ShareService already uses for images.
  Future<void> _downloadPdf(BuildContext context) async {
    final ok = await BookingPdfService.share(bookingId: bookingId, trip: trip);

    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Could not generate the PDF.")),
      );
    }
  }

  Future<void> _shareTrip(BuildContext context) async {
    final ok = await BookingPdfService.share(bookingId: bookingId, trip: trip);

    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Could not share the booking.")),
      );
    }
  }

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),

      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,

        title: const Text(
          "Booking Confirmed",
          style: TextStyle(
            color: Color(0xFF172033),
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),

        centerTitle: true,

        automaticallyImplyLeading: false,
      ),

      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),

        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),

            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 30, 20, 40),

              child: Column(
                children: [
                  // ------------------------------------------------
                  // SUCCESS
                  // ------------------------------------------------
                  Container(
                    width: 82,
                    height: 82,

                    decoration: BoxDecoration(
                      color: const Color(0xFFDCFCE7),
                      shape: BoxShape.circle,
                    ),

                    child: const Icon(
                      Icons.check_rounded,
                      color: Color(0xFF16A34A),
                      size: 50,
                    ),
                  ),

                  const SizedBox(height: 20),

                  const Text(
                    "Booking Confirmed!",
                    textAlign: TextAlign.center,

                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF172033),
                    ),
                  ),

                  const SizedBox(height: 8),

                  Text(
                    "Your Batasari journey is ready.",
                    textAlign: TextAlign.center,

                    style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
                  ),

                  const SizedBox(height: 25),

                  // ------------------------------------------------
                  // BOOKING ID
                  // ------------------------------------------------
                  _buildBookingIdCard(bookingId),

                  const SizedBox(height: 20),

                  // ------------------------------------------------
                  // TRIP SUMMARY
                  // ------------------------------------------------
                  _buildSectionTitle(Icons.flight_takeoff, "Trip Summary"),

                  const SizedBox(height: 12),

                  _buildTripSummary(),

                  const SizedBox(height: 20),

                  // ------------------------------------------------
                  // SERVICES
                  // ------------------------------------------------
                  _buildSectionTitle(
                    Icons.check_circle_outline,
                    "Booked Services",
                  ),

                  const SizedBox(height: 12),

                  _buildServicesCard(),

                  const SizedBox(height: 20),

                  // ------------------------------------------------
                  // PAYMENT SUMMARY
                  // ------------------------------------------------
                  _buildPaymentSummary(),

                  const SizedBox(height: 25),

                  // ------------------------------------------------
                  // DOWNLOAD
                  // ------------------------------------------------
                  SizedBox(
                    width: double.infinity,
                    height: 52,

                    child: OutlinedButton.icon(
                      onPressed: () => _downloadPdf(context),

                      icon: const Icon(Icons.download_outlined),

                      label: const Text(
                        "Download Booking Details",
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),

                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF2563EB),

                        side: const BorderSide(color: Color(0xFF2563EB)),

                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // ------------------------------------------------
                  // SHARE
                  // ------------------------------------------------
                  SizedBox(
                    width: double.infinity,
                    height: 52,

                    child: OutlinedButton.icon(
                      onPressed: () => _shareTrip(context),

                      icon: const Icon(Icons.share_outlined),

                      label: const Text(
                        "Share Trip",
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),

                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF475569),

                        side: const BorderSide(color: Color(0xFFE2E8F0)),

                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ------------------------------------------------
                  // HOME
                  // ------------------------------------------------
                  SizedBox(
                    width: double.infinity,
                    height: 56,

                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.popUntil(context, (route) => route.isFirst);
                      },

                      icon: const Icon(Icons.home_outlined),

                      label: const Text(
                        "Back to Batasari",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),

                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2563EB),

                        foregroundColor: Colors.white,

                        elevation: 0,

                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  Text(
                    "Have a safe and enjoyable journey! ❤️",
                    textAlign: TextAlign.center,

                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey.shade600,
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
  // BOOKING ID
  // ============================================================

  Widget _buildBookingIdCard(String bookingId) {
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
          Container(
            width: 45,
            height: 45,

            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(12),
            ),

            child: const Icon(
              Icons.confirmation_number_outlined,
              color: Color(0xFF2563EB),
            ),
          ),

          const SizedBox(width: 13),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                Text(
                  "Booking ID",
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey.shade600,
                    fontWeight: FontWeight.w600,
                  ),
                ),

                const SizedBox(height: 3),

                Text(
                  bookingId,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF172033),
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),

          const Icon(Icons.verified, color: Color(0xFF16A34A)),
        ],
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
  // TRIP SUMMARY
  // ============================================================

  Widget _buildTripSummary() {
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
          _infoRow(Icons.my_location, "From", trip.fromCity),

          _divider(),

          _infoRow(Icons.location_on, "Destination", trip.destination),

          _divider(),

          _infoRow(
            Icons.calendar_month_outlined,
            "Travel period",
            "${formatDate(trip.departureDate)} → "
                "${formatDate(trip.returnDate)}",
          ),

          _divider(),

          _infoRow(
            Icons.people_outline,
            "Travelers",
            trip.travelers.toString(),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SERVICES
  // ============================================================

  Widget _buildServicesCard() {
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
          _serviceRow(
            Icons.directions_bus_outlined,
            "Transport",
            trip.transport,
            trip.transportCost,
          ),

          const SizedBox(height: 15),

          _serviceRow(Icons.hotel_outlined, "Stay", trip.hotel, trip.hotelCost),

          if (trip.activitiesCost > 0) ...[
            const SizedBox(height: 15),

            _serviceRow(
              Icons.local_activity_outlined,
              "Activities",
              "Selected activities",
              trip.activitiesCost,
            ),
          ],
        ],
      ),
    );
  }

  Widget _serviceRow(IconData icon, String title, String value, double cost) {
    return Row(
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
                  fontSize: 11,
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.w600,
                ),
              ),

              const SizedBox(height: 3),

              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF172033),
                ),
              ),
            ],
          ),
        ),

        if (cost > 0)
          Text(
            "₹${cost.round()}",
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: Color(0xFF172033),
            ),
          ),

        const SizedBox(width: 8),

        const Icon(Icons.check_circle, color: Color(0xFF16A34A), size: 20),
      ],
    );
  }

  // ============================================================
  // PAYMENT SUMMARY
  // ============================================================

  Widget _buildPaymentSummary() {
    return Container(
      width: double.infinity,

      padding: const EdgeInsets.all(20),

      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF172033), Color(0xFF263A5C)],
        ),

        borderRadius: BorderRadius.circular(20),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Text(
            "Payment Summary",
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.75),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),

          const SizedBox(height: 7),

          Text(
            "₹${trip.estimatedTotal.round()}",
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 5),

          Text(
            "Paid successfully",
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.65),
              fontSize: 12,
            ),
          ),

          const SizedBox(height: 18),

          Container(height: 1, color: Colors.white.withValues(alpha: 0.12)),

          const SizedBox(height: 14),

          _whiteAmountRow("Transport", trip.transportCost),

          _whiteAmountRow("Stay", trip.hotelCost),

          if (trip.activitiesCost > 0)
            _whiteAmountRow("Activities", trip.activitiesCost),
        ],
      ),
    );
  }

  Widget _whiteAmountRow(String title, double amount) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),

      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.70),
                fontSize: 12,
              ),
            ),
          ),

          Text(
            "₹${amount.round()}",
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // INFO ROW
  // ============================================================

  Widget _infoRow(IconData icon, String title, String value) {
    return Row(
      children: [
        Icon(icon, size: 20, color: const Color(0xFF64748B)),

        const SizedBox(width: 12),

        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFF64748B),
            ),
          ),
        ),

        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,

            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: Color(0xFF172033),
            ),
          ),
        ),
      ],
    );
  }

  Widget _divider() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 13),

      child: Divider(height: 1, color: Color(0xFFF0F2F5)),
    );
  }
}
