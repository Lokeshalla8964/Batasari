import 'package:flutter/material.dart';

import '../../models/transport_model.dart';
import '../../services/bus_booking_service.dart';
import '../../widgets/book_bus_sheet.dart';
import '../../services/launch_service.dart';
import '../../services/premium_gate.dart';
import '../../services/transport_service.dart';
import '../../widgets/demo_data_notice.dart';
import 'compare_transport_screen.dart';
import '../../theme/app_theme.dart';

class TransportSelectionScreen extends StatefulWidget {
  // ============================================================
  // TRIP DETAILS
  // ============================================================

  final String fromCity;
  final String destination;

  final DateTime departureDate;
  final DateTime returnDate;

  final String transportType;

  // ============================================================
  // PASSENGERS
  // ============================================================

  final int passengerCount;

  // ============================================================
  // CONSTRUCTOR
  // ============================================================

  const TransportSelectionScreen({
    super.key,
    required this.fromCity,
    required this.destination,
    required this.departureDate,
    required this.returnDate,
    required this.transportType,
    required this.passengerCount,
  });

  @override
  State<TransportSelectionScreen> createState() =>
      _TransportSelectionScreenState();
}

class _TransportSelectionScreenState extends State<TransportSelectionScreen> {
  // ============================================================
  // SERVICE
  // ============================================================

  final TransportService _transportService = TransportService();

  // ============================================================
  // STATE
  // ============================================================

  List<TransportModel> transportOptions = [];

  bool isLoading = true;

  String? errorMessage;

  // ============================================================
  // COMPARE MODE
  // ============================================================

  /// A second, independent selection mode layered on top of the
  /// existing single-select booking flow above - not a replacement.
  /// Off by default, so nothing here changes behaviour for anyone who
  /// never taps Compare.
  bool compareMode = false;

  /// Indices into [transportOptions]. A Set rather than a List so
  /// tapping an already-selected card removes it in one lookup rather
  /// than a linear scan.
  final Set<int> compareSelection = {};

  /// Free accounts compare 2; Premium extends to 5. Same shape as the
  /// group member cap in create_group_screen.dart tonight - a limit
  /// with a real upsell behind it, not a hard wall.
  static const int freeCompareLimit = 2;
  static const int premiumCompareLimit = 5;

  // ============================================================
  // OPERATOR FILTER
  // ============================================================

  /// Which operators to show. "All" means everything Batasari can
  /// offer here - not every bus that exists on the route. Anything
  /// Batasari cannot show is on the operator's own site, which is what
  /// the per-card booking link is for.
  static const String filterAll = "All";
  static const String filterGovernment = "Govt";
  static const String filterPrivate = "Private";

  String operatorFilter = filterAll;

  /// Options matching the current filter, paired with their original
  /// position in [transportOptions].
  ///
  /// The index has to travel with the option: compareSelection indexes
  /// into the unfiltered list, and the compare screen hands an index
  /// back. Renumbering on filter would open the booking page for a
  /// different option than the one tapped.
  List<MapEntry<int, TransportModel>> get _visibleOptions {
    final all = transportOptions.asMap().entries.toList();

    switch (operatorFilter) {
      case filterGovernment:
        return all.where((e) => e.value.isGovernment).toList();

      case filterPrivate:
        return all.where((e) => !e.value.isGovernment).toList();

      default:
        return all;
    }
  }

  /// Hidden when every option is the same type - a filter that cannot
  /// change what you see is just another row to read past.
  bool get _showOperatorFilter {
    if (transportOptions.length < 2) return false;

    final hasGovernment = transportOptions.any((o) => o.isGovernment);
    final hasPrivate = transportOptions.any((o) => !o.isGovernment);

    return hasGovernment && hasPrivate;
  }

  void _toggleCompareMode() {
    setState(() {
      compareMode = !compareMode;
      compareSelection.clear();
    });
  }

