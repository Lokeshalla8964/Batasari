import 'package:flutter/material.dart';

class NearbyPlace {
  final String name;
  final String type;
  final String description;
  final String distance;
  final IconData icon;
  final bool isPaid;

  const NearbyPlace({
    required this.name,
    required this.type,
    required this.description,
    required this.distance,
    required this.icon,
    required this.isPaid,
  });
}
