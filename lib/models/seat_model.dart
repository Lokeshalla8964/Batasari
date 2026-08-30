/// One seat on a bus.
///
/// Mirrors how Indian operators actually lay a bus out: two decks,
/// seats that are either seater or sleeper, and per-seat pricing
/// (a lower-deck sleeper usually costs more than an upper-deck one).
///
/// Availability here is demonstration data. Real seat availability
/// changes minute to minute and only the operator knows it - that
/// needs a booking-partner integration, which Batasari does not have.
/// The layout and the selection rules are real; the "sold" flags are
/// not.
class Seat {
  final String id;

  /// Shown on the ticket, e.g. "L5", "U12".
  final String label;

  final SeatDeck deck;

  final SeatKind kind;

  /// Row and column in the deck grid. Column 2 is the aisle on a
  /// 2+1 sleeper, which is why seats are placed rather than flowed.
  final int row;
  final int column;

  final double price;

  final SeatStatus status;

  /// Reserved for women. Indian operators mark these, and a man
  /// cannot book one.
  final bool ladiesOnly;

  const Seat({
    required this.id,
    required this.label,
    required this.deck,
    required this.kind,
    required this.row,
    required this.column,
    required this.price,
    required this.status,
    this.ladiesOnly = false,
  });

  bool get isAvailable => status == SeatStatus.available;

  factory Seat.fromJson(Map<String, dynamic> json) {
    return Seat(
      id: json["id"]?.toString() ?? "",
      label: json["label"]?.toString() ?? "",
      deck: json["deck"]?.toString() == "upper"
          ? SeatDeck.upper
          : SeatDeck.lower,
      kind: json["kind"]?.toString() == "sleeper"
          ? SeatKind.sleeper
          : SeatKind.seater,
      row: int.tryParse(json["row"]?.toString() ?? "") ?? 0,
      column: int.tryParse(json["column"]?.toString() ?? "") ?? 0,
      price: double.tryParse(json["price"]?.toString() ?? "") ?? 0,
      status: json["status"]?.toString() == "sold"
          ? SeatStatus.sold
          : SeatStatus.available,
      ladiesOnly: json["ladiesOnly"] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    "id": id,
    "label": label,
    "deck": deck == SeatDeck.upper ? "upper" : "lower",
    "kind": kind == SeatKind.sleeper ? "sleeper" : "seater",
    "row": row,
    "column": column,
    "price": price,
    "status": status == SeatStatus.sold ? "sold" : "available",
    "ladiesOnly": ladiesOnly,
  };
}

enum SeatDeck { lower, upper }

enum SeatKind { seater, sleeper }

enum SeatStatus { available, sold }

extension SeatKindLabel on SeatKind {
  String get label => this == SeatKind.sleeper ? "Sleeper" : "Seater";
}

extension SeatDeckLabel on SeatDeck {
  String get label => this == SeatDeck.upper ? "Upper deck" : "Lower deck";
}

/// The full seat map for one bus.
class SeatLayout {
  final List<Seat> seats;

  const SeatLayout({required this.seats});

  List<Seat> get lower =>
      seats.where((s) => s.deck == SeatDeck.lower).toList();

  List<Seat> get upper =>
      seats.where((s) => s.deck == SeatDeck.upper).toList();

  bool get hasUpperDeck => upper.isNotEmpty;

  int get availableCount => seats.where((s) => s.isAvailable).length;

  int get rowsIn0 => seats.isEmpty
      ? 0
      : seats.map((s) => s.row).reduce((a, b) => a > b ? a : b) + 1;

  static SeatLayout fromJson(List<dynamic> raw) {
    return SeatLayout(
      seats: raw
          .whereType<Map<String, dynamic>>()
          .map(Seat.fromJson)
          .toList(),
    );
  }
}
