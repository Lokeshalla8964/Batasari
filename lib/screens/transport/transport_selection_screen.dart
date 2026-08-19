import 'package:flutter/material.dart';

import '../../models/transport_model.dart';
import '../../services/transport_service.dart';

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

  int? selectedIndex;

  BoardingPoint? selectedBoardingPoint;

  DroppingPoint? selectedDroppingPoint;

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

      setState(() {
        isLoading = false;
        errorMessage = "Unable to load transport options.";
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
  // BUS CHECK
  // ============================================================

  bool get isBus {
    return widget.transportType.toLowerCase() == "bus";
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
      showMessage("Please select a bus first.");
      return;
    }

    final TransportModel selectedBus = transportOptions[selectedIndex!];

    if (selectedBus.boardingPoints.isEmpty ||
        selectedBus.droppingPoints.isEmpty) {
      showMessage("Boarding or dropping points are not available.");

      return;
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
                                  ? Colors.blue.withValues(alpha: 0.06)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected
                                    ? Colors.blue
                                    : Colors.grey.shade300,
                                width: selected ? 1.5 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.location_on,
                                  color: selected ? Colors.blue : Colors.grey,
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
                                  color: selected ? Colors.blue : Colors.grey,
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

    if (isBus) {
      if (selectedBoardingPoint == null) {
        showMessage("Please select a boarding point.");

        return;
      }

      if (selectedDroppingPoint == null) {
        showMessage("Please select a dropping point.");

        return;
      }
    }

    final TransportModel selectedTransport = transportOptions[selectedIndex!];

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
        title: const Text(
          "Choose Transport",
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),

      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: _buildBody()),

            // ========================================================
            // ADD TO TRIP BUTTON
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
                child: ElevatedButton.icon(
                  onPressed: isLoading ? null : addToTrip,
                  icon: const Icon(Icons.add_circle_outline),
                  label: const Text(
                    "Add to Trip",
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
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

              Text(errorMessage!, textAlign: TextAlign.center),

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

          if (transportOptions.isEmpty)
            _buildEmptyState()
          else
            ...transportOptions.asMap().entries.map(
              (entry) =>
                  _buildTransportCard(index: entry.key, transport: entry.value),
            ),

          const SizedBox(height: 10),

          _buildDemoNotice(),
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
              const Icon(Icons.my_location, color: Colors.blue),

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
                color: Colors.blue.shade200,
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
                  color: Colors.blue,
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
            color: Colors.blue.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(_transportIcon(widget.transportType), color: Colors.blue),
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
    final bool selected = selectedIndex == index;

    final double total = calculateTotal(transport.price);

    final String operatorType = transport.isGovernment
        ? "Government"
        : "Private";

    return GestureDetector(
      onTap: () {
        selectTransport(index);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: selected ? Colors.blue.withValues(alpha: 0.05) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? Colors.blue : Colors.grey.shade200,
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
                        ? Colors.blue
                        : Colors.blue.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    _transportIcon(widget.transportType),
                    color: selected ? Colors.white : Colors.blue,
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
                                  : Colors.blue.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              operatorType,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: transport.isGovernment
                                    ? Colors.green
                                    : Colors.blue,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: selected ? Colors.blue : Colors.grey,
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
                    color: Colors.blue,
                  ),
                ),
              ],
            ),

            // ==================================================
            // BUS POINTS
            // ==================================================
            if (isBus) ...[
              const SizedBox(height: 15),

              _buildBusPointsSection(transport, index),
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
      ),
    );
  }

  // ============================================================
  // BUS POINTS
  // ============================================================

  Widget _buildBusPointsSection(TransportModel transport, int index) {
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
                "Select this bus to choose boarding and dropping points.",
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
          const Icon(Icons.login, size: 18, color: Colors.blue),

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

  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Column(
        children: [
          Icon(Icons.search_off, size: 45, color: Colors.grey),

          SizedBox(height: 10),

          Text(
            "No transport options found.",
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // DEMO NOTICE
  // ============================================================

  Widget _buildDemoNotice() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, color: Colors.orange, size: 20),

          const SizedBox(width: 9),

          Expanded(
            child: Text(
              "These are demonstration transport "
              "options for the current UI. Real-time "
              "availability, prices and boarding/"
              "dropping points will be connected "
              "through approved transport APIs later.",
              style: TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: Colors.grey.shade700,
              ),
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
