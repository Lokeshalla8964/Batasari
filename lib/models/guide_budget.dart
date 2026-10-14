import 'destination_model.dart';
import 'nearby_place_model.dart';
import 'trip_estimate.dart';

/// What a trip to a guide's place costs per person, worked out from where
/// the traveller is (Lokesh's list, item 18) - instead of one figure typed
/// in for everyone ("₹1200+"), which was far too high for some places and
/// the same wherever you started.
///
/// It adds: the bus there and back (nothing when it's close by), food,
/// autos and local buses, a room shared by two for an overnight trip, and
/// entry tickets of ₹100 or less. Bigger tickets - a boat ride, a safari,
/// rock climbing, a special darshan - are optional extras: listed, not
/// added. The same typical rates as Plan a trip ([TripRates]), so the two
/// never disagree. A rough guide, not a quote.
class GuideBudget {
  const GuideBudget({
    required this.days,
    required this.roadKm,
    required this.travel,
    required this.food,
    required this.local,
    required this.stay,
    required this.tickets,
    required this.ticketed,
    required this.extras,
  });

  /// Food, per person per day: street food to a sit-down meal.
  static const int foodLow = 300;
  static const int foodHigh = 500;

  /// A budget room to a mid-range one, per person per night, two to a
  /// room.
  static const int stayLow = 500;
  static const int stayHigh = 800;

  /// A ticket above this is an optional extra, not part of the budget.
  static const int ticketLimit = 100;

  final int days;

  /// By road from the traveller, or null when their location isn't known.
  final int? roadKm;

  /// The bus there and back, low and high; (0, 0) close by; null when
  /// where they start isn't known (then it's the costs there only).
  final (int, int)? travel;

  final (int, int) food;
  final int local;
  final (int, int) stay;
  final int tickets;

  /// The places whose tickets are in [tickets], and the ones left out.
  final List<NearbyPlace> ticketed;
  final List<NearbyPlace> extras;

  int get nights => days > 1 ? days - 1 : 0;

  bool get knowsTravel => travel != null;

  /// Per person, low and high, rounded to the nearest ₹100.
  (int, int) get total {
    final low = (travel?.$1 ?? 0) + food.$1 + local + stay.$1 + tickets;
    final high = (travel?.$2 ?? 0) + food.$2 + local + stay.$2 + tickets;
    return (_hundreds(low), _hundreds(high));
  }

  /// "₹700 – 1,000", or "₹600 – 900 + travel" when where the traveller
  /// starts isn't known.
  String get label {
    final (low, high) = total;
    final range = low == high
        ? formatRupees(low)
        : "${formatRupees(low)} – ${formatRupees(high).substring(1)}";
    return knowsTravel ? range : "$range + travel";
  }

  static int _hundreds(int rupees) {
    if (rupees <= 0) return 0;
    final rounded = ((rupees + 50) ~/ 100) * 100;
    return rounded < 100 ? 100 : rounded;
  }

  /// "1 Day" -> 1, "2 Days" -> 2; 1 when it can't be read.
  static int daysOf(String duration) {
    final digits = RegExp(r"\d+").firstMatch(duration)?.group(0);
    final days = int.tryParse(digits ?? "") ?? 1;
    return days < 1 ? 1 : days;
  }

  static GuideBudget of(Destination destination, {int? kmFromYou}) {
    final days = daysOf(destination.duration);
    final nights = days > 1 ? days - 1 : 0;

    (int, int)? travel;
    if (kmFromYou != null) {
      travel = kmFromYou < TripRates.minRoadTripKm
          ? (0, 0)
          : (
              (kmFromYou * 2 * TripRates.busLowPerKm).round(),
              (kmFromYou * 2 * TripRates.busHighPerKm).round(),
            );
    }

    final ticketed = <NearbyPlace>[];
    final extras = <NearbyPlace>[];
    for (final place in destination.nearbyPlaces) {
      final price = place.price;
      if (!place.isPaid || price == null || price <= 0) continue;
      (price > ticketLimit ? extras : ticketed).add(place);
    }

    return GuideBudget(
      days: days,
      roadKm: kmFromYou,
      travel: travel,
      food: (foodLow * days, foodHigh * days),
      local: TripRates.localPerDay * days,
      stay: (stayLow * nights, stayHigh * nights),
      tickets: ticketed.fold(0, (sum, p) => sum + p.price!),
      ticketed: ticketed,
      extras: extras,
    );
  }
}
