import '../data/destination_data.dart';
import '../data/place_coordinates.dart';
import 'destination_model.dart';
import 'nearby_place_model.dart';

/// What a trip will roughly cost, from what the traveller picked.
///
/// Kept out of the Plan a trip screen so the arithmetic can be tested on
/// its own: per person, rooms shared two to a bed, a car's fuel split
/// four ways, a return journey for every fare. Train and flight fares
/// come in live; stay and food are the traveller's own budget; bus, car
/// and local travel use the typical figures in [TripRates], and the
/// screen labels them estimates.

/// Indian grouping: 1,23,456.
String formatRupees(num value) {
  final v = value.round();
  final negative = v < 0;
  final s = v.abs().toString();

  if (s.length <= 3) return "${negative ? "-" : ""}₹$s";

  final last3 = s.substring(s.length - 3);
  var rest = s.substring(0, s.length - 3);
  final groups = <String>[];

  while (rest.length > 2) {
    groups.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }

  if (rest.isNotEmpty) groups.insert(0, rest);

  return "${negative ? "-" : ""}₹${groups.join(",")},$last3";
}

enum TravelWay { train, bus, car, flight }

extension TravelWayText on TravelWay {
  String get label => switch (this) {
    TravelWay.train => "Train",
    TravelWay.bus => "Bus",
    TravelWay.car => "Self-drive car",
    TravelWay.flight => "Flight",
  };
}

/// One tap that picks the way there.
enum TripStyle { budget, comfort, premium }

extension TripStyleText on TripStyle {
  String get label => switch (this) {
    TripStyle.budget => "Budget",
    TripStyle.comfort => "Comfort",
    TripStyle.premium => "Premium",
  };

  String get blurb => switch (this) {
    TripStyle.budget => "Cheapest way there",
    TripStyle.comfort => "Train or bus",
    TripStyle.premium => "Fastest way there",
  };
}

/// Typical 2026 figures for South India, used only where nothing live
/// exists. Each is per person unless it says otherwise.
class TripRates {
  TripRates._();

  /// State bus, express to AC sleeper, per km.
  static const double busLowPerKm = 1.1;
  static const double busHighPerKm = 2.0;

  /// Fuel plus a share of tolls for a hatchback, per km per car.
  static const double carPerKm = 8.0;
  static const int carSeats = 4;

  /// The middle of the bus range: the road to or from a station or
  /// airport out of town, per km per person.
  static const double busMidPerKm = (busLowPerKm + busHighPerKm) / 2;

  /// A station or airport this close is in town: local travel covers it.
  static const int inTownKm = 15;

  /// Autos, cabs and local buses at the destination, per person per day.
  static const int localPerDay = 250;

  /// Closer than this, bus and car aren't a trip - it's local travel.
  static const int minRoadTripKm = 25;
}

enum CostKind { travel, stay, food, local, tickets }

/// How a trip's cost divides between the people who go (Lokesh, 3 Dec
/// 2026: "per person cost and for all the split... built carefully and
/// very logically").
///
/// Some costs are each person's own: a train or bus ticket, food, entry
/// tickets - the same however many go. Others are shared: a room holds
/// two, a car four, so each person's share of them changes as people
/// join. One rule for Plan a trip and for a posted trip, so the two
/// always agree: a trip planned for four and posted shows the same
/// figure once four are going.
class CostSplit {
  const CostSplit({this.each = 0, this.room = 0, this.car = 0, this.fixed = 0});

  /// Each person's own costs: their ticket, food, entry tickets.
  final double each;

  /// One room for the whole stay. Two to a room.
  final double room;

  /// One car there and back: fuel and tolls. [TripRates.carSeats] to a car.
  final double car;

  /// Shared costs that are the same however many go - a booking the
  /// organiser makes for the group.
  final double fixed;

  static int roomsFor(int going) => (going / 2).ceil();

  static int carsFor(int going) => (going / TripRates.carSeats).ceil();

  /// Nothing to split: the same per person however many go.
  bool get isEven => room == 0 && car == 0 && fixed == 0;

  bool get isEmpty => each == 0 && isEven;

  /// Everything shared, when [going] people go.
  double sharedFor(int going) {
    final n = going < 1 ? 1 : going;

    return fixed + room * roomsFor(n) + car * carsFor(n);
  }

  /// One person's equal part of what's shared.
  double shareFor(int going) {
    final n = going < 1 ? 1 : going;

    return sharedFor(n) / n;
  }

  /// What one person pays in all when [going] people go.
  double perPersonFor(int going) => each + shareFor(going);

