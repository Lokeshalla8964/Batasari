import '../models/hotel_model.dart';

// Demo stay options.
//
// The photos are generic stock travel imagery served over HTTPS with
// permissive CORS headers, not pictures of the real properties - the
// previous asset paths pointed at files that were never added to the
// repo, so every card rendered the same placeholder icon.
//
// The `w=800&q=70` parameters keep the download small; Flutter web
// fetches these on every load and there is no image cache.
const String _unsplash = "https://images.unsplash.com/photo";

final List<Hotel> hotelList = [
  Hotel(
    id: "hotel_novotel_ananthagiri",
    name: "Novotel",
    type: "Hotel",
    rating: 4.8,
    price: 2800,
    distance: "1.5 km from destination",
    images: const [
      "$_unsplash-1566073771259-6a8506099945?w=800&q=70",
      "$_unsplash-1590490360182-c33d57733427?w=800&q=70",
      "$_unsplash-1631049307264-da0ec9d70304?w=800&q=70",
    ],
    destination: "Ananthagiri Hills",
    address: "Ananthagiri Hills Road, Vikarabad, Telangana",
    description:
        "A full-service hotel close to the hill viewpoints, with "
        "mountain-facing rooms and an in-house restaurant. Convenient "
        "for early morning treks to the sunrise point.",
    bookingUrl: "https://www.google.com/travel/search?q=Novotel%20Ananthagiri",
    bookingProvider: "Google Hotels",
    freeBreakfast: true,
    freeWifi: true,
    parking: true,
    amenities: const ["Restaurant", "Room service", "Mountain view"],
  ),

  Hotel(
    id: "hotel_green_valley_araku",
    name: "Green Valley Camp",
    type: "Camping",
    rating: 4.6,
    price: 900,
    distance: "500 m from destination",
    images: const [
      "$_unsplash-1504280390367-361c6d9f38f4?w=800&q=70",
      "$_unsplash-1537565266759-34bbc16be345?w=800&q=70",
      "$_unsplash-1478131143081-80f7f84ca84d?w=800&q=70",
    ],
    destination: "Araku Valley",
    address: "Coffee Plantation Road, Araku Valley, Andhra Pradesh",
    description:
        "Tented camping in the coffee valley with a shared bonfire "
        "area. Basic but well kept - bring warm clothing, nights get "
        "cold through the winter months.",
    bookingUrl:
        "https://www.google.com/travel/search?q=Araku%20Valley%20camping",
    bookingProvider: "Google Hotels",
    freeBreakfast: false,
    freeWifi: false,
    parking: true,
    amenities: const ["Bonfire", "Tent stay", "Valley view"],
  ),

  Hotel(
    id: "hotel_hill_view_ananthagiri",
    name: "Hill View Homestay",
    type: "Homestay",
    rating: 4.7,
    price: 1200,
    distance: "800 m from destination",
    images: const [
      "$_unsplash-1522708323590-d24dbb6b0267?w=800&q=70",
      "$_unsplash-1560448204-e02f11c3d0e2?w=800&q=70",
      "$_unsplash-1505693416388-ac5ce068fe85?w=800&q=70",
    ],
    destination: "Ananthagiri Hills",
    address: "Near Anantha Padmanabha Temple, Ananthagiri Hills, Telangana",
    description:
        "A family-run homestay with home-cooked meals and a terrace "
        "looking over the valley. Quieter than the hotels, and the "
        "hosts can arrange a local guide for the forest trails.",
    bookingUrl:
        "https://www.google.com/travel/search?q=Ananthagiri%20Hills%20homestay",
    bookingProvider: "Google Hotels",
    freeBreakfast: true,
    freeWifi: true,
    parking: false,
    amenities: const ["Home-cooked meals", "Terrace", "Local guide"],
  ),

  Hotel(
    id: "hotel_nature_resort_tirupati",
    name: "Nature Resort",
    type: "Resort",
    rating: 4.9,
    price: 4000,
    distance: "2 km from destination",
    images: const [
      "$_unsplash-1571003123894-1f0594d2b5d9?w=800&q=70",
      "$_unsplash-1571896349842-33c89424de2d?w=800&q=70",
      "$_unsplash-1582719508461-905c673771fd?w=800&q=70",
    ],
    destination: "Tirupati",
    address: "Tirumala Bypass Road, Tirupati, Andhra Pradesh",
    description:
        "The most comfortable option near the temple town, with a "
        "pool and a garden restaurant. Book early during festival "
        "weeks - Tirupati fills up fast.",
    bookingUrl: "https://www.google.com/travel/search?q=Tirupati%20resort",
    bookingProvider: "Google Hotels",
    freeBreakfast: true,
    freeWifi: true,
    parking: true,
    amenities: const ["Swimming pool", "Garden restaurant", "Airport transfer"],
  ),

  Hotel(
    id: "hotel_budget_inn_tirupati",
    name: "Budget Inn",
    type: "Hotel",
    rating: 4.3,
    price: 1500,
    distance: "1 km from destination",
    images: const [
      "$_unsplash-1611892440504-42a792e24d32?w=800&q=70",
      "$_unsplash-1618773928121-c32242e63f39?w=800&q=70",
    ],
    destination: "Tirupati",
    address: "Railway Station Road, Tirupati, Andhra Pradesh",
    description:
        "Simple, clean rooms a short walk from the railway station. "
        "No frills, but the location is hard to beat if you are "
        "catching an early darshan slot.",
    bookingUrl:
        "https://www.google.com/travel/search?q=Tirupati%20budget%20hotel",
    bookingProvider: "Google Hotels",
    freeBreakfast: false,
    freeWifi: true,
    parking: true,
    amenities: const ["Near railway station", "24h reception"],
  ),
];
