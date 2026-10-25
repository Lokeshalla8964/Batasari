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

  // For the compare screen (25 Oct 2026). Sent by newer servers; older
  // answers leave them empty and the screen reads the fields above.

  /// A flight's airline, its code ("6E") and number ("6E 6127").
  final String? airline;
  final String? airlineCode;
  final String? flightNumber;

  /// Stops on the way (0 is non-stop) and where ("MAA").
  final int? stops;
  final String? stopCities;

  /// Minutes after midnight, for sorting; the trip's length in minutes.
  final int? departureMinutes;
  final int? durationMinutes;
  final bool arrivalNextDay;

  /// Every site selling this flight, cheapest first - the first is
  /// [seller], and [providerBookingUrl] opens it.
  final String? seller;
  final List<FareSeller> sellers;

  /// A fare people found in the last two days, rather than one asked
  /// for just now.
  final bool foundRecently;

  /// A train's classes and fares - "SL ₹380, 3A ₹1,010" - live or from
  /// Indian Railways' fare chart.
  final List<ClassFare> classes;

  /// "Rajdhani", "Superfast"; the days it runs ("mon"..."sun", all
  /// seven for a daily train).
  final String? trainType;
  final List<String> runDays;

  /// The train's number ("12735") and the station codes its fares were
  /// asked between ("SC", "YPR"), for pricing its other classes on a tap.
  final String? trainNumber;
  final String? fromCode;
  final String? toCode;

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
    this.airline,
    this.airlineCode,
    this.flightNumber,
    this.stops,
    this.stopCities,
    this.departureMinutes,
    this.durationMinutes,
    this.arrivalNextDay = false,
    this.seller,
    this.sellers = const [],
    this.foundRecently = false,
    this.classes = const [],
    this.trainType,
    this.runDays = const [],
    this.trainNumber,
    this.fromCode,
    this.toCode,
  });

  /// "Rajdhani Express" and "22692" from "Rajdhani Express (22692)".
  ({String name, String? number}) get trainNameAndNumber {
    final match = RegExp(r"^(.*?)\s*\((\d{4,5})\)\s*$").firstMatch(operatorName);

    return match == null
        ? (name: operatorName, number: trainNumber)
        : (name: match.group(1)!, number: match.group(2));
  }

  /// The lowest fare known for it: its cheapest priced class, or [price].
  /// Null when nothing is priced yet.
  double? get lowestFare {
    final fares = classFares.map((c) => c.fare).whereType<double>().where((f) => f > 0);

    if (fares.isNotEmpty) return fares.reduce((a, b) => a < b ? a : b);

    return price > 0 ? price : null;
  }

  /// The classes to show: the server's list, or the one class an older
  /// answer priced.
  List<ClassFare> get classFares => classes.isNotEmpty
      ? classes
      : [
          if (vehicleType.isNotEmpty && price > 0)
            ClassFare(code: vehicleType, fare: price, live: isLive),
        ];

  /// The trip's length in minutes, from [durationMinutes] or "11h 55m".
  int? get minutes {
    if (durationMinutes != null) return durationMinutes;

    final match = RegExp(r"(\d+)\s*h\s*(\d+)?").firstMatch(duration);

    if (match == null) return null;

    return int.parse(match.group(1)!) * 60 + int.parse(match.group(2) ?? "0");
  }

  /// Minutes after midnight it leaves, from [departureMinutes] or "5:25 PM".
  int? get leavesAt {
    if (departureMinutes != null) return departureMinutes;

    final match = RegExp(
      r"^(\d{1,2}):(\d{2})\s*(AM|PM)$",
      caseSensitive: false,
    ).firstMatch(departure.trim());

    if (match == null) return null;

    final hour = int.parse(match.group(1)!) % 12;
    final pm = match.group(3)!.toUpperCase() == "PM";

    return (hour + (pm ? 12 : 0)) * 60 + int.parse(match.group(2)!);
  }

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

/// One site selling a flight: "Trip.com, ₹3,340".
class FareSeller {
  const FareSeller({required this.name, required this.price, this.url});

  final String name;
  final double price;
  final String? url;
}

/// One class on a train and its fare. [live]: asked just now. [from]: a
/// starting price for a train whose fare rises with demand (Rajdhani,
/// Vande Bharat). [fare] null: not asked yet - a tap asks.
class ClassFare {
  const ClassFare({
    required this.code,
    required this.fare,
    this.live = false,
    this.from = false,
  });

  final String code;
  final double? fare;
  final bool live;
  final bool from;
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
