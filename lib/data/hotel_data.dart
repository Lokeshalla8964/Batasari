import '../models/hotel_model.dart';

final List<Hotel> hotelList = [
  Hotel(
    name: "Novotel",
    type: "Hotel",
    rating: 4.8,
    price: 2800,
    distance: "1.5 km from destination",
    image: "assets/images/hotels/novotel.jpg",
    destination: "Ananthagiri Hills",
    freeBreakfast: true,
    freeWifi: true,
    parking: true,
  ),

  Hotel(
    name: "Green Valley Camp",
    type: "Camping",
    rating: 4.6,
    price: 900,
    distance: "500 m from destination",
    image: "assets/images/hotels/camp.jpg",
    destination: "Araku Valley",
    freeBreakfast: false,
    freeWifi: false,
    parking: true,
  ),

  Hotel(
    name: "Hill View Homestay",
    type: "Homestay",
    rating: 4.7,
    price: 1200,
    distance: "800 m from destination",
    image: "assets/images/hotels/homestay.jpg",
    destination: "Ananthagiri Hills",
    freeBreakfast: true,
    freeWifi: true,
    parking: false,
  ),

  Hotel(
    name: "Nature Resort",
    type: "Resort",
    rating: 4.9,
    price: 4000,
    distance: "2 km from destination",
    image: "assets/images/hotels/resort.jpg",
    destination: "Tirupati",
    freeBreakfast: true,
    freeWifi: true,
    parking: true,
  ),

  Hotel(
    name: "Budget Inn",
    type: "Hotel",
    rating: 4.3,
    price: 1500,
    distance: "1 km from destination",
    image: "assets/images/hotels/budget.jpg",
    destination: "Tirupati",
    freeBreakfast: false,
    freeWifi: true,
    parking: true,
  ),
];
