import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/trip_plan_model.dart';

/// Generates and shares the booking-details PDF shown on
/// BookingConfirmationScreen.
///
/// Covers exactly what that screen has available today - booking ID,
/// route, dates, traveller count, and the cost breakdown
/// (transport/hotel/activities/total). It does NOT include a
/// passenger list or transport seat/hotel room detail, because
/// BookingConfirmationScreen is only ever given the flattened
/// TripPlan (cost totals + transport/hotel names) - that richer data
/// lives earlier in TripPlannerScreen/TripResultsScreen and isn't
/// threaded through here. Extending this needs those screens' data
/// passed down first, not a change to this file alone.
class BookingPdfService {
  BookingPdfService._();

  // The logo navy, duplicated as a literal because PdfColor is the pdf
  // package's own type and cannot take AppTheme.primary. Kept in step
  // with it by hand - a ticket printed in a different blue from the app
  // that issued it is the one place this would be noticed.
  static const _blue = PdfColor.fromInt(0xFF02204D);
  static const _ink = PdfColor.fromInt(0xFF172033);
  static const _muted = PdfColor.fromInt(0xFF6B7280);

  static String _formatDate(DateTime date) {
    const months = [
      "Jan", "Feb", "Mar", "Apr", "May", "Jun",
      "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
    ];

    return "${date.day} ${months[date.month - 1]} ${date.year}";
  }

  /// The PDF package's built-in fonts are the standard PDF 14
  /// (Helvetica and friends), which are Latin-1 only - they have no
  /// glyph for the rupee sign or an arrow, so "₹1,250" silently came
  /// out blank or as boxes in the generated file.
  ///
  /// Inter is already bundled for the app's own UI and covers both,
  /// so the PDF now embeds it rather than adding another asset.
  /// Loaded once and reused: re-reading and re-parsing the TTF on
  /// every share is wasteful when the bytes never change.
  static pw.Font? _regular;
  static pw.Font? _bold;

  static Future<void> _loadFonts() async {
    if (_regular != null && _bold != null) {
      return;
    }

    _regular = pw.Font.ttf(
      await rootBundle.load("assets/fonts/Inter-Regular.ttf"),
    );

    _bold = pw.Font.ttf(
      await rootBundle.load("assets/fonts/Inter-Bold.ttf"),
    );
  }

  static pw.Widget _row(String label, String value, {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: const pw.TextStyle(color: _muted, fontSize: 11)),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: bold ? 13 : 11,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: _ink,
            ),
          ),
        ],
      ),
    );
  }

  /// Builds the PDF and writes it to a temp file. Returns the file, or
  /// null if generation failed - callers should show a message rather
  /// than assume success.
  static Future<File?> generate({
    required String bookingId,
    required TripPlan trip,
  }) async {
    try {
      await _loadFonts();

      final doc = pw.Document(
        theme: pw.ThemeData.withFont(base: _regular, bold: _bold),
      );

      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          build: (context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  "Batasari",
                  style: pw.TextStyle(
                    fontSize: 22,
                    fontWeight: pw.FontWeight.bold,
                    color: _blue,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  "Booking confirmation",
                  style: const pw.TextStyle(color: _muted, fontSize: 12),
                ),
                pw.SizedBox(height: 24),

                pw.Container(
                  padding: const pw.EdgeInsets.all(14),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey300),
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _row("Booking ID", bookingId, bold: true),
                      _row("Route", "${trip.fromCity} → ${trip.destination}"),
                      _row("Departure", _formatDate(trip.departureDate)),
                      _row("Return", _formatDate(trip.returnDate)),
                      _row("Travellers", "${trip.travelers}"),
                    ],
                  ),
                ),

                pw.SizedBox(height: 20),
                pw.Text(
                  "Services",
                  style: pw.TextStyle(
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                    color: _ink,
                  ),
                ),
                pw.SizedBox(height: 8),

                pw.Container(
                  padding: const pw.EdgeInsets.all(14),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey300),
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _row("Transport (${trip.transport})",
                          "₹${trip.transportCost.round()}"),
                      _row("Stay (${trip.hotel})",
                          "₹${trip.hotelCost.round()}"),
                      if (trip.activitiesCost > 0)
                        _row("Activities", "₹${trip.activitiesCost.round()}"),
                      pw.Divider(color: PdfColors.grey300),
                      _row("Total paid", "₹${trip.estimatedTotal.round()}",
                          bold: true),
                    ],
                  ),
                ),

                pw.Spacer(),
                pw.Divider(color: PdfColors.grey300),
                pw.Text(
                  "Generated by Batasari. Questions about this booking: "
                  "support@batasariapp.com",
                  style: const pw.TextStyle(color: _muted, fontSize: 9),
                ),
              ],
            );
          },
        ),
      );

      final dir = await getTemporaryDirectory();
      final file = File("${dir.path}/batasari_booking_$bookingId.pdf");

      await file.writeAsBytes(await doc.save());

      return file;
    } catch (_) {
      return null;
    }
  }

  /// Opens the system share sheet with the PDF attached - same
  /// Share.shareXFiles pattern as ShareService.shareImage.
  static Future<bool> share({
    required String bookingId,
    required TripPlan trip,
  }) async {
    final file = await generate(bookingId: bookingId, trip: trip);

    if (file == null) {
      return false;
    }

    try {
      await Share.shareXFiles(
        [XFile(file.path)],
        text: "Batasari booking $bookingId",
      );

      return true;
    } catch (_) {
      return false;
    }
  }
}