  Future<void> _toggleCompareSelection(int index) async {
    if (compareSelection.contains(index)) {
      setState(() => compareSelection.remove(index));
      return;
    }

    if (compareSelection.length >= freeCompareLimit) {
      final unlocked = await PremiumGate.require(
        context,
        feature: "Comparing more than $freeCompareLimit buses",
        benefit:
            "Compare up to $premiumCompareLimit side by side "
            "with Batasari Premium.",
      );

      if (!unlocked) {
        return;
      }

      if (compareSelection.length >= premiumCompareLimit) {
        showMessage("You can compare up to $premiumCompareLimit at once.");
        return;
      }
    }

    setState(() => compareSelection.add(index));
  }

  Future<void> _openCompare() async {
    final selected = compareSelection.toList()..sort();

    final chosenIndex = await Navigator.push<int>(
      context,
      MaterialPageRoute(
        builder: (_) => CompareTransportScreen(
          options: selected.map((i) => transportOptions[i]).toList(),
          optionIndices: selected,
          fromCity: widget.fromCity,
          destination: widget.destination,
        ),
      ),
    );

    if (!mounted || chosenIndex == null) {
      return;
    }

    // "Book this" on the compare screen hands back the original index
    // in transportOptions - open the same booking site that card's own
    // Book button does.
    setState(() {
      compareMode = false;
      compareSelection.clear();
    });

    await _openProviderBooking(transportOptions[chosenIndex]);
  }

  // ============================================================
  // INIT
  // ============================================================

  @override
  void initState() {
    super.initState();

    _loadTransportOptions();
  }

  // ============================================================
  // LOAD TRANSPORT
  // ============================================================

  Future<void> _loadTransportOptions() async {
    if (mounted) {
      setState(() {
        isLoading = true;
        errorMessage = null;
      });
    }

    try {
      final results = await _transportService.getTransportOptions(
        fromCity: widget.fromCity,
        destination: widget.destination,
        departureDate: widget.departureDate,
        transportType: widget.transportType,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        transportOptions = results;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }

      // Show what actually went wrong. The old message was always
      // "Unable to load transport options", which hid whether the
      // cause was no connection, a timeout, or a bad response - and
      // release builds have no debug console to check.
      final detail = e.toString().replaceFirst("Exception: ", "");

      setState(() {
        isLoading = false;
        errorMessage =
            "Unable to load transport options.\n\n"
            "$detail\n\n"
            "Trying: ${TransportService.baseUrl}";
      });
    }
  }

  // ============================================================
  // PASSENGER COUNT
  // ============================================================

  int get passengerCount {
    if (widget.passengerCount <= 0) {
      return 1;
    }

    return widget.passengerCount;
  }

  // ============================================================
  // PRICE CALCULATION
  // ============================================================

  double calculateTotal(double price) {
    if (price <= 0) {
      return 0;
    }

    return price * passengerCount;
  }

  // ============================================================
  // PROVIDER BOOKING
  // ============================================================

  /// Real booking link for [transport], or null when there isn't one.
  ///
  /// Batasari doesn't sell tickets, so this is the whole booking flow:
  /// the Book button opens the official site. (There used to be an
  /// in-app flow here - pick an option, choose boarding and dropping
  /// points, "Add to Trip" - left over from when Batasari planned to
  /// sell tickets. It led nowhere: Add to Trip returned to Compare and
  /// nothing happened.) Flights carry a real deep link from the
  /// backend. Trains open IRCTC's search, which takes no route in the
  /// link - the card shows the train name and number to look for. Bus
  /// has no such API, so the link is a real AbhiBus search for the same
  /// route/date. Null (button hidden) rather than guessing when a city
  /// has no verified id.
  String? _resolveBookingUrl(TransportModel transport) {
    if (transport.providerBookingUrl != null &&
        transport.providerBookingUrl!.trim().isNotEmpty) {
      return transport.providerBookingUrl;
    }

    if (widget.transportType == "Train") {
      return _irctcUrl;
    }

    if (widget.transportType == "Bus") {
      return BusBookingService.buildBookingUrl(
        fromCity: widget.fromCity,
        destination: widget.destination,
        departureDate: widget.departureDate,
      );
    }

    return null;
  }

