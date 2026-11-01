import 'package:flutter/material.dart';

import '../../models/trip_estimate.dart';
import '../../services/launch_service.dart';
import '../../services/package_service.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';
import 'my_package_bookings_screen.dart';

/// Straight after paying: the booking, and the operator's phone and
/// email - what the traveller just paid for.
class PackageBookedScreen extends StatelessWidget {
  const PackageBookedScreen({
    super.key,
    required this.package,
    required this.travellers,
    required this.paid,
    required this.start,
    this.contact,
    this.reference,
  });

  final TripPackage package;
  final int travellers;

  /// What was charged, after any Premium saving.
  final double paid;

  final DateTime start;

  /// Null if the server hasn't filed the booking yet; the bookings list
  /// shows it once it has.
  final PackageContact? contact;

  /// The payment's booking reference, for support.
  final String? reference;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final c = contact;
    final phone = c?.phone;
    final email = c?.email;

    return Scaffold(
      backgroundColor: l.canvas,
      appBar: const LookBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          Icon(Icons.check_circle, size: 54, color: l.success),
          const SizedBox(height: 12),
          Text("You're booked", style: LookText.heading(30, color: l.ink)),
          const SizedBox(height: 6),
          Text(
            "${package.title} · starts ${packageDayLabel(start)} · "
            "$travellers ${travellers == 1 ? "traveller" : "travellers"} · "
            "${formatRupees(paid)} paid",
            style: TextStyle(fontSize: 14.5, height: 1.5, color: l.soft),
          ),
          if (reference != null) ...[
            const SizedBox(height: 4),
            Text(
              "Booking $reference",
              style: TextStyle(fontSize: 13, color: l.faint),
            ),
          ],
          const SizedBox(height: 22),
          LookCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CapsLabel("Your tour operator"),
                const SizedBox(height: 6),
                Text(
                  c?.operatorName ?? package.operatorName,
                  style: LookText.heading(21, color: l.ink),
                ),
                const SizedBox(height: 6),
                Text(
                  c == null
                      ? "Their phone number and email appear in Your package "
                          "bookings in a minute, as soon as the payment is filed."
                      : "Call them to plan the trip. They have your name, phone "
                          "number and email too.",
                  style: TextStyle(fontSize: 13.5, height: 1.5, color: l.soft),
                ),
                if (phone != null) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () => LaunchService.call(phone),
                      icon: const Icon(Icons.call),
                      label: Text("Call $phone"),
                    ),
                  ),
                ],
                if (email != null) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => LaunchService.email(
                        email,
                        subject: "My Batasari booking: ${package.title}",
                      ),
                      icon: const Icon(Icons.mail_outline),
                      label: Text(email, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextButton(
            onPressed: () => Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const MyPackageBookingsScreen()),
            ),
            child: const Text("See your package bookings"),
          ),
        ],
      ),
    );
  }
}
