import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../models/passenger_model.dart';
import '../../models/seat_model.dart';
import '../../services/api_config.dart';
import '../../theme/glass_theme.dart';

/// Pick your seats, the way every Indian bus app works.
///
/// The layout is real: sleeper coaches are 2+1 across two decks with
/// lower berths priced above upper; seaters are 2+2 on one deck.
///
/// Availability is not real. Live seat status changes minute to minute
/// and only the operator knows it, which needs a booking-partner
/// integration Batasari does not have. The screen says so rather than
/// implying these seats are held for anyone.
class SeatSelectionScreen extends StatefulWidget {
  final String busId;
  final String operatorName;
  final String vehicleType;
  final double basePrice;

  /// Seats must be chosen for every passenger, and a man cannot take a
  /// seat reserved for women.
  final List<Passenger> passengers;

  const SeatSelectionScreen({
    super.key,
    required this.busId,
    required this.operatorName,
    required this.vehicleType,
    required this.basePrice,
    required this.passengers,
  });

  @override
  State<SeatSelectionScreen> createState() => _SeatSelectionScreenState();
}

class _SeatSelectionScreenState extends State<SeatSelectionScreen> {
  SeatLayout? layout;

  bool loading = true;

  String? error;

  final Set<String> selected = {};

  int get needed => widget.passengers.isEmpty ? 1 : widget.passengers.length;

  /// How many of the travellers are women, which caps how many
  /// ladies-only seats can be taken.
  int get womenCount => widget.passengers
      .where((p) => (p.gender ?? "").toLowerCase() == "female")
      .length;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final uri =
          Uri.parse(
            "${ApiConfig.baseUrl}/api/transport/${widget.busId}/seats",
          ).replace(
            queryParameters: {
              "price": widget.basePrice.toString(),
              "vehicleType": widget.vehicleType,
            },
          );

      final response = await http.get(uri).timeout(const Duration(seconds: 20));

      if (!mounted) {
        return;
      }

      if (response.statusCode != 200) {
        setState(() {
          loading = false;
          error = "Could not load the seat map (${response.statusCode}).";
        });
        return;
      }

      final body = jsonDecode(response.body) as Map<String, dynamic>;

