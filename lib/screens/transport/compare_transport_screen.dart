import 'package:flutter/material.dart';

import '../../models/companion_trip_model.dart';
import '../../models/transport_model.dart';
import '../../services/companion_trip_service.dart';
import '../../widgets/companion_trip_card.dart';
import '../../widgets/demo_data_notice.dart';
import '../explore/companion_trip_detail_screen.dart';
import '../../theme/app_theme.dart';

/// Side-by-side comparison of 2-5 transport options.
///
/// Laid out row-for-row against the owner's own written spec: "Bus 1 /
/// Bus 2" column headers, then Provider, Departure, Arrival, Duration,
/// Seat type, Rating, Price, Cancellation, and a "Book this bus" action
/// under each column. Trains and flights use the same table with their
/// own word ("Train 1", "Book this flight") and without the Rating and
/// Cancellation rows, which only a bus operator's feed would fill.
///
/// A picker, not a second booking path: the Book button pops back with
/// the chosen option's original index in TransportSelectionScreen's own
/// list, and that screen carries it through the exact same
/// selectTransport -> addToTrip flow a normal card tap would - boarding
/// and dropping point selection included. Nothing here talks to a
/// booking API directly.
class CompareTransportScreen extends StatefulWidget {
  /// The options being compared, 2-5 items.
  final List<TransportModel> options;

  /// [options][i]'s position in the caller's transportOptions list -
  /// parallel to options, same length, same order. Handed back
  /// unchanged so the caller never has to search for the option again.
  final List<int> optionIndices;

  final String fromCity;
  final String destination;

  const CompareTransportScreen({
    super.key,
    required this.options,
    required this.optionIndices,
    required this.fromCity,
    required this.destination,
  });

  @override
  State<CompareTransportScreen> createState() => _CompareTransportScreenState();
}

class _CompareTransportScreenState extends State<CompareTransportScreen> {
  static const double _labelWidth = 88;

  // Below this a column starts clipping "6:00 PM" and the Book button
  // label, so the table switches to horizontal scrolling rather than
  // squeezing. Two columns fit any phone; five never will.
  static const double _minColumnWidth = 128;

  static const Color _blue = AppTheme.primary;
  static const Color _stripe = Color(0xFFF7F8FC);

  List<CompanionTrip>? companions;

  /// "Train", "Flight" or "Bus" when every option is the same kind -
  /// the normal case, since Choose Transport lists one kind at a time -
  /// and "Option" for a mix. It used to say "Bus" for everything,
  /// flights and trains included.
  String get _kind {
    final kinds = widget.options
        .map((o) => o.transportType.toLowerCase())
        .toSet();

    if (kinds.length != 1) return "Option";

    return switch (kinds.first) {
      "train" => "Train",
      "flight" => "Flight",
      "bus" => "Bus",
      _ => "Option",
    };
  }

  bool get _isBus => _kind == "Bus";

  /// IRCTC's class codes, as most people know them.
  static const Map<String, String> _trainClasses = {
    "1A": "AC First Class",
    "2A": "AC 2 Tier",
    "3A": "AC 3 Tier",
    "3E": "AC 3 Economy",
    "CC": "AC Chair Car",
    "EC": "Executive Chair Car",
    "SL": "Sleeper",
    "2S": "Second Sitting",
    "FC": "First Class",
  };

  String _seatText(TransportModel option) {
    final raw = option.vehicleType.trim();
    final train = _trainClasses[raw.toUpperCase()];

    if (option.transportType.toLowerCase() == "train" && train != null) {
      return "$train ($raw)";
    }

    // Flight feeds shout ("ECONOMY CLASS").
    if (raw.length > 3 && raw == raw.toUpperCase()) {
      return raw[0] + raw.substring(1).toLowerCase();
    }

    return raw;
  }

  @override
  void initState() {
    super.initState();
    _loadCompanions();
  }

