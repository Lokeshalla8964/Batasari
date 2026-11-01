import 'package:flutter/material.dart';

import '../../models/trip_estimate.dart';
import '../../services/auth_service.dart';
import '../../services/launch_service.dart';
import '../../services/package_service.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';
import '../../widgets/sign_in_required.dart';

/// The traveller's private-package bookings, with the operator's phone
/// and email on each paid one.
class MyPackageBookingsScreen extends StatefulWidget {
  const MyPackageBookingsScreen({super.key, this.load});

  /// Where the bookings come from - for tests. The server otherwise.
  final Future<List<PackageBooking>?> Function()? load;

  @override
  State<MyPackageBookingsScreen> createState() => _MyPackageBookingsScreenState();
}

class _MyPackageBookingsScreenState extends State<MyPackageBookingsScreen> {
  List<PackageBooking>? bookings;
  bool loading = true;
  bool failed = false;

  bool get _signedIn => widget.load != null || AuthService.isSignedIn;

  @override
  void initState() {
    super.initState();
    if (_signedIn) _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      failed = false;
    });

    final found = await (widget.load ?? PackageService.myBookings)();

    if (!mounted) return;

    setState(() {
      loading = false;
      failed = found == null;
      bookings = found ?? const [];
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_signedIn) {
      return const SignInRequired(
        title: "Package bookings",
        reason: "Sign in to see your package bookings",
      );
    }

    final l = context.look;
    final found = bookings ?? const <PackageBooking>[];

    return Scaffold(
      backgroundColor: l.canvas,
      appBar: const LookBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
          children: [
            Text("Package bookings", style: LookText.heading(28, color: l.ink)),
            const SizedBox(height: 6),
            Text(
              "Private packages you've booked. Call the operator to plan each trip.",
              style: TextStyle(fontSize: 14, height: 1.45, color: l.soft),
            ),
            const SizedBox(height: 18),
            if (loading)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (failed)
              _empty(
                "Couldn't load your bookings",
                "Check your connection and pull down to try again.",
              )
            else if (found.isEmpty)
              _empty(
                "No package bookings yet",
                "Private packages from verified tour operators are in Explore.",
              )
            else
              ...found.map(_booking),
          ],
        ),
      ),
    );
  }

  Widget _empty(String title, String body) {
    final l = context.look;

    return LookCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: LookText.heading(19, color: l.ink)),
          const SizedBox(height: 6),
          Text(body, style: TextStyle(fontSize: 13.5, height: 1.45, color: l.soft)),
        ],
      ),
    );
  }

  Widget _booking(PackageBooking b) {
    final l = context.look;
    final date = b.travelDate;

    return LookCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(b.packageTitle, style: LookText.heading(18, color: l.ink, height: 1.2)),
              ),
              const SizedBox(width: 8),
              Text(
                b.statusLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: b.isPaid ? l.success : l.soft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            [
              if (date != null) "Starts ${packageDayLabel(date)}",
              "${b.travellers} ${b.travellers == 1 ? "traveller" : "travellers"}",
              formatRupees(b.totalAmount),
            ].join(" · "),
            style: TextStyle(fontSize: 13.5, color: l.soft),
          ),
          if (b.discountAmount > 0) ...[
            const SizedBox(height: 4),
            Text(
              "Premium saved you ${formatRupees(b.discountAmount)}",
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: l.success),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            b.operatorName,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: l.ink),
          ),
          const SizedBox(height: 6),
          if (!b.isPaid)
            Text(
              "Contact details appear once the payment is confirmed.",
              style: TextStyle(fontSize: 13, color: l.soft),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (b.contactPhone != null)
                  OutlinedButton.icon(
                    onPressed: () => LaunchService.call(b.contactPhone),
                    icon: const Icon(Icons.call, size: 18),
                    label: Text(b.contactPhone!),
                  ),
                if (b.contactEmail != null)
                  OutlinedButton.icon(
                    onPressed: () => LaunchService.email(
                      b.contactEmail,
                      subject: "My Batasari booking: ${b.packageTitle}",
                    ),
                    icon: const Icon(Icons.mail_outline, size: 18),
                    label: Text(b.contactEmail!, overflow: TextOverflow.ellipsis),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
