import 'package:flutter/material.dart';

class NearbyPlace {
  final String name;
  final String type;
  final String description;
  final String distance;
  final IconData icon;
  final bool isPaid;

  /// Photos for the card and the details gallery.
  final List<String> images;

  /// Used to build the Google Maps search query.
  final String address;

  /// Entry fee per person in rupees. Null when free or unknown -
  /// `isPaid` on its own could never say how much something cost.
  final int? price;

  const NearbyPlace({
    required this.name,
    required this.type,
    required this.description,
    required this.distance,
    required this.icon,
    required this.isPaid,
    this.images = const [],
    this.address = "",
    this.price,
  });

  String? get coverImage => images.isEmpty ? null : images.first;

  /// Entry fee for [people], or 0 when free.
  int costFor(int people) {
    if (!isPaid || price == null) return 0;

    return price! * (people <= 0 ? 1 : people);
  }
}