      setState(() {
        layout = SeatLayout.fromJson(body["seats"] as List<dynamic>);
        loading = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        loading = false;
        error =
            "Could not reach the server.\n\n"
            "${e.toString().replaceFirst("Exception: ", "")}";
      });
    }
  }

  // ============================================================
  // SELECTION RULES
  // ============================================================

  void _toggle(Seat seat) {
    if (!seat.isAvailable) {
      return;
    }

    if (selected.contains(seat.id)) {
      setState(() => selected.remove(seat.id));
      return;
    }

    if (selected.length >= needed) {
      _say(
        needed == 1
            ? "You only need one seat. Tap the selected one to change it."
            : "You have picked $needed seats. Tap one to change it.",
      );
      return;
    }

    // Ladies-only seats exist because operators reserve them. Letting a
    // group of men book them would mean a refused boarding, not a
    // clever workaround.
    if (seat.ladiesOnly) {
      final takenLadies = _selectedSeats().where((s) => s.ladiesOnly).length;

      if (takenLadies >= womenCount) {
        _say(
          womenCount == 0
              ? "This seat is reserved for women travellers."
              : "You have already picked a seat for each woman in your group.",
        );
        return;
      }
    }

    setState(() => selected.add(seat.id));
  }

  List<Seat> _selectedSeats() {
    final all = layout?.seats ?? const <Seat>[];
    return all.where((s) => selected.contains(s.id)).toList();
  }

  double get total =>
      _selectedSeats().fold<double>(0, (sum, s) => sum + s.price);

  void _say(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _confirm() {
    final picked = _selectedSeats();

    if (picked.length != needed) {
      _say("Pick $needed ${needed == 1 ? "seat" : "seats"} to continue.");
      return;
    }

    Navigator.pop(context, picked);
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Select seats"),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(20),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              widget.operatorName,
              style: TextStyle(fontSize: 12.5, color: context.glass.ink2),
            ),
          ),
        ),
      ),

      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
          ? _errorState()
          : _seatMap(),

      bottomNavigationBar: (loading || error != null) ? null : _bottomBar(),
    );
  }

  Widget _errorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.wifi_off, size: 48, color: context.glass.ink3),
            const SizedBox(height: 14),
            Text(
              error!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: context.glass.ink2,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton(onPressed: _load, child: const Text("Try again")),
          ],
        ),
      ),
    );
  }

  Widget _seatMap() {
    final map = layout!;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        _legend(),

        const SizedBox(height: 18),

        if (map.hasUpperDeck)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _deck(SeatDeck.lower, map.lower)),
              const SizedBox(width: 12),
              Expanded(child: _deck(SeatDeck.upper, map.upper)),
            ],
          )
        else
          _deck(SeatDeck.lower, map.lower),

        const SizedBox(height: 18),

        // Said plainly. Showing a seat map implies these seats are real
        // and held; they are neither.
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: context.glass.orangeWash,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: context.glass.orange.withValues(alpha: 0.32),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline,
                size: 17,
                color: context.glass.orange,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  "Seat availability shown here is demonstration data. "
                  "Batasari cannot hold or book a seat yet - book with "
                  "the operator to confirm.",
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: Color(0xFF92400E),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ============================================================
  // DECK
  // ============================================================

  Widget _deck(SeatDeck deck, List<Seat> seats) {
    if (seats.isEmpty) {
      return const SizedBox.shrink();
    }

    final rows = seats.map((s) => s.row).toSet().toList()..sort();

    final columns = seats.map((s) => s.column).toSet().toList()..sort();

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.glass.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  deck.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: context.glass.ink,
                  ),
                ),
              ),
              if (deck == SeatDeck.lower)
                Icon(
                  Icons.airline_seat_recline_normal,
                  size: 18,
                  color: context.glass.ink3,
                ),
            ],
          ),

          const SizedBox(height: 12),

          for (final r in rows) ...[
            Row(
              children: [
                for (final c in columns)
                  Expanded(
                    child: Builder(
                      builder: (_) {
                        final match = seats.where(
                          (s) => s.row == r && s.column == c,
                        );

                        // A gap in the grid is the aisle.
                        if (match.isEmpty) {
                          return const SizedBox(height: 44);
                        }

                        return _seatTile(match.first);
                      },
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }

  Widget _seatTile(Seat seat) {
    final isSelected = selected.contains(seat.id);

    final sold = !seat.isAvailable;

    final Color border;
    final Color fill;
    final Color text;

    if (sold) {
      border = context.glass.line;
      fill = context.glass.line;
      text = context.glass.ink3;
    } else if (isSelected) {
      border = context.glass.brand;
      fill = context.glass.brand;
      text = Colors.white;
    } else if (seat.ladiesOnly) {
      border = const Color(0xFFF9A8D4);
      fill = const Color(0xFFFDF2F8);
      text = const Color(0xFFBE185D);
    } else {
      border = context.glass.success.withValues(alpha: 0.3);
      fill = Colors.white;
      text = context.glass.success;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: GestureDetector(
        onTap: sold ? null : () => _toggle(seat),
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: fill,
            border: Border.all(color: border, width: isSelected ? 2 : 1.2),
            // Sleeper berths are long; seaters are square-ish. The shape
            // is how people tell them apart at a glance.
            borderRadius: BorderRadius.circular(
              seat.kind == SeatKind.sleeper ? 8 : 6,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                seat.label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: text,
                ),
              ),
              if (!sold)
                Text(
                  "₹${seat.price.round()}",
                  style: TextStyle(fontSize: 9, color: text),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // LEGEND
  // ============================================================

  Widget _legend() {
    return Wrap(
      spacing: 14,
      runSpacing: 8,
      children: [
        _legendChip(
          "Available",
          Colors.white,
          context.glass.success.withValues(alpha: 0.3),
        ),
        _legendChip("Selected", context.glass.brand, context.glass.brand),
        _legendChip("Sold", context.glass.line, context.glass.line),
        _legendChip(
          "Women only",
          const Color(0xFFFDF2F8),
          const Color(0xFFF9A8D4),
        ),
      ],
    );
  }

  Widget _legendChip(String label, Color fill, Color border) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: fill,
            border: Border.all(color: border, width: 1.4),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(fontSize: 11.5, color: context.glass.ink2),
        ),
      ],
    );
  }

  // ============================================================
  // BOTTOM BAR
  // ============================================================

  Widget _bottomBar() {
    final picked = _selectedSeats();

    final ready = picked.length == needed;

    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        12 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: context.glass.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  picked.isEmpty
                      ? "Pick $needed ${needed == 1 ? "seat" : "seats"}"
                      : picked.map((s) => s.label).join(", "),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: context.glass.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  picked.isEmpty
                      ? "${layout?.availableCount ?? 0} seats free"
                      : "₹${total.round()} · ${picked.length} of $needed",
                  style: TextStyle(fontSize: 12, color: context.glass.ink2),
                ),
              ],
            ),
          ),

          const SizedBox(width: 12),

          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: ready ? _confirm : null,
              child: const Text("Continue"),
            ),
          ),
        ],
      ),
    );
  }
}
