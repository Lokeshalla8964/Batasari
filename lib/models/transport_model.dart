class TransportModel {
  final String id;
  final String provider;
  final String operatorName;
  final String transportType;
  final String vehicleType;

  final String departure;
  final String arrival;
  final String duration;

  final double price;

  final String? providerBookingUrl;

  final bool isGovernment;

  // True when a real provider (e.g. RailRadar) priced this option for
  // the requested date, rather than it coming from the static demo
  // catalogue. Absent/false for every demo entry.
  final bool isLive;

  // Free-text extra detail (fare breakdown, layover count, connection
  // notes) - already sent by the backend for every option but was
  // previously dropped here unread.
  final String? routeNote;

  final List<BoardingPoint> boardingPoints;
  final List<DroppingPoint> droppingPoints;

  TransportModel({
    required this.id,
    required this.provider,
    required this.operatorName,
    required this.transportType,
    required this.vehicleType,
    required this.departure,
    required this.arrival,
    required this.duration,
    required this.price,
    this.providerBookingUrl,
    required this.isGovernment,
    this.isLive = false,
    this.routeNote,
    required this.boardingPoints,
    required this.droppingPoints,
  });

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

  /// The seat or class as people say it: a train's "CC" is "AC Chair
  /// Car (CC)", and a flight feed's "ECONOMY CLASS" is "Economy class".
  String get seatLabel {
    final raw = vehicleType.trim();
    final train = _trainClasses[raw.toUpperCase()];

    if (transportType.toLowerCase() == "train" && train != null) {
      return "$train ($raw)";
    }

    if (raw.length > 3 && raw == raw.toUpperCase()) {
      return raw[0] + raw.substring(1).toLowerCase();
    }

    return raw;
  }
}

// ============================================================
// BOARDING POINT
// ============================================================

class BoardingPoint {
  final String id;
  final String name;
  final String time;

  BoardingPoint({required this.id, required this.name, required this.time});
}

// ============================================================
// DROPPING POINT
// ============================================================

class DroppingPoint {
  final String id;
  final String name;
  final String time;

  DroppingPoint({required this.id, required this.name, required this.time});
}
