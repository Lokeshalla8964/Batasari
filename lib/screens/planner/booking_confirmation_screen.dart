import 'package:flutter/material.dart';

import '../../models/trip_plan_model.dart';
import '../../services/booking_pdf_service.dart';
import '../../theme/app_theme.dart';

class BookingConfirmationScreen extends StatefulWidget {
  final TripPlan trip;

  /// The reference the backend recorded against the payment.
  ///
  /// Null when the payer was signed out, or when the booking write
  /// failed after a verified payment. The screen still confirms the
  /// booking in that case - the money really did move - but it must
  /// not show a reference, because a number support cannot look up is
  /// worse than admitting there isn't one.
  final String? bookingReference;

  const BookingConfirmationScreen({
    super.key,
    required this.trip,
    this.bookingReference,
  });

  @override
  State<BookingConfirmationScreen> createState() =>
      _BookingConfirmationScreenState();
}

class _BookingConfirmationScreenState extends State<BookingConfirmationScreen> {
  /// The booking reference, or null when none was recorded.
  ///
  /// This used to be invented on the phone from a timestamp, which
  /// meant the number printed on the customer's PDF existed in no
  /// system: staff could not look it up, and it matched nothing. It
  /// now comes from the server, which generated it when it wrote the
  /// booking row after verifying the payment.
  String? get bookingId => widget.bookingReference;

  TripPlan get trip => widget.trip;

  /// "Download" and "Share" both generate the same PDF and open the
  /// system share sheet - Android's sheet includes "Save to Files",
  /// which covers downloading without needing a separate file-opener
  /// package. Share additionally lets the user pick WhatsApp etc.
  /// directly, same mechanism ShareService already uses for images.
  Future<void> _downloadPdf(BuildContext context) async {
    final ok = await BookingPdfService.share(
      // Says so rather than printing an invented number. A PDF with
      // a reference nobody can look up is worse than one that
      // admits the reference is missing.
      bookingId: bookingId ?? "Not recorded - contact support",
      trip: trip,
    );

    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Could not generate the PDF.")),
      );
    }
  }

  Future<void> _shareTrip(BuildContext context) async {
    final ok = await BookingPdfService.share(
      // Says so rather than printing an invented number. A PDF with
      // a reference nobody can look up is worse than one that
      // admits the reference is missing.
      bookingId: bookingId ?? "Not recorded - contact support",
      trip: trip,
    );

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
                  if (bookingId != null)
                    _buildBookingIdCard(bookingId!)
                  else
                    // The payment succeeded - the backend verified the
                    // signature before this screen opened - but no
                    // booking row was written, so there is no number to
                    // give. Saying that plainly beats showing one that
                    // support cannot find.
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFFCD34D)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Payment received",
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            "We could not generate a booking reference for "
                            "this payment. Your money has gone through - "
                            "contact support and we will find it.",
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.45,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ],
                      ),
                    ),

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
                        foregroundColor: AppTheme.primary,

                        side: const BorderSide(color: AppTheme.primary),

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
                        backgroundColor: AppTheme.primary,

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
              color: AppTheme.primary,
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

          child: Icon(icon, color: AppTheme.primary, size: 20),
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

          child: Icon(icon, color: AppTheme.primary, size: 21),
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
