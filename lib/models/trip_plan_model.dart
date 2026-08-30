class TripPlan {
  String fromCity;
  String destination;

  int travelers;

  DateTime departureDate;
  DateTime returnDate;

  String transport;
  String hotel;

  double transportCost;
  double hotelCost;
  double activitiesCost;

  /// What the traveller said they want to spend, for the whole trip.
  ///
  /// Null means they never set one - which is different from setting
  /// zero, and must not be treated as "budget of 0". Nothing in the
  /// app may quietly raise this; it is the traveller's number, and the
  /// planner's job is to stay inside it or say plainly that it can't.
  double? budget;

  bool autoBooking;

  TripPlan({
    required this.fromCity,
    required this.destination,
    required this.travelers,
    required this.departureDate,
    required this.returnDate,
    required this.transport,
    required this.hotel,
    required this.transportCost,
    required this.hotelCost,
    required this.activitiesCost,
    required this.autoBooking,
    this.budget,
  });

  // ============================================================
  // COMPATIBILITY WITH OLDER SCREENS
  // ============================================================

  DateTime? get travelDate => departureDate;

  set travelDate(DateTime? value) {
    if (value != null) {
      departureDate = value;
    }
  }

  // ============================================================
  // TRIP DAYS
  // ============================================================

  int get tripDays {
    final days = returnDate.difference(departureDate).inDays;

    if (days < 0) {
      return 1;
    }

    return days + 1;
  }

  // ============================================================
  // TRIP NIGHTS
  // ============================================================

  int get tripNights {
    return tripDays > 1 ? tripDays - 1 : 0;
  }

  // ============================================================
  // ESTIMATED TOTAL
  // ============================================================

  double get estimatedTotal {
    return transportCost + hotelCost + activitiesCost;
  }

  // ============================================================
  // TOTAL BUDGET
  // ============================================================

  double get totalBudget {
    return estimatedTotal;
  }

  // ============================================================
  // BUDGET
  // ============================================================

  /// True when the traveller set a budget at all.
  bool get hasBudget => budget != null && budget! > 0;

  /// What is left of the budget. Negative once the plan exceeds it.
  ///
  /// Null when no budget was set - callers should show nothing rather
  /// than inventing a number.
  double? get budgetRemaining {
    if (!hasBudget) {
      return null;
    }

    return budget! - estimatedTotal;
  }

  bool get isOverBudget {
    final left = budgetRemaining;

    return left != null && left < 0;
  }

  /// How far over, as a positive amount. Zero when inside budget.
  double get overBudgetBy {
    final left = budgetRemaining;

    return (left != null && left < 0) ? -left : 0;
  }

  /// How much of the budget is spent, 0.0-1.0 and clamped so a wildly
  /// over-budget trip still renders a sane progress bar.
  double get budgetUsedFraction {
    if (!hasBudget) {
      return 0;
    }

    return (estimatedTotal / budget!).clamp(0.0, 1.0);
  }

  /// The most this trip can spend on one more item and stay inside
  /// budget. Used to filter options the traveller cannot afford
  /// rather than showing them and letting them overspend.
  ///
  /// Null when no budget was set, meaning "no ceiling".
  double? affordableCeiling({double excluding = 0}) {
    if (!hasBudget) {
      return null;
    }

    final spentOnOthers = estimatedTotal - excluding;

    final left = budget! - spentOnOthers;

    return left < 0 ? 0 : left;
  }

  // ============================================================
  // PERSISTENCE
  // ============================================================

  // Needed by TripStore. Dates go out as ISO-8601 strings because
  // that is what DateTime.parse reads back without ambiguity.

  Map<String, dynamic> toJson() {
    return {
      "fromCity": fromCity,
      "destination": destination,
      "travelers": travelers,
      "departureDate": departureDate.toIso8601String(),
      "returnDate": returnDate.toIso8601String(),
      "transport": transport,
      "hotel": hotel,
      "transportCost": transportCost,
      "hotelCost": hotelCost,
      "activitiesCost": activitiesCost,
      "budget": budget,
      "autoBooking": autoBooking,
    };
  }

  factory TripPlan.fromJson(Map<String, dynamic> json) {
    // Every field is defensive: a trip written by an older build of
    // the app must not crash the whole Home screen on read.

    DateTime readDate(Object? value, DateTime fallback) {
      if (value == null) {
        return fallback;
      }

      return DateTime.tryParse(value.toString()) ?? fallback;
    }

    double readDouble(Object? value) {
      if (value is num) {
        return value.toDouble();
      }

      return double.tryParse(value?.toString() ?? "") ?? 0;
    }

    // Nullable on purpose: a trip saved before budgets existed, or by
    // someone who skipped the field, has no budget - which must stay
    // null rather than becoming a budget of zero that everything then
    // reads as "over budget".
    double? readBudget(Object? value) {
      if (value == null) {
        return null;
      }

      if (value is num) {
        return value.toDouble();
      }

      return double.tryParse(value.toString());
    }

    final departure = readDate(json["departureDate"], DateTime.now());

    return TripPlan(
      fromCity: json["fromCity"]?.toString() ?? "",
      destination: json["destination"]?.toString() ?? "",
      travelers: int.tryParse(json["travelers"]?.toString() ?? "") ?? 1,
      departureDate: departure,
      returnDate: readDate(json["returnDate"], departure),
      transport: json["transport"]?.toString() ?? "Not Selected",
      hotel: json["hotel"]?.toString() ?? "Not Selected",
      transportCost: readDouble(json["transportCost"]),
      hotelCost: readDouble(json["hotelCost"]),
      activitiesCost: readDouble(json["activitiesCost"]),
      budget: readBudget(json["budget"]),
      autoBooking: json["autoBooking"] == true,
    );
  }
}
