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
}
