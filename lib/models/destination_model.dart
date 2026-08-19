import 'nearby_place_model.dart';

class Destination {
  final String name;
  final String category;
  final String image;
  final String description;
  final String duration;
  final String distance;
  final String budget;
  final double rating;

  // NEW
  final List<NearbyPlace> nearbyPlaces;

  const Destination({
    required this.name,
    required this.category,
    required this.image,
    required this.description,
    required this.duration,
    required this.distance,
    required this.budget,
    required this.rating,
    required this.nearbyPlaces,
  });
}
