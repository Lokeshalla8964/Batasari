import 'package:flutter/material.dart';

import '../../models/passenger_model.dart';
import '../../models/seat_model.dart';
import '../../models/transport_model.dart';
import 'seat_selection_screen.dart';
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

  /// Needed for seat selection: ladies-only seats can only be taken by
  /// the women actually travelling, so the seat screen needs to know
  /// who they are, not just how many.
  final List<Passenger> passengers;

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
    this.passengers = const [],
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

  int? selectedIndex;

  BoardingPoint? selectedBoardingPoint;

  DroppingPoint? selectedDroppingPoint;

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
  /// The index has to travel with the option: selectedIndex and
  /// compareSelection both index into the unfiltered list, and the
  /// booking flow reads transportOptions[selectedIndex]. Renumbering
  /// on filter would silently book a different bus than the one
  /// tapped.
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
        benefit: "Compare up to $premiumCompareLimit side by side "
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
    // in transportOptions - fall into the exact same booking path a
    // normal card tap would, boarding/dropping points included.
    setState(() {
      compareMode = false;
      compareSelection.clear();
    });

    selectTransport(chosenIndex);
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

  /// Seats picked on the seat map, buses only.
  List<Seat> selectedSeats = [];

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
  // STOP POINTS
  // ============================================================

  // Driven by the data, not the transport type. Trains also return
  // boarding and dropping points, and gating this on "is it a bus"
  // meant those were fetched from the backend and then never shown.

  bool hasStopPoints(TransportModel transport) {
    return transport.boardingPoints.isNotEmpty ||
        transport.droppingPoints.isNotEmpty;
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
  // SELECT TRANSPORT
  // ============================================================

  void selectTransport(int index) {
    setState(() {
      selectedIndex = index;

      selectedBoardingPoint = null;

      selectedDroppingPoint = null;
    });
  }

  // ============================================================
  // SELECT BOARDING + DROPPING
  // ============================================================

  Future<void> selectBoardingAndDropping() async {
    if (selectedIndex == null) {
      showMessage("Please select a transport option first.");
      return;
    }

    final TransportModel selectedBus = transportOptions[selectedIndex!];

    if (selectedBus.boardingPoints.isEmpty ||
        selectedBus.droppingPoints.isEmpty) {
      showMessage("Boarding or dropping points are not available.");

      return;
    }

    // ----------------------------------------------------------
    // SEATS - BUSES ONLY
    // ----------------------------------------------------------
    // Trains and flights allocate seats at booking, so a seat map
    // would be pretending. Buses are the one mode where the traveller
    // genuinely picks.

    if (selectedBus.transportType.toLowerCase() == "bus") {
      final picked = await Navigator.push<List<Seat>>(
        context,
        MaterialPageRoute(
          builder: (_) => SeatSelectionScreen(
            busId: selectedBus.id,
            operatorName: selectedBus.operatorName,
            vehicleType: selectedBus.vehicleType,
            basePrice: selectedBus.price,
            passengers: widget.passengers,
          ),
        ),
      );

      if (!mounted) {
        return;
      }

      // Backing out of the seat map means changing your mind about the
      // bus, not confirming it.
      if (picked == null || picked.isEmpty) {
        return;
      }

      setState(() => selectedSeats = picked);
    }

    BoardingPoint? tempBoarding = selectedBoardingPoint;

    DroppingPoint? tempDropping = selectedDroppingPoint;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (sheetContext, sheetSetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 15, 18, 20),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ==================================================
                      // HANDLE
                      // ==================================================
                      Center(
                        child: Container(
                          width: 45,
                          height: 5,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),

                      const SizedBox(height: 20),

                      // ==================================================
                      // TITLE
                      // ==================================================
                      const Text(
                        "Select Boarding & Dropping",
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                        ),
                      ),

                      const SizedBox(height: 5),

                      Text(
                        selectedBus.operatorName,
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 13,
                        ),
                      ),

                      const SizedBox(height: 25),

                      // ==================================================
                      // BOARDING
                      // ==================================================
                      const Text(
                        "Boarding Point",
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),

                      const SizedBox(height: 10),

                      ...selectedBus.boardingPoints.map((point) {
                        final bool selected = tempBoarding?.id == point.id;

                        return GestureDetector(
                          onTap: () {
                            sheetSetState(() {
                              tempBoarding = point;
                            });
                          },
                          child: Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: selected
                                  ? AppTheme.primary.withValues(alpha: 0.06)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected
                                    ? AppTheme.primary
                                    : Colors.grey.shade300,
                                width: selected ? 1.5 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.location_on,
                                  color: selected ? AppTheme.primary : Colors.grey,
                                ),

                                const SizedBox(width: 12),

                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        point.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),

                                      const SizedBox(height: 3),

                                      Text(
                                        "Boarding at ${point.time}",
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                Icon(
                                  selected
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_off,
                                  color: selected ? AppTheme.primary : Colors.grey,
                                ),
                              ],
                            ),
                          ),
                        );
                      }),

                      const SizedBox(height: 15),

                      // ==================================================
                      // DROPPING
                      // ==================================================
                      const Text(
                        "Dropping Point",
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),

                      const SizedBox(height: 10),

                      ...selectedBus.droppingPoints.map((point) {
                        final bool selected = tempDropping?.id == point.id;

                        return GestureDetector(
                          onTap: () {
                            sheetSetState(() {
                              tempDropping = point;
                            });
                          },
                          child: Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: selected
                                  ? Colors.green.withValues(alpha: 0.06)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected
                                    ? Colors.green
                                    : Colors.grey.shade300,
                                width: selected ? 1.5 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.location_on,
                                  color: selected ? Colors.green : Colors.grey,
                                ),

                                const SizedBox(width: 12),

                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        point.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),

                                      const SizedBox(height: 3),

                                      Text(
                                        "Arrival at ${point.time}",
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                Icon(
                                  selected
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_off,
                                  color: selected ? Colors.green : Colors.grey,
                                ),
                              ],
                            ),
                          ),
                        );
                      }),

                      const SizedBox(height: 15),

                      // ==================================================
                      // CONFIRM
                      // ==================================================
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton(
                          onPressed:
                              tempBoarding != null && tempDropping != null
                              ? () {
                                  setState(() {
                                    selectedBoardingPoint = tempBoarding;

                                    selectedDroppingPoint = tempDropping;
                                  });

                                  Navigator.pop(sheetContext);
                                }
                              : null,
                          child: const Text(
                            "Confirm Points",
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ============================================================
  // ADD TO TRIP
  // ============================================================

  void addToTrip() {
    if (selectedIndex == null) {
      showMessage("Please select a transport option.");

      return;
    }

    final TransportModel selectedTransport = transportOptions[selectedIndex!];

    // Only require a point when the option actually offers one, so
    // a cab (which has no stops) is not blocked by a rule meant for
    // buses and trains.
    if (selectedTransport.boardingPoints.isNotEmpty &&
        selectedBoardingPoint == null) {
      showMessage("Please select a boarding point.");

      return;
    }

    if (selectedTransport.droppingPoints.isNotEmpty &&
        selectedDroppingPoint == null) {
      showMessage("Please select a dropping point.");

      return;
    }

    final Map<String, dynamic> result = {
      "transport": selectedTransport,

      "selectedBoardingPoint": selectedBoardingPoint,

      "selectedDroppingPoint": selectedDroppingPoint,

      "passengerCount": passengerCount,

      "pricePerPassenger": selectedTransport.price,

      "totalPrice": calculateTotal(selectedTransport.price),
    };

    Navigator.pop(context, result);
  }

  // ============================================================
  // PROVIDER BOOKING
  // ============================================================

  /// Real booking link for [transport], or null when there isn't one.
  ///
  /// Interim until in-app booking exists (needs travel-business
  /// registration with an Indian aggregator - TripJack/TBO). Flights
  /// carry a real provider deep link straight from the backend when the
  /// search was live. Bus has no such API, so the link is generated
  /// here: a real AbhiBus search for the same route/date. Null (button
  /// hidden) rather than guessing when a city has no verified id.
  String? _resolveBookingUrl(TransportModel transport) {
    if (transport.providerBookingUrl != null &&
        transport.providerBookingUrl!.trim().isNotEmpty) {
      return transport.providerBookingUrl;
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
          compareMode ? "Select to compare" : "Choose Transport",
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
            // BOTTOM BAR - compare mode swaps the action, everything
            // else about this screen (including the button below when
            // compareMode is off) is exactly what it was before.
            // ========================================================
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
                child: compareMode
                    ? ElevatedButton.icon(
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
                      )
                    : ElevatedButton.icon(
                        onPressed: isLoading ? null : addToTrip,
                        icon: const Icon(Icons.add_circle_outline),
                        label: const Text(
                          "Add to Trip",
                          style: TextStyle(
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
            "Available ${widget.transportType}",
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

          // A hidden card must not stay selected: the booking flow
          // reads selectedIndex regardless of what is on screen, and
          // booking a bus the user can no longer see is worse than
          // making them pick again.
          if (selectedIndex != null &&
              !_visibleOptions.any((e) => e.key == selectedIndex)) {
            selectedIndex = null;
          }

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
          child: Icon(_transportIcon(widget.transportType), color: AppTheme.primary),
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
                "Available options for your journey",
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
                  "Passengers",
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),

                const SizedBox(height: 3),

                Text(
                  "$passengerCount "
                  "${passengerCount == 1 ? "passenger" : "passengers"} "
                  "will be used",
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
    // In compare mode "selected" means "in the comparison set" rather
    // than "the one being booked" - reusing the same flag lets the
    // existing blue-highlight styling below serve both modes without
    // being duplicated.
    final bool selected = compareMode
        ? compareSelection.contains(index)
        : selectedIndex == index;

    final double total = calculateTotal(transport.price);

    final String operatorType = transport.isGovernment
        ? "Government"
        : "Private";

    return GestureDetector(
      onTap: () {
        if (compareMode) {
          _toggleCompareSelection(index);
        } else {
          selectTransport(index);
        }
      },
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
          color: selected ? AppTheme.primary.withValues(alpha: 0.05) : Colors.white,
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
                            transport.vehicleType,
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

                // Hidden in compare mode: the compare checkbox is drawn
                // over the card's top-right corner, and showing both
                // put two circles on every card.
                if (!compareMode)
                  Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: selected ? AppTheme.primary : Colors.grey,
                  ),
              ],
            ),

            const SizedBox(height: 16),

            // ==================================================
            // TIME
            // ==================================================
            Row(
              children: [
                Expanded(child: _timeColumn("Departure", transport.departure)),

                const Icon(Icons.arrow_forward, size: 18, color: Colors.grey),

                Expanded(child: _timeColumn("Arrival", transport.arrival)),
              ],
            ),

            const SizedBox(height: 14),

            // ==================================================
            // DURATION + PRICE
            // ==================================================
            Row(
              children: [
                const Icon(
                  Icons.schedule_outlined,
                  size: 17,
                  color: Colors.grey,
                ),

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
            // BOARDING / DROPPING POINTS
            // ==================================================
            if (hasStopPoints(transport)) ...[
              const SizedBox(height: 15),

              _buildStopPointsSection(transport, index),
            ],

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
            // BOOK EXTERNALLY
            // ==================================================
            if (_resolveBookingUrl(transport) != null) ...[
              const SizedBox(height: 12),

              SizedBox(
                width: double.infinity,
                height: 44,
                child: OutlinedButton.icon(
                  onPressed: () => _openProviderBooking(transport),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: Text(
                    widget.transportType == "Bus" &&
                            transport.providerBookingUrl == null
                        ? "Book real tickets on AbhiBus"
                        : "Book on ${transport.provider}",
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],

            // ==================================================
            // TOTAL
            // ==================================================
            if (selected && passengerCount > 0 && transport.price > 0) ...[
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
                    const Expanded(
                      child: Text(
                        "Estimated for passengers",
                        style: TextStyle(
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
          ],
        ),
      );
  }

  // ============================================================
  // BOARDING / DROPPING POINTS
  // ============================================================

  Widget _buildStopPointsSection(TransportModel transport, int index) {
    final bool currentBusSelected = selectedIndex == index;

    if (!currentBusSelected) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.location_on_outlined,
              size: 18,
              color: Colors.grey,
            ),

            const SizedBox(width: 8),

            Expanded(
              child: Text(
                "Select this option to choose boarding and dropping points.",
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        if (selectedBoardingPoint != null)
          _selectedBoardingTile(selectedBoardingPoint!),

        if (selectedDroppingPoint != null)
          _selectedDroppingTile(selectedDroppingPoint!),

        if (selectedBoardingPoint == null || selectedDroppingPoint == null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.orange.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.withValues(alpha: 0.18)),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline, color: Colors.orange, size: 19),

                SizedBox(width: 8),

                Expanded(
                  child: Text(
                    "Choose your boarding and dropping points.",
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),

        const SizedBox(height: 10),

        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: selectBoardingAndDropping,
            icon: const Icon(Icons.location_on_outlined),
            label: Text(
              selectedBoardingPoint != null && selectedDroppingPoint != null
                  ? "Change Boarding / Dropping"
                  : "Select Boarding / Dropping",
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // SELECTED BOARDING
  // ============================================================

  Widget _selectedBoardingTile(BoardingPoint point) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          const Icon(Icons.login, size: 18, color: AppTheme.primary),

          const SizedBox(width: 9),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Boarding",
                  style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                ),

                const SizedBox(height: 2),

                Text(
                  point.name,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),

          Text(
            point.time,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SELECTED DROPPING
  // ============================================================

  Widget _selectedDroppingTile(DroppingPoint point) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          const Icon(Icons.logout, size: 18, color: Colors.green),

          const SizedBox(width: 9),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Dropping",
                  style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                ),

                const SizedBox(height: 2),

                Text(
                  point.name,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),

          Text(
            point.time,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // TIME COLUMN
  // ============================================================

  Widget _timeColumn(String label, String value) {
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