  static const String _irctcUrl = "https://www.irctc.co.in/nget/train-search";

  String _bookLabel(TransportModel transport) {
    final noDeepLink =
        transport.providerBookingUrl == null ||
        transport.providerBookingUrl!.trim().isEmpty;

    if (noDeepLink && widget.transportType == "Bus") {
      return "Book real tickets on AbhiBus";
    }

    if (noDeepLink && widget.transportType == "Train") {
      return "Book on IRCTC";
    }

    // Flight links open the site that found the fare (Trip.com or
    // Kiwi.com), not the airline - so name that site.
    final host = Uri.tryParse(transport.providerBookingUrl ?? "")?.host ?? "";

    if (host.endsWith("kiwi.com")) return "Book on Kiwi.com";
    if (host.endsWith("trip.com")) return "Book on Trip.com";

    return "Book on ${transport.provider}";
  }

  Future<void> _openProviderBooking(TransportModel transport) async {
    // A bus has no single place to book it. The route may be carried by
    // a private operator on redBus, an electric coach on NueGo, FlixBus
    // on the intercity routes, or the state RTC - and no one site lists
    // all of them. So buses open the comparison sheet rather than one
    // link, which is also the honest answer to a screen that promises
    // to compare.
    //
    // Everything else - a flight with a real provider deep link from
    // the backend - still opens directly, because there the provider
    // that sold the fare is the provider that books it.
    if (widget.transportType == "Bus" &&
        (transport.providerBookingUrl == null ||
            transport.providerBookingUrl!.trim().isEmpty)) {
      await BookBusSheet.show(
        context,
        fromCity: widget.fromCity,
        destination: widget.destination,
        departureDate: widget.departureDate,
      );

      return;
    }

    final url = _resolveBookingUrl(transport);

    final ok = await LaunchService.openBooking(url);

    if (!ok && mounted) {
      showMessage("Could not open the booking page.");
    }
  }

