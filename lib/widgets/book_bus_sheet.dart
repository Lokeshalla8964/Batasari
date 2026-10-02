import 'package:flutter/material.dart';

import '../services/affiliate_service.dart';
import '../services/bus_booking_service.dart';
import '../services/launch_service.dart';
import '../theme/app_theme.dart';

/// Where a traveller actually books the bus.
///
/// Batasari does not sell bus seats. The inventory behind the search
/// results is demonstration data - ZuelPay, the one aggregator wired
/// up, is not reachable and charges for API access - so "Book" here
/// cannot mean "we will reserve you a seat". It means "here is every
/// place that can".
///
/// WHY A LIST AND NOT ONE BUTTON
/// -----------------------------
/// It used to be one link to AbhiBus, which is fine until the route is
/// one AbhiBus does not carry. A traveller from Hyderabad might be
/// served by a private operator on redBus, an electric coach on NueGo,
/// FlixBus on the intercity routes they have just expanded into, or
/// the state RTC - and no single site lists all four. Showing them
/// together is the honest version of what this screen already claims
/// to do, which is compare.
///
/// The list is not ranked by what pays us. It is the order below:
/// the deep link we can build most precisely first, then the operators
/// whose route pages we can construct, then the RTCs, whose own sites
/// need the route typed in again. Commission does not decide position.
class BookBusSheet extends StatefulWidget {
  const BookBusSheet({
    super.key,
    required this.fromCity,
    required this.destination,
    required this.departureDate,
  });

  final String fromCity;
  final String destination;
  final DateTime departureDate;

  static Future<void> show(
    BuildContext context, {
    required String fromCity,
    required String destination,
    required DateTime departureDate,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => BookBusSheet(
        fromCity: fromCity,
        destination: destination,
        departureDate: departureDate,
      ),
    );
  }

  @override
  State<BookBusSheet> createState() => _BookBusSheetState();
}

class _BookBusSheetState extends State<BookBusSheet> {
  List<AffiliatePartner> _partners = const [];
  bool _loading = true;

  /// The AbhiBus link is built in the app rather than from a partner
  /// row because it needs AbhiBus's internal city ids, which were found
  /// by hand and cannot be derived from a city name. Null when either
  /// city has no verified id - no guessing.
  String? get _abhiBusUrl => BusBookingService.buildBookingUrl(
    fromCity: widget.fromCity,
    destination: widget.destination,
    departureDate: widget.departureDate,
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final found = await AffiliateService.partners("bus");

    if (!mounted) {
      return;
    }

    setState(() {
      _partners = found;
      _loading = false;
    });
  }

  Future<void> _open(AffiliatePartner partner) async {
    final opened = await AffiliateService.open(
      slug: partner.slug,
      fromCity: widget.fromCity,
      destination: widget.destination,
      date: widget.departureDate,
    );

    if (!mounted) {
      return;
    }

    Navigator.pop(context);

    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Could not open ${partner.name}."),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _openAbhiBus() async {
    final ok = await LaunchService.openBooking(_abhiBusUrl);

    if (!mounted) {
      return;
    }

    Navigator.pop(context);

    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Could not open AbhiBus."),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final route = "${widget.fromCity} to ${widget.destination}";

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              "Book this journey",
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppTheme.ink,
              ),
            ),

            const SizedBox(height: 4),

            Text(
              route,
              style: const TextStyle(fontSize: 13, color: AppTheme.muted),
            ),

            const SizedBox(height: 10),

            // Trains and flights get a list of real departures in the
            // app; buses can't yet, because no bus company or aggregator
            // gives us their timetable. Saying so up front explains why
            // this goes straight to other sites.
            const Text(
              "Live bus times and fares aren't in Batasari yet - bus "
              "companies don't share them with us. These sites show "
              "them for your route.",
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: AppTheme.ink,
              ),
            ),

            const SizedBox(height: 14),

            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              if (_abhiBusUrl != null)
                _tile(
                  name: "AbhiBus",
                  detail: "Opens your route and date",
                  onTap: _openAbhiBus,
                ),

              for (final partner in _partners)
                _tile(
                  name: partner.name,
                  detail: _detailFor(partner.slug),
                  onTap: () => _open(partner),
                ),

              if (_abhiBusUrl == null && _partners.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    "No booking sites are available right now. Check "
                    "your connection and try again.",
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: AppTheme.muted),
                  ),
                ),
            ],

            const SizedBox(height: 12),

            // Said plainly, because the fares on the previous screen are
            // demonstration data and the traveller is about to pay a
            // real one somewhere else.
            const Text(
              "Batasari does not sell bus tickets. Booking and payment "
              "happen on the operator's own site, and we may earn a "
              "commission at no extra cost to you.",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                height: 1.45,
                color: AppTheme.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// What the traveller should expect when the page opens, so a site
  /// that cannot take the route in its URL is not mistaken for a
  /// broken link.
  String _detailFor(String slug) {
    switch (slug) {
      case "tgsrtc":
      case "apsrtc":
        return "State RTC - enter the route on their site";
      default:
        return "Opens your route";
    }
  }

  Widget _tile({
    required String name,
    required String detail,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: AppTheme.line),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.muted,
                      ),
                    ),
                  ],
                ),
              ),

              const Icon(Icons.open_in_new, size: 18, color: AppTheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}
