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
