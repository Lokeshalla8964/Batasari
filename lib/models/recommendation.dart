import 'package:flutter/material.dart';

/// A single suggestion on the results screen (a stay, a way to travel, a
/// place to eat, something to do).
class Recommendation {
  final String category;
  final String title;
  final String subtitle;
  final IconData icon;

  /// Formatted price hint, e.g. "₹1,750 / night". Null when there is no
  /// sensible number to show.
  final String? priceHint;

  const Recommendation({
    required this.category,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.priceHint,
  });
}
