class Hotel {
  final String name;
  final String type;
  final double rating;
  final int price;
  final String distance;
  final String image;
  final String destination;
  final bool freeBreakfast;
  final bool freeWifi;
  final bool parking;

  const Hotel({
    required this.name,
    required this.type,
    required this.rating,
    required this.price,
    required this.distance,
    required this.image,
    required this.destination,
    required this.freeBreakfast,
    required this.freeWifi,
    required this.parking,
  });
}