  // ============================================================
  // MESSAGE
  // ============================================================

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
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
        centerTitle: true,
        title: Text(
          compareMode ? "Select to compare" : "${widget.transportType} fares",
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        // Comparing a single option is not a comparison, so the toggle
        // only appears once there is something to compare.
        actions: [
          if (!isLoading && transportOptions.length >= 2)
            TextButton.icon(
              onPressed: _toggleCompareMode,
              icon: Icon(
                compareMode ? Icons.close : Icons.compare_arrows,
                size: 18,
              ),
              label: Text(compareMode ? "Cancel" : "Compare"),
            ),
        ],
      ),

      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: _buildBody()),

            // ========================================================
            // BOTTOM BAR - compare mode only. Outside it, each card's
            // own Book button is the action; the old "Add to Trip"
            // here went nowhere.
            // ========================================================
            if (compareMode)
              Container(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      blurRadius: 12,
                      offset: const Offset(0, -3),
                      color: Colors.black.withValues(alpha: 0.06),
                    ),
                  ],
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 55,
                  child: ElevatedButton.icon(
                    onPressed: compareSelection.length >= 2
                        ? _openCompare
                        : null,
                    icon: const Icon(Icons.compare_arrows),
                    label: Text(
                      "Compare (${compareSelection.length})",
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.grey.shade300,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // BODY
  // ============================================================

  Widget _buildBody() {
    if (isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),

            SizedBox(height: 15),

            Text(
              "Finding available transport...",
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      );
    }

    if (errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(25),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 50, color: Colors.red),

              const SizedBox(height: 12),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  errorMessage!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12.5, height: 1.5),
                ),
              ),

              const SizedBox(height: 15),

              ElevatedButton(
                onPressed: _loadTransportOptions,
                child: const Text("Try Again"),
              ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildRouteCard(),

          const SizedBox(height: 20),

          _buildTransportHeader(),

          const SizedBox(height: 18),

          _buildPassengerSummary(),

          const SizedBox(height: 20),

          Text(
            "Available ${switch (widget.transportType) {
              "Train" => "trains",
              "Flight" => "flights",
              "Bus" => "buses",
              _ => "options",
            }}",
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),

          const SizedBox(height: 12),

          if (_showOperatorFilter) ...[
            _buildOperatorFilter(),
            const SizedBox(height: 14),
          ],

          if (transportOptions.isEmpty)
            _buildEmptyState()
          else if (_visibleOptions.isEmpty)
            _buildNoMatchState()
          else
            ..._visibleOptions.map(
              (entry) =>
                  _buildTransportCard(index: entry.key, transport: entry.value),
            ),

          const SizedBox(height: 10),

          DemoDataNotice(options: transportOptions),
        ],
      ),
    );
  }

  // ============================================================
  // OPERATOR FILTER BAR
  // ============================================================

  Widget _buildOperatorFilter() {
    final governmentCount = transportOptions
        .where((o) => o.isGovernment)
        .length;

    final privateCount = transportOptions.length - governmentCount;

    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _filterChip(filterAll, transportOptions.length),
          const SizedBox(width: 8),
          _filterChip(filterGovernment, governmentCount),
          const SizedBox(width: 8),
          _filterChip(filterPrivate, privateCount),
        ],
      ),
    );
  }

  Widget _filterChip(String label, int count) {
    final selected = operatorFilter == label;

    return ChoiceChip(
      label: Text(
        "$label ($count)",
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: selected ? Colors.white : Colors.grey.shade700,
        ),
      ),
      selected: selected,
      showCheckmark: false,
      selectedColor: AppTheme.primary,
      backgroundColor: Colors.white,
      side: BorderSide(
        color: selected ? AppTheme.primary : Colors.grey.shade300,
      ),
      onSelected: (_) {
        setState(() {
          operatorFilter = label;

          compareSelection.removeWhere(
            (i) => !_visibleOptions.any((e) => e.key == i),
          );
        });
      },
    );
  }

  Widget _buildNoMatchState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Icon(
            Icons.filter_alt_off_outlined,
            size: 34,
            color: Colors.grey.shade400,
          ),

          const SizedBox(height: 10),

          Text(
            operatorFilter == filterGovernment
                ? "No government buses on this route"
                : "No private buses on this route",
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),

          const SizedBox(height: 6),

          Text(
            "Tap All to see everything Batasari has for this route.",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ROUTE CARD
  // ============================================================

  Widget _buildRouteCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFEEF4FF), Colors.white],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFDCE6FA)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.my_location, color: AppTheme.primary),

              const SizedBox(width: 10),

              Expanded(
                child: Text(
                  widget.fromCity,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),

          Padding(
            padding: const EdgeInsets.only(left: 11),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 1,
                height: 18,
                color: AppTheme.primaryTint,
              ),
            ),
          ),

          Row(
            children: [
              const Icon(Icons.location_on, color: Colors.red),

              const SizedBox(width: 10),

              Expanded(
                child: Text(
                  widget.destination,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 15),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_month_outlined,
                  size: 18,
                  color: AppTheme.primary,
                ),

                const SizedBox(width: 8),

                Expanded(
                  child: Text(
                    "${formatDate(widget.departureDate)} → "
                    "${formatDate(widget.returnDate)}",
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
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
  // TRANSPORT HEADER
  // ============================================================

  Widget _buildTransportHeader() {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: AppTheme.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            _transportIcon(widget.transportType),
            color: AppTheme.primary,
          ),
        ),

        const SizedBox(width: 12),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.transportType,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),

              const SizedBox(height: 3),

              Text(
                "Book opens ${widget.transportType == "Train" ? "IRCTC" : "the booking site"} - Batasari doesn't sell tickets.",
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ============================================================
  // PASSENGER SUMMARY
  // ============================================================

  Widget _buildPassengerSummary() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Colors.green.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.people_outline, color: Colors.green),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Travellers",
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),

                const SizedBox(height: 3),

                Text(
                  passengerCount == 1
                      ? "Fares are per person"
                      : "$passengerCount travellers - each card shows the "
                            "total for everyone",
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),

          const Icon(Icons.check_circle, color: Colors.green, size: 21),
        ],
      ),
    );
  }

  // ============================================================
  // TRANSPORT CARD
  // ============================================================

  Widget _buildTransportCard({
    required int index,
    required TransportModel transport,
  }) {
    // Only compare mode selects cards ("in the comparison set").
    // Outside it there is nothing to pick - each card's Book button is
    // the action.
    final bool selected = compareMode && compareSelection.contains(index);

    final double total = calculateTotal(transport.price);

    final String operatorType = transport.isGovernment
        ? "Government"
        : "Private";

    return GestureDetector(
      onTap: compareMode ? () => _toggleCompareSelection(index) : null,
      child: Stack(
        children: [
          _transportCardBody(
            index: index,
            transport: transport,
            selected: selected,
            total: total,
            operatorType: operatorType,
          ),

          if (compareMode)
            Positioned(
              top: 10,
              right: 10,
              child: Icon(
                selected ? Icons.check_circle : Icons.circle_outlined,
                color: selected ? AppTheme.primary : Colors.grey.shade400,
                size: 24,
              ),
            ),
        ],
      ),
    );
  }

  Widget _transportCardBody({
    required int index,
    required TransportModel transport,
    required bool selected,
    required double total,
    required String operatorType,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: selected
            ? AppTheme.primary.withValues(alpha: 0.05)
            : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: selected ? AppTheme.primary : Colors.grey.shade200,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: Column(
        children: [
          // ==================================================
          // HEADER
          // ==================================================
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: selected
                      ? AppTheme.primary
                      : AppTheme.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  _transportIcon(widget.transportType),
                  color: selected ? Colors.white : AppTheme.primary,
                ),
              ),

              const SizedBox(width: 13),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      transport.operatorName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Row(
                      children: [
                        Text(
                          transport.seatLabel,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),

                        const SizedBox(width: 7),

                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: transport.isGovernment
                                ? Colors.green.withValues(alpha: 0.09)
                                : AppTheme.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            operatorType,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: transport.isGovernment
                                  ? Colors.green
                                  : AppTheme.primary,
                            ),
                          ),
                        ),

                        if (transport.isLive) ...[
                          const SizedBox(width: 6),

                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.teal.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              "Live",
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.teal,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // ==================================================
          // TIME
          // ==================================================
          Row(
            children: [
              // Which station matters (Secunderabad or Kacheguda?), so
              // it is shown here. It used to be a "choose your boarding
              // point" step with exactly one choice.
              Expanded(
                child: _timeColumn(
                  "Departure",
                  transport.departure,
                  place: transport.boardingPoints.length == 1
                      ? transport.boardingPoints.first.name
                      : null,
                ),
              ),

              const Icon(Icons.arrow_forward, size: 18, color: Colors.grey),

              Expanded(
                child: _timeColumn(
                  "Arrival",
                  transport.arrival,
                  place: transport.droppingPoints.length == 1
                      ? transport.droppingPoints.first.name
                      : null,
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // ==================================================
          // DURATION + PRICE
          // ==================================================
          Row(
            children: [
              const Icon(Icons.schedule_outlined, size: 17, color: Colors.grey),

              const SizedBox(width: 6),

              Expanded(
                child: Text(
                  transport.duration,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ),

              Text(
                transport.price <= 0
                    ? "Price later"
                    : "₹${transport.price.round()}",
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary,
                ),
              ),
            ],
          ),

          // ==================================================
          // ROUTE NOTE
          // ==================================================
          if (transport.routeNote != null &&
              transport.routeNote!.trim().isNotEmpty) ...[
            const SizedBox(height: 10),

            Text(
              transport.routeNote!,
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.grey.shade600,
                height: 1.4,
              ),
            ),
          ],

          // ==================================================
          // TOTAL
          // ==================================================
          if (passengerCount > 1 && transport.price > 0) ...[
            const SizedBox(height: 12),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      "For all $passengerCount travellers",
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),

                  Text(
                    "₹${total.round()}",
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],

          // ==================================================
          // BOOK - on the official site
          // ==================================================
          if (_resolveBookingUrl(transport) != null && !compareMode) ...[
            const SizedBox(height: 12),

            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                onPressed: () => _openProviderBooking(transport),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: Text(
                  _bookLabel(transport),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // TIME COLUMN
  // ============================================================

  Widget _timeColumn(String label, String value, {String? place}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
        ),

        const SizedBox(height: 3),

        Text(
          value,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),

        if (place != null && place.trim().isNotEmpty) ...[
          const SizedBox(height: 2),

          Text(
            place,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
          ),
        ],
      ],
    );
  }

  // ============================================================
  // EMPTY STATE
  // ============================================================

  /// Nothing for this mode on this route.
  ///
  /// This is a real answer, not a failure: there are no flights to a
  /// hill station 80 km away. The old copy just said "No transport
  /// options found" and left the user staring at it with nothing to
  /// do, so it now names the likely reason and offers the way out.
  Widget _buildNoBusDataState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.line),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.directions_bus_outlined,
            size: 42,
            color: AppTheme.primary,
          ),

          const SizedBox(height: 12),

          const Text(
            "We don't have live bus fares",
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppTheme.ink,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            "Batasari doesn't sell bus tickets, and we'd rather show "
            "you nothing than made-up times and prices. These sites "
            "have the real ones for ${widget.fromCity} to "
            "${widget.destination}.",
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.5,
              color: AppTheme.muted,
            ),
          ),

          const SizedBox(height: 16),

          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              onPressed: () {
                BookBusSheet.show(
                  context,
                  fromCity: widget.fromCity,
                  destination: widget.destination,
                  departureDate: widget.departureDate,
                );
              },
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text("Compare booking sites"),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    final mode = widget.transportType.toLowerCase();

    // Buses are empty for a different reason from everything else, and
    // the traveller deserves the real one.
    //
    // A train with no results genuinely does not run that route. A bus
    // with no results means Batasari has no live bus data at all -
    // there is no provider it could come from without a registered
    // travel business - so "no buses on this route" would be a lie
    // about the road rather than a fact about us.
    if (widget.transportType == "Bus") {
      return _buildNoBusDataState();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Icon(Icons.search_off, size: 45, color: Colors.grey.shade400),

          const SizedBox(height: 12),

          Text(
            "No $mode on this route",
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: Color(0xFF172033),
            ),
          ),

          const SizedBox(height: 8),

          Text(
            "${widget.destination} may not be served by $mode from "
            "${widget.fromCity}. Bus and train cover more routes.",
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.5,
              color: Color(0xFF6B7280),
            ),
          ),

          const SizedBox(height: 16),

          SizedBox(
            height: 46,
            child: ElevatedButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.swap_horiz, size: 18),
              label: const Text("Choose another way to travel"),
            ),
          ),
        ],
      ),
    );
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

    return "${date.day} "
        "${months[date.month - 1]} "
        "${date.year}";
  }

  // ============================================================
  // TRANSPORT ICON
  // ============================================================

  IconData _transportIcon(String type) {
    switch (type) {
      case "Bus":
        return Icons.directions_bus;

      case "Train":
        return Icons.train;

      case "Flight":
        return Icons.flight;

      case "Car/Cab":
        return Icons.local_taxi;

      case "Other":
        return Icons.alt_route;

      default:
        return Icons.directions;
    }
  }
}