  Future<void> _loadCompanions() async {
    final result = await CompanionTripService.browse(
      city: widget.fromCity,
      destination: widget.destination,
    );

    if (!mounted) return;

    setState(() => companions = result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _stripe,

      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              "Compare",
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),

            const SizedBox(height: 2),

            Text(
              "${widget.fromCity} → ${widget.destination}",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),

      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          _verdict(),

          const SizedBox(height: 14),

          LayoutBuilder(
            builder: (context, constraints) {
              // 24 = the table container's own horizontal padding.
              final free = constraints.maxWidth - _labelWidth - 24;
              final even = free / widget.options.length;
              final fits = even >= _minColumnWidth;
              final table = _table(fits ? even : _minColumnWidth);

              return fits
                  ? table
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: table,
                    );
            },
          ),

          const SizedBox(height: 12),

          if (_isBus) ...[
            _footnote(),
            const SizedBox(height: 16),
          ] else
            const SizedBox(height: 4),

          DemoDataNotice(options: widget.options),

          const SizedBox(height: 26),

          _companionSection(),
        ],
      ),
    );
  }

  // ============================================================
  // VERDICT
  // ============================================================

  /// The one line a comparison exists to produce. Derived from the
  /// fares already on screen - nothing here is looked up or invented.
  Widget _verdict() {
    final prices = widget.options.map((o) => o.price).toList();

    final low = prices.reduce((a, b) => a < b ? a : b);
    final high = prices.reduce((a, b) => a > b ? a : b);

    final gap = (high - low).round();
    final cheapest = _cheapestIndex() + 1;

    final String message;

    if (gap == 0) {
      message = "Same fare either way - compare on timing and seat type.";
    } else if (widget.options.length == 2) {
      message = "$_kind $cheapest is ₹$gap cheaper.";
    } else {
      message = "$_kind $cheapest is the cheapest, by ₹$gap.";
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: _blue.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.compare_arrows_rounded, size: 19, color: _blue),

          const SizedBox(width: 10),

          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1E3A8A),
              ),
            ),
          ),
        ],
      ),
    );
  }

  int _cheapestIndex() {
    var index = 0;

    for (var i = 1; i < widget.options.length; i++) {
      if (widget.options[i].price < widget.options[index].price) {
        index = i;
      }
    }

    return index;
  }

  // ============================================================
  // TABLE
  // ============================================================

  Widget _table(double columnWidth) {
    final options = widget.options;

    // Only worth flagging when the fares actually differ.
    final flagCheapest = options.map((o) => o.price).toSet().length > 1
        ? _cheapestIndex()
        : -1;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(12),

      child: Table(
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        columnWidths: {
          0: const FixedColumnWidth(_labelWidth),
          for (var i = 0; i < options.length; i++)
            i + 1: FixedColumnWidth(columnWidth),
        },

        children: [
          _headerRow(),

          _dataRow(
            "Provider",
            options.map(_providerCell).toList(),
            striped: true,
          ),

          _dataRow(
            "Departure",
            options.map((o) => _value(o.departure)).toList(),
          ),

          _dataRow(
            "Arrival",
            options.map((o) => _value(o.arrival)).toList(),
            striped: true,
          ),

          _dataRow("Duration", options.map((o) => _value(o.duration)).toList()),

          _dataRow(
            "Seat type",
            options.map((o) => _value(_seatText(o))).toList(),
            striped: true,
          ),

          // Rating and Cancellation are in the owner's spec and keep
          // their place in the layout, but no field on TransportModel
          // carries either - both arrive with a real operator feed. A
          // blank beats a plausible-looking number nobody measured.
          if (_isBus)
            _dataRow("Rating", options.map((_) => _pending()).toList()),

          _dataRow("Price", [
            for (var i = 0; i < options.length; i++)
              _priceCell(options[i], best: i == flagCheapest),
          ], striped: _isBus),

          if (_isBus)
            _dataRow("Cancellation", options.map((_) => _pending()).toList()),

          _bookRow(),
        ],
      ),
    );
  }

  TableRow _headerRow() {
    return TableRow(
      children: [
        const SizedBox.shrink(),

        for (var i = 0; i < widget.options.length; i++)
          Padding(
            padding: const EdgeInsets.fromLTRB(5, 2, 5, 10),
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(vertical: 7),
              decoration: BoxDecoration(
                color: _blue.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                "$_kind ${i + 1}",
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: _blue,
                ),
              ),
            ),
          ),
      ],
    );
  }

  TableRow _dataRow(String label, List<Widget> cells, {bool striped = false}) {
    return TableRow(
      decoration: striped
          ? BoxDecoration(
              color: _stripe,
              borderRadius: BorderRadius.circular(9),
            )
          : null,

      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 11, 6, 11),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: Colors.grey.shade600,
            ),
          ),
        ),

        for (final cell in cells)
          Padding(
            padding: const EdgeInsets.fromLTRB(5, 11, 5, 11),
            child: cell,
          ),
      ],
    );
  }

  TableRow _bookRow() {
    return TableRow(
      children: [
        const SizedBox.shrink(),

        for (var i = 0; i < widget.options.length; i++)
          Padding(
            padding: const EdgeInsets.fromLTRB(5, 12, 5, 2),
            child: _bookButton(widget.optionIndices[i]),
          ),
      ],
    );
  }

  Widget _providerCell(TransportModel option) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          option.operatorName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
        ),

        const SizedBox(height: 5),

        // Reads straight off isGovernment, the same field and colours
        // Choose Transport already uses - nothing new is claimed here.
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: option.isGovernment
                ? Colors.green.withValues(alpha: 0.09)
                : AppTheme.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            option.isGovernment ? "Government" : "Private",
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: option.isGovernment ? Colors.green : AppTheme.primary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _value(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: Colors.black87,
      ),
    );
  }

  Widget _priceCell(TransportModel option, {required bool best}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "₹${option.price.round()}",
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w900,
            color: best ? const Color(0xFF15803D) : Colors.black87,
          ),
        ),

        if (best) ...[
          const SizedBox(height: 4),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.green.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Text(
              "Cheapest",
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF15803D),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _pending() {
    return Text(
      "—",
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: Colors.grey.shade400,
      ),
    );
  }

  Widget _bookButton(int optionIndex) {
    return SizedBox(
      height: 40,
      child: ElevatedButton(
        onPressed: () => Navigator.pop(context, optionIndex),
        style: ElevatedButton.styleFrom(
          backgroundColor: _blue,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
          ),
        ),

        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _kind == "Option"
                    ? "Choose this"
                    : "Book this ${_kind.toLowerCase()}",
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),

              const SizedBox(width: 4),

              const Icon(Icons.arrow_forward_rounded, size: 14),
            ],
          ),
        ),
      ),
    );
  }

  Widget _footnote() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline_rounded, size: 14, color: Colors.grey.shade500),

        const SizedBox(width: 7),

        Expanded(
          child: Text(
            "Rating and cancellation charges come from the bus operator's "
            "own feed, which Batasari does not have yet. Those two rows "
            "stay blank rather than showing a number nobody measured.",
            style: TextStyle(
              fontSize: 11.5,
              height: 1.45,
              color: Colors.grey.shade600,
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // COMPANIONS
  // ============================================================

  /// Real Batasari travellers on this route, not a marketing strip -
  /// renders nothing when the list is empty, the same rule Home's
  /// "Travelling soon" section applies for the same reason.
  Widget _companionSection() {
    final list = companions;

    if (list == null || list.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: _blue.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(Icons.groups_rounded, size: 17, color: _blue),
            ),

            const SizedBox(width: 10),

            const Expanded(
              child: Text(
                "Travellers going your way",
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),

        const SizedBox(height: 8),

        Text(
          "${list.length} Batasari "
          "${list.length == 1 ? "traveller is" : "travellers are"} "
          "heading ${widget.fromCity} → ${widget.destination} around this "
          "time. Join them and split the cost instead of travelling alone.",
          style: TextStyle(
            fontSize: 12,
            height: 1.45,
            color: Colors.grey.shade600,
          ),
        ),

        const SizedBox(height: 12),

        ...list.map(
          (trip) => CompanionTripCard(
            trip: trip,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => CompanionTripDetailScreen(tripId: trip.id),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
