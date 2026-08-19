import 'package:flutter/material.dart';
import '../models/destination_model.dart';
import '../models/nearby_place_model.dart';

final List<Destination> destinations = [
  // -------------------------
  // ANANTHAGIRI HILLS
  // -------------------------
  Destination(
    name: "Ananthagiri Hills",
    category: "Weekend Trips",
    image: "assets/images/destinations/ananthagiri.jpg",
    description:
        "Beautiful hill station with forests, viewpoints and trekking.",
    duration: "2 Days",
    distance: "80 km",
    budget: "₹2500+",
    rating: 4.8,

    nearbyPlaces: [
      NearbyPlace(
        name: "Ananthagiri View Point",
        type: "View Point",
        description: "Beautiful sunrise viewpoint.",
        distance: "2 km",
        icon: Icons.landscape,
        isPaid: false,
      ),

      NearbyPlace(
        name: "Anantha Padmanabha Swamy Temple",
        type: "Temple",
        description: "Ancient temple.",
        distance: "1 km",
        icon: Icons.temple_hindu,
        isPaid: false,
      ),

      NearbyPlace(
        name: "Kotepally Reservoir",
        type: "Lake",
        description: "Perfect for boating and relaxing.",
        distance: "12 km",
        icon: Icons.water,
        isPaid: true,
      ),

      NearbyPlace(
        name: "Coffee Plantation",
        type: "Nature",
        description: "Walk through coffee plantations.",
        distance: "3 km",
        icon: Icons.park,
        isPaid: false,
      ),

      NearbyPlace(
        name: "Forest Trail",
        type: "Nature Trail",
        description: "Enjoy a peaceful forest walk.",
        distance: "1.5 km",
        icon: Icons.forest,
        isPaid: false,
      ),
    ],
  ),

  // -------------------------
  // TIRUPATI
  // -------------------------
  Destination(
    name: "Tirupati",
    category: "Spiritual Trips",
    image: "assets/images/destinations/tirupati.jpg",
    description: "World-famous spiritual destination.",
    duration: "2 Days",
    distance: "560 km",
    budget: "₹3500+",
    rating: 4.9,

    nearbyPlaces: [
      NearbyPlace(
        name: "Tirumala Temple",
        type: "Temple",
        description: "Main temple.",
        distance: "0 km",
        icon: Icons.temple_hindu,
        isPaid: false,
      ),

      NearbyPlace(
        name: "Akasa Ganga",
        type: "Waterfall",
        description: "Holy waterfall.",
        distance: "6 km",
        icon: Icons.waterfall_chart,
        isPaid: false,
      ),

      NearbyPlace(
        name: "Papavinasam",
        type: "Sacred Place",
        description: "Popular pilgrimage location.",
        distance: "8 km",
        icon: Icons.landscape,
        isPaid: false,
      ),

      NearbyPlace(
        name: "Srivari Museum",
        type: "Museum",
        description: "History of Tirumala Temple.",
        distance: "2 km",
        icon: Icons.museum,
        isPaid: false,
      ),
    ],
  ),

  // -------------------------
  // VISAKHAPATNAM
  // -------------------------
  Destination(
    name: "Araku Valley",
    category: "Weekend Trips",
    image: "assets/images/destinations/araku.jpg",
    description:
        "A beautiful hill station famous for coffee plantations, waterfalls, caves and scenic valleys.",
    duration: "2 Days",
    distance: "120 km",
    budget: "₹3000+",
    rating: 4.8,

    nearbyPlaces: [
      NearbyPlace(
        name: "Borra Caves",
        type: "Caves",
        description: "One of India's largest limestone caves.",
        distance: "35 km",
        icon: Icons.landscape,
        isPaid: true,
      ),

      NearbyPlace(
        name: "Coffee Museum",
        type: "Museum",
        description: "Learn about the famous Araku coffee.",
        distance: "2 km",
        icon: Icons.coffee,
        isPaid: false,
      ),

      NearbyPlace(
        name: "Chaparai Waterfalls",
        type: "Waterfall",
        description: "Natural rock stream and picnic spot.",
        distance: "15 km",
        icon: Icons.water,
        isPaid: false,
      ),

      NearbyPlace(
        name: "Galikonda View Point",
        type: "View Point",
        description: "Highest viewpoint in Araku Valley.",
        distance: "18 km",
        icon: Icons.landscape,
        isPaid: false,
      ),

      NearbyPlace(
        name: "Tribal Museum",
        type: "Museum",
        description: "Explore the culture of local tribes.",
        distance: "1 km",
        icon: Icons.museum,
        isPaid: false,
      ),
    ],
  ),
];
