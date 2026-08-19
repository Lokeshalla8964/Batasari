import '../utils/formatters.dart';

/// Everything the planner form collects about a trip, plus the numbers the
/// result screens derive from it.
class TripPlan {
  final String fromCity;
  final String destination;

  /// Raw budget text as typed in the planner (digits only).
  final String budget;

  final DateTime departureDate;
  final DateTime returnDate;

  final String tripType;

  final int adults;
  final int children;
  final int infants;

  final String stayPreference;
  final String transportPreference;
  final String foodPreference;

  final List<String> interests;

  TripPlan({
    required this.fromCity,
    required this.destination,
    required this.budget,
    required DateTime departureDate,
    required DateTime returnDate,
    required this.tripType,
    required this.adults,
    required this.children,
    required this.infants,
    required this.stayPreference,
    required this.transportPreference,
    required this.foodPreference,
    required List<String> interests,
  }) : departureDate = _dateOnly(departureDate),
       returnDate = _dateOnly(returnDate),
       interests = List.unmodifiable(interests);

  static DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// The budget as a number. Anything unparseable counts as 0 instead of
  /// throwing, so a bad value can never crash the results screen.
  int get budgetAmount =>
      int.tryParse(budget.replaceAll(RegExp(r"[^0-9]"), "")) ?? 0;

  /// Travel days, counting both the departure and the return day.
  int get durationDays {
    final days = returnDate.difference(departureDate).inDays + 1;
    return days < 1 ? 1 : days;
  }

  int get nights => durationDays - 1;

  int get totalTravellers => adults + children + infants;

  String get travellersLabel =>
      formatTravellers(adults: adults, children: children, infants: infants);

  // Budget split. Transport/stay/food are floored and activities takes the
  // remainder, so the four lines always add back up to the total.
  int get transportBudget => _share(0.30);
  int get stayBudget => _share(0.50);
  int get foodBudget => _share(0.15);
  int get activitiesBudget =>
      budgetAmount - transportBudget - stayBudget - foodBudget;

  int _share(double fraction) => (budgetAmount * fraction).floor();

  int get stayBudgetPerNight => nights > 0 ? stayBudget ~/ nights : stayBudget;
  int get foodBudgetPerDay => foodBudget ~/ durationDays;
}