  /// What everyone pays together.
  double totalFor(int going) {
    final n = going < 1 ? 1 : going;

    return each * n + sharedFor(n);
  }
}

/// One line of the plan's receipt, per person.
class CostLine {
  const CostLine(this.kind, this.label, this.perPerson);

  final CostKind kind;
  final String label;
  final double perPerson;
}

/// The money side of a trip: how long, how many, and the prices to work
/// with. Immutable - the screen makes a new one when anything changes.
class TripEstimate {
  const TripEstimate({
    required this.days,
    required this.travellers,
    this.trainOneWay,
    this.flightOneWay,
    this.roadKm,
    this.trainRoadKm,
    this.flightRoadKm,
  });

  /// At least 1. A day trip has no nights.
  final int days;

  /// At least 1.
  final int travellers;

  /// Cheapest live fare one way, per person - null when there isn't one.
  final double? trainOneWay;
  final double? flightOneWay;

  /// Road distance one way, or null when unknown.
  final int? roadKm;

  /// One way, by road, to and from the stations or airports when they
  /// are out of town (Munnar's nearest airport is Kochi, about 110 km
  /// away). Added to that fare; null or 0 when both are in town.
  final int? trainRoadKm;
  final int? flightRoadKm;

  int get nights => days > 1 ? days - 1 : 0;

  /// Two to a room.
  int get rooms => (travellers / 2).ceil();

  bool get isRoadTrip => (roadKm ?? 0) >= TripRates.minRoadTripKm;

  /// Same town, or next door: there's no getting there to pay for.
  bool get isLocal => roadKm != null && roadKm! < TripRates.minRoadTripKm;

  /// There and back, per person, low and high.
  (double, double)? get busRange => isRoadTrip
      ? (
          roadKm! * TripRates.busLowPerKm * 2,
          roadKm! * TripRates.busHighPerKm * 2,
        )
      : null;

  /// There and back by road, per person, for stations or airports out
  /// of town - priced like the bus.
  double roadPartPerPerson(int? km) =>
      km == null || km <= 0 ? 0 : km * 2 * TripRates.busMidPerKm;

  /// There and back, per person, or null when this way isn't available.
  /// A bus is a range, so it counts as the middle of it. Train and flight
  /// include the road to and from stations or airports out of town.
  double? wayPerPerson(TravelWay way) {
    switch (way) {
      case TravelWay.train:
        return trainOneWay == null
            ? null
            : trainOneWay! * 2 + roadPartPerPerson(trainRoadKm);
      case TravelWay.flight:
        return flightOneWay == null
            ? null
            : flightOneWay! * 2 + roadPartPerPerson(flightRoadKm);
      case TravelWay.bus:
        final range = busRange;
        return range == null ? null : (range.$1 + range.$2) / 2;
      case TravelWay.car:
        if (!isRoadTrip) return null;
        final cars = (travellers / TripRates.carSeats).ceil();
        return roadKm! * 2 * TripRates.carPerKm * cars / travellers;
    }
  }

  List<TravelWay> get availableWays => [
    for (final way in TravelWay.values)
      if (wayPerPerson(way) != null) way,
  ];

  TravelWay? get cheapestWay {
    TravelWay? best;
    double? bestValue;

    for (final way in availableWays) {
      final value = wayPerPerson(way)!;

      if (bestValue == null || value < bestValue) {
        best = way;
        bestValue = value;
      }
    }

    return best;
  }

  /// The traveller's stay budget, per room per night, two to a room.
  double stayPerPerson(int perRoomNight) =>
      nights == 0 ? 0 : perRoomNight * rooms * nights / travellers;

  /// The traveller's food budget, per person per day.
  double foodPerPerson(int perDay) => perDay * days.toDouble();

  double get localPerPerson => (TripRates.localPerDay * days).toDouble();

  /// The way there a style picks, or null when none is available.
  TravelWay? wayFor(TripStyle style) {
    TravelWay? first(List<TravelWay> order) {
      for (final way in order) {
        if (wayPerPerson(way) != null) return way;
      }
      return null;
    }

    return switch (style) {
      TripStyle.budget => cheapestWay,
      TripStyle.comfort => first(const [
        TravelWay.train,
        TravelWay.bus,
        TravelWay.car,
        TravelWay.flight,
      ]),
      TripStyle.premium => first(const [
        TravelWay.flight,
        TravelWay.car,
        TravelWay.train,
        TravelWay.bus,
      ]),
    };
  }

