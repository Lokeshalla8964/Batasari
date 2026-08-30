class Hotel {
  final String id;
  final String name;
  final String type;
  final double rating;
  final int price;
  final String distance;

  /// Photos shown in the list (first one) and the details gallery.
  /// May be empty - NetworkPhoto renders a placeholder.
  final List<String> images;

  final String destination;
  final String address;
  final String description;

  /// Provider page opened by the "Book on ..." button. Null hides it.
  final String? bookingUrl;

  final String? bookingProvider;

  final bool freeBreakfast;
  final bool freeWifi;
  final bool parking;

  /// Anything beyond the three booleans above.
  final List<String> amenities;

  const Hotel({
    required this.id,
    required this.name,
    required this.type,
    required this.rating,
    required this.price,
    required this.distance,
    required this.destination,
    this.images = const [],
    this.address = "",
    this.description = "",
    this.bookingUrl,
    this.bookingProvider,
    this.freeBreakfast = false,
    this.freeWifi = false,
    this.parking = false,
    this.amenities = const [],
  });

  String? get coverImage => images.isEmpty ? null : images.first;

  /// The three booleans plus [amenities], as one display list.
  List<String> get allAmenities {
    return [
      if (freeBreakfast) "Free breakfast",
      if (freeWifi) "Free Wi-Fi",
      if (parking) "Parking",
      ...amenities,
    ];
  }

  // ============================================================
  // JSON
  // ============================================================
  //
  // Nothing calls these yet - hotels are still hardcoded. They exist
  // so a real hotel API has something to deserialize into.

  Map<String, dynamic> toJson() {
    return {
      "id": id,
      "name": name,
      "type": type,
      "rating": rating,
      "price": price,
      "distance": distance,
      "images": images,
      "destination": destination,
      "address": address,
      "description": description,
      "bookingUrl": bookingUrl,
      "bookingProvider": bookingProvider,
      "freeBreakfast": freeBreakfast,
      "freeWifi": freeWifi,
      "parking": parking,
      "amenities": amenities,
    };
  }

  factory Hotel.fromJson(Map<String, dynamic> json) {
    List<String> stringList(String key) {
      final value = json[key];

      if (value is List) {
        return value.map((e) => e.toString()).toList();
      }

      return const [];
    }

    return Hotel(
      id: json["id"]?.toString() ?? "",
      name: json["name"]?.toString() ?? "",
      type: json["type"]?.toString() ?? "",
      rating: double.tryParse(json["rating"]?.toString() ?? "") ?? 0,
      price: int.tryParse(json["price"]?.toString() ?? "") ?? 0,
      distance: json["distance"]?.toString() ?? "",
      images: stringList("images"),
      destination: json["destination"]?.toString() ?? "",
      address: json["address"]?.toString() ?? "",
      description: json["description"]?.toString() ?? "",
      bookingUrl: json["bookingUrl"]?.toString(),
      bookingProvider: json["bookingProvider"]?.toString(),
      freeBreakfast: json["freeBreakfast"] == true,
      freeWifi: json["freeWifi"] == true,
      parking: json["parking"] == true,
      amenities: stringList("amenities"),
    );
  }
}
