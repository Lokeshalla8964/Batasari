/// One day of a generated itinerary.
class ItineraryDay {
  final int dayNumber;
  final DateTime date;
  final String title;
  final List<String> activities;

  ItineraryDay({
    required this.dayNumber,
    required this.date,
    required this.title,
    required List<String> activities,
  }) : activities = List.unmodifiable(activities);
}