  /// The style that picks this way, or null for the traveller's own pick.
  /// When several do, the first (Budget) is shown.
  TripStyle? styleOf(TravelWay? way) {
    if (way == null) return null;

    for (final style in TripStyle.values) {
      if (wayFor(style) == way) return style;
    }

    return null;
  }

  /// Everything picked, as receipt lines per person. [stay] is the budget
  /// per room per night and [food] per person per day; null or 0 leaves
  /// them out, as do zero amounts.
  List<CostLine> lines({
    TravelWay? way,
    int? stay,
    int? food,
    bool local = false,
    int tickets = 0,
  }) {
    final wayCost = way == null ? null : wayPerPerson(way);

    return [
      if (way != null && wayCost != null)
        CostLine(CostKind.travel, "${way.label} · there and back", wayCost),
      if (stay != null && stay > 0 && nights > 0)
        CostLine(
          CostKind.stay,
          "Stay · ${formatRupees(stay)} a night",
          stayPerPerson(stay),
        ),
      if (food != null && food > 0)
        CostLine(
          CostKind.food,
          "Food · ${formatRupees(food)} a day",
          foodPerPerson(food),
        ),
      if (local) CostLine(CostKind.local, "Local travel", localPerPerson),
      if (tickets > 0)
        CostLine(CostKind.tickets, "Entry tickets", tickets.toDouble()),
    ];
  }

  /// The same picks as [lines], as what each person pays for themselves
  /// and what is shared - so the cost can be worked out for any number
  /// of people. For [travellers] people it comes to the sum of [lines].
  CostSplit split({TravelWay? way, int? stay, int? food, int tickets = 0}) {
    final wayCost = way == null ? null : wayPerPerson(way);
    final byCar = way == TravelWay.car && wayCost != null;

    return CostSplit(
      each:
          (wayCost != null && !byCar ? wayCost : 0.0) +
          (food != null && food > 0 ? foodPerPerson(food) : 0.0) +
          (tickets > 0 ? tickets.toDouble() : 0.0),
      room: stay != null && stay > 0 && nights > 0
          ? (stay * nights).toDouble()
          : 0.0,
      car: byCar ? roadKm! * 2 * TripRates.carPerKm : 0.0,
    );
  }
}

/// The guide for a place, if there is one - by name or a known alias.
Destination? guideFor(String name) {
  final key = placeKey(name);

  if (key.isEmpty) return null;

  const guideAliases = {
    "kuntala waterfall": "kuntala",
    "kalaburagi": "gulbarga",
    "tirumala": "tirupati",
  };

  final wanted = guideAliases[key] ?? key;

  for (final d in destinations) {
    if (d.name.toLowerCase() == wanted) return d;
  }

  return null;
}

bool _isHyderabad(String key) => key == "hyderabad" || key == "secunderabad";

/// Road distance one way between two places, in km.
///
/// From Hyderabad to a guide place, the guide's own road distance;
/// otherwise an estimate from the two places' positions. Null when
/// neither is known - the screen then simply has no bus or car figure.
int? roadKmBetween(String from, String to) {
  final a = placeKey(from);
  final b = placeKey(to);

  if (a.isEmpty || b.isEmpty) return null;
  if (a == b) return 0;

  final toGuide = guideFor(to);
  if (_isHyderabad(a) && toGuide?.distanceKm != null) {
    return toGuide!.distanceKm;
  }

  final fromGuide = guideFor(from);
  if (_isHyderabad(b) && fromGuide?.distanceKm != null) {
    return fromGuide!.distanceKm;
  }

  return roadKmFromCoordinates(from, to);
}

/// How far a guide place is from its town, for ordering ("6 km" -> 6).
double placeDistanceKm(NearbyPlace place) {
  final match = RegExp(r"[\d.]+").firstMatch(place.distance);
  return double.tryParse(match?.group(0) ?? "") ?? 0;
}

/// The guide's places split across the trip's days, nearest first - a
/// suggested day-by-day plan, never more days than the trip has.
List<List<NearbyPlace>> planDays(Destination guide, int days) {
  final places = [...guide.nearbyPlaces]
    ..sort((a, b) => placeDistanceKm(a).compareTo(placeDistanceKm(b)));

  if (places.isEmpty) return const [];

  final dayCount = days < 1 ? 1 : days;
  final perDay = (places.length / dayCount).ceil();

  return [
    for (var i = 0; i < places.length; i += perDay)
      places.sublist(
        i,
        i + perDay > places.length ? places.length : i + perDay,
      ),
  ];
}
