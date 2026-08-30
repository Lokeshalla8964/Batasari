class Traveler {
  final String id;
  final String username;
  final String name;
  final String fromCity;
  final String destination;
  final String gender;
  final String about;
  final List<String> interests;

  /// When they are going, e.g. "next weekend". Optional so the four
  /// existing call sites keep compiling.
  final String? when;

  Traveler({
    required this.id,
    required this.username,
    required this.name,
    required this.fromCity,
    required this.destination,
    required this.gender,
    required this.about,
    required this.interests,
    this.when,
  });
}
