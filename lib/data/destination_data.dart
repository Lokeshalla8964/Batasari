import 'package:flutter/material.dart';
import '../models/destination_model.dart';
import '../models/nearby_place_model.dart';

// Photos are generic stock travel imagery served over HTTPS with
// permissive CORS headers - not pictures of these exact places.
// Everything renders through NetworkPhoto, so swapping to a photo
// API later means changing one widget, not these records.
const String _u = "https://images.unsplash.com/photo";

// Entry fees are indicative only. Batasari does not collect them -
// they are paid at the location.

// `distance` is approximate road distance from Hyderabad, for every
// destination. Araku Valley used to read "120 km", which is the
// distance from Visakhapatnam - anything deriving travel cost or
// time from it was off by a factor of five.

// `rating` is an editorial figure, not an average of real reviews.
// Nothing in the app collects ratings yet, so these should be
// replaced the moment there is real review data to average.

final List<Destination> destinations = [
  // -------------------------
  // ANANTHAGIRI HILLS
  // -------------------------
  Destination(
    name: "Ananthagiri Hills",
    // Cheap, short, has a trek and a forest trail, and is far less
    // visited than the big-name hill stations - so it honestly
    // belongs in all four of these.
    categories: const [
      "Weekend Trips",
      "Budget Trips",
      "Adventure Trips",
      "Hidden Gems",
    ],
    image: "assets/images/destinations/ananthagiri.jpg",
    images: const [
      "$_u-1506905925346-21bda4d32df4?w=900&q=75",
      "$_u-1441974231531-c6227db76b6e?w=900&q=75",
      "$_u-1447933601403-0c6688de566e?w=900&q=75",
    ],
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
        description:
            "The best sunrise spot on the hills. Arrive before 6 AM "
            "for the mist rolling over the valley.",
        distance: "2 km",
        icon: Icons.landscape,
        isPaid: false,
        address: "Ananthagiri Hills, Vikarabad, Telangana",
        images: const [
          "$_u-1464822759023-fed622ff2c3b?w=800&q=70",
          "$_u-1506905925346-21bda4d32df4?w=800&q=70",
        ],
      ),

      NearbyPlace(
        name: "Anantha Padmanabha Swamy Temple",
        type: "Temple",
        description:
            "An ancient cave temple believed to date back centuries, "
            "set among the trees at the top of the hill.",
        distance: "1 km",
        icon: Icons.temple_hindu,
        isPaid: false,
        address: "Anantha Padmanabha Swamy Temple, Ananthagiri, Telangana",
        images: const [
          "$_u-1524492412937-b28074a5d7da?w=800&q=70",
          "$_u-1609619385002-f40f1df9b7eb?w=800&q=70",
        ],
      ),

      NearbyPlace(
        name: "Kotepally Reservoir",
        type: "Lake",
        description:
            "A quiet reservoir with boating. Good for an afternoon "
            "break between treks.",
        distance: "12 km",
        icon: Icons.water,
        isPaid: true,
        price: 150,
        address: "Kotepally Reservoir, Vikarabad, Telangana",
        images: const [
          "$_u-1439066615861-d1af74d74000?w=800&q=70",
          "$_u-1552083375-1447ce886485?w=800&q=70",
        ],
      ),

      NearbyPlace(
        name: "Coffee Plantation",
        type: "Nature",
        description:
            "Walk through working coffee plantations. Best right "
            "after the rains when everything is green.",
        distance: "3 km",
        icon: Icons.park,
        isPaid: false,
        address: "Coffee Plantation, Ananthagiri Hills, Telangana",
        images: const [
          "$_u-1447933601403-0c6688de566e?w=800&q=70",
          "$_u-1509785307050-d4066910ec1e?w=800&q=70",
        ],
      ),

      NearbyPlace(
        name: "Forest Trail",
        type: "Nature Trail",
        description:
            "A marked walking trail through dense forest. Carry water "
            "and start early - there is no shade break midway.",
        distance: "1.5 km",
        icon: Icons.forest,
        isPaid: false,
        address: "Ananthagiri Forest, Vikarabad, Telangana",
        images: const [
          "$_u-1441974231531-c6227db76b6e?w=800&q=70",
          "$_u-1425913397330-cf8af2ff40a1?w=800&q=70",
        ],
      ),
    ],
  ),

  // -------------------------
  // TIRUPATI
  // -------------------------
  Destination(
    name: "Tirupati",
    // Deliberately only Spiritual - it is neither cheap, nor
    // adventurous, nor undiscovered.
    categories: const ["Spiritual Trips"],
    image: "assets/images/destinations/tirupati.webp",
    images: const [
      "$_u-1621492402595-e9f8d3e05a6f?w=900&q=75",
      "$_u-1524492412937-b28074a5d7da?w=900&q=75",
      "$_u-1582510003544-4d00b7f74220?w=900&q=75",
    ],
    description: "World-famous spiritual destination.",
    duration: "2 Days",
    distance: "560 km",
    budget: "₹3500+",
    rating: 4.9,

    nearbyPlaces: [
      NearbyPlace(
        name: "Tirumala Temple",
        type: "Temple",
        description:
            "One of the most visited places of worship in the world. "
            "Book a darshan slot online well in advance.",
        distance: "0 km",
        icon: Icons.temple_hindu,
        isPaid: false,
        address: "Sri Venkateswara Temple, Tirumala, Andhra Pradesh",
        images: const [
          "$_u-1621492402595-e9f8d3e05a6f?w=800&q=70",
          "$_u-1582510003544-4d00b7f74220?w=800&q=70",
        ],
      ),

      NearbyPlace(
        name: "Akasa Ganga",
        type: "Waterfall",
        description:
            "A sacred waterfall a short drive from the main temple, "
            "traditionally visited before darshan.",
        distance: "6 km",
        icon: Icons.waterfall_chart,
        isPaid: false,
        address: "Akasa Ganga Theertham, Tirumala, Andhra Pradesh",
        images: const [
          "$_u-1432405972618-c60b0225b8f9?w=800&q=70",
          "$_u-1467890947394-8171244e5410?w=800&q=70",
        ],
      ),

      NearbyPlace(
        name: "Papavinasam",
        type: "Sacred Place",
        description:
            "A pilgrimage waterfall in the hills above Tirumala, "
            "reached by a short bus ride.",
        distance: "8 km",
        icon: Icons.landscape,
        isPaid: false,
        address: "Papavinasam Theertham, Tirumala, Andhra Pradesh",
        images: const [
          "$_u-1470071459604-3b5ec3a7fe05?w=800&q=70",
          "$_u-1501785888041-af3ef285b470?w=800&q=70",
        ],
      ),

      NearbyPlace(
        name: "Srivari Museum",
        type: "Museum",
        description:
            "Temple history, artefacts and a short film on the "
            "Tirumala shrine. A good indoor stop in the afternoon.",
        distance: "2 km",
        icon: Icons.museum,
        isPaid: true,
        price: 50,
        address: "Srivari Museum, Tirumala, Andhra Pradesh",
        images: const [
          "$_u-1566127992631-137a642a90f4?w=800&q=70",
          "$_u-1554907984-15263bfd63bd?w=800&q=70",
        ],
      ),
    ],
  ),

  // -------------------------
  // VISAKHAPATNAM
  // -------------------------
  Destination(
    name: "Araku Valley",
    categories: const [
      "Weekend Trips",
      "Budget Trips",
      "Adventure Trips",
      "Hidden Gems",
    ],
    image: "assets/images/destinations/araku.jpg",
    images: const [
      "$_u-1504280390367-361c6d9f38f4?w=900&q=75",
      "$_u-1520637836862-4d197d17c93a?w=900&q=75",
      "$_u-1495474472287-4d71bcdd2085?w=900&q=75",
    ],
    description:
        "A beautiful hill station famous for coffee plantations, waterfalls, caves and scenic valleys.",
    duration: "2 Days",
    distance: "620 km",
    budget: "₹3000+",
    rating: 4.8,

    nearbyPlaces: [
      NearbyPlace(
        name: "Borra Caves",
        type: "Caves",
        description:
            "One of India's largest limestone cave systems, lit up "
            "inside. Steps are steep and can be slippery.",
        distance: "35 km",
        icon: Icons.landscape,
        isPaid: true,
        price: 100,
        address: "Borra Caves, Ananthagiri Mandal, Andhra Pradesh",
        images: const [
          "$_u-1520637836862-4d197d17c93a?w=800&q=70",
          "$_u-1504457047772-27faf1c00561?w=800&q=70",
        ],
      ),

      NearbyPlace(
        name: "Coffee Museum",
        type: "Museum",
        description:
            "The story of Araku coffee from plantation to cup, with "
            "a tasting counter at the end.",
        distance: "2 km",
        icon: Icons.coffee,
        isPaid: true,
        price: 60,
        address: "Araku Valley Coffee Museum, Andhra Pradesh",
        images: const [
          "$_u-1495474472287-4d71bcdd2085?w=800&q=70",
          "$_u-1442512595331-e89e73853f31?w=800&q=70",
        ],
      ),

      NearbyPlace(
        name: "Chaparai Waterfalls",
        type: "Waterfall",
        description:
            "A wide natural rock stream rather than a tall fall - "
            "shallow enough to walk into. Popular picnic spot.",
        distance: "15 km",
        icon: Icons.water,
        isPaid: false,
        address: "Chaparai Water Cascade, Araku Valley, Andhra Pradesh",
        images: const [
          "$_u-1432405972618-c60b0225b8f9?w=800&q=70",
          "$_u-1444927714506-8492d94b4e3d?w=800&q=70",
        ],
      ),

      NearbyPlace(
        name: "Galikonda View Point",
        type: "View Point",
        description:
            "The highest viewpoint in the valley, on the road in "
            "from Visakhapatnam. Often above the cloud line.",
        distance: "18 km",
        icon: Icons.landscape,
        isPaid: false,
        address: "Galikonda View Point, Araku Valley, Andhra Pradesh",
        images: const [
          "$_u-1506905925346-21bda4d32df4?w=800&q=70",
          "$_u-1454496522488-7a8e488e8606?w=800&q=70",
        ],
      ),

      NearbyPlace(
        name: "Tribal Museum",
        type: "Museum",
        description:
            "Dwellings, tools and dress of the valley's tribal "
            "communities, with occasional live Dhimsa performances.",
        distance: "1 km",
        icon: Icons.museum,
        isPaid: true,
        price: 40,
        address: "Araku Tribal Museum, Araku Valley, Andhra Pradesh",
        images: const [
          "$_u-1553913861-c0fddf2619ee?w=800&q=70",
          "$_u-1518998053901-5348d3961a04?w=800&q=70",
        ],
      ),
    ],
  ),

  // ==========================================================
  // The destinations below are real places in Telangana and
  // Andhra Pradesh, with real attractions at each one.
  //
  // They carry no photos on purpose. The three entries above use
  // generic stock imagery that is not of those places, and rather
  // than repeat that, these wait for real pictures: drop a file at
  // assets/images/destinations/<name>.jpg and set `image` to it.
  // Until then NetworkPhoto shows the category icon, which is
  // honest about having no photo rather than showing a stranger's.
  // ==========================================================

  // -------------------------
  // WARANGAL
  // -------------------------
  Destination(
    name: "Warangal",
    categories: const ["Weekend Trips", "Budget Trips"],
    image: "assets/images/destinations/warangal.jpg",
    description:
        "The Kakatiya capital, where a 12th-century fort, a UNESCO "
        "World Heritage temple and a lake built 800 years ago sit "
        "within an hour of each other.",
    duration: "2 Days",
    distance: "145 km",
    budget: "₹2500+",
    rating: 4.6,

    nearbyPlaces: [
      NearbyPlace(
        name: "Warangal Fort",
        type: "Fort",
        description:
            "Ruins of the Kakatiya capital. The carved Kakatiya Kala "
            "Thoranam arch here is on the Telangana state emblem.",
        distance: "6 km",
        icon: Icons.castle,
        isPaid: true,
        price: 25,
        address: "Warangal Fort, Warangal, Telangana",
      ),

      NearbyPlace(
        name: "Thousand Pillar Temple",
        type: "Temple",
        description:
            "Built in 1163 CE in Hanamkonda. A three-shrine temple "
            "with a free-standing Nandi cut from black basalt.",
        distance: "8 km",
        icon: Icons.temple_hindu,
        isPaid: false,
        address: "Thousand Pillar Temple, Hanamkonda, Telangana",
      ),

      NearbyPlace(
        name: "Ramappa Temple",
        type: "Temple",
        description:
            "A UNESCO World Heritage Site since 2021, finished in "
            "1213 CE. Known for bricks light enough to float and for "
            "the sculpted figures on its outer beams.",
        distance: "70 km",
        icon: Icons.temple_hindu,
        isPaid: true,
        price: 25,
        address: "Ramappa Temple, Palampet, Mulugu District, Telangana",
      ),

      NearbyPlace(
        name: "Bhadrakali Temple",
        type: "Temple",
        description:
            "A hilltop temple above Bhadrakali lake, with boulders "
            "and water on three sides. Quiet outside festival days.",
        distance: "5 km",
        icon: Icons.temple_hindu,
        isPaid: false,
        address: "Bhadrakali Temple, Warangal, Telangana",
      ),

      NearbyPlace(
        name: "Pakhal Lake",
        type: "Lake",
        description:
            "An artificial lake dug by the Kakatiyas in the 13th "
            "century, now ringed by a wildlife sanctuary.",
        distance: "50 km",
        icon: Icons.water,
        isPaid: true,
        price: 30,
        address: "Pakhal Lake, Warangal District, Telangana",
      ),
    ],
  ),

  // -------------------------
  // SRISAILAM
  // -------------------------
  Destination(
    name: "Srisailam",
    categories: const ["Spiritual Trips", "Weekend Trips"],
    image: "assets/images/destinations/srisailam.jpg",
    description:
        "A temple town on the Krishna, deep in the Nallamala hills. "
        "Rare among Indian pilgrimage sites for being both a "
        "Jyotirlinga and a Shakti Peetha.",
    duration: "2 Days",
    distance: "215 km",
    budget: "₹3000+",
    rating: 4.7,

    nearbyPlaces: [
      NearbyPlace(
        name: "Mallikarjuna Swamy Temple",
        type: "Temple",
        description:
            "One of the twelve Jyotirlingas, with the Bhramaramba "
            "Shakti Peetha in the same complex. Free darshan queues "
            "are long on weekends; paid darshan is quicker.",
        distance: "0 km",
        icon: Icons.temple_hindu,
        isPaid: true,
        price: 150,
        address: "Srisailam Mallikarjuna Swamy Temple, Srisailam, "
            "Andhra Pradesh",
      ),

      NearbyPlace(
        name: "Patala Ganga",
        type: "River Ghat",
        description:
            "The Krishna river below the temple, where pilgrims bathe "
            "before darshan. A ropeway runs down to it.",
        distance: "2 km",
        icon: Icons.water,
        isPaid: true,
        price: 100,
        address: "Patala Ganga, Srisailam, Andhra Pradesh",
      ),

      NearbyPlace(
        name: "Srisailam Dam",
        type: "Dam",
        description:
            "A masonry dam across the Krishna gorge. Gates open only "
            "in a strong monsoon, which is the sight worth timing.",
        distance: "8 km",
        icon: Icons.water_drop,
        isPaid: false,
        address: "Srisailam Dam, Andhra Pradesh",
      ),

      NearbyPlace(
        name: "Akkamahadevi Caves",
        type: "Caves",
        description:
            "Limestone caves reached only by boat up the Krishna. The "
            "round trip takes a few hours, so start early.",
        distance: "10 km",
        icon: Icons.landscape,
        isPaid: true,
        price: 500,
        address: "Akkamahadevi Caves, Srisailam, Andhra Pradesh",
      ),

      NearbyPlace(
        name: "Srisailam Tiger Reserve",
        type: "Wildlife",
        description:
            "Part of the Nagarjunsagar-Srisailam reserve, the largest "
            "tiger reserve in India. The ghat road crosses it.",
        distance: "12 km",
        icon: Icons.forest,
        isPaid: true,
        price: 200,
        address: "Nagarjunsagar-Srisailam Tiger Reserve, Andhra Pradesh",
      ),
    ],
  ),

  // -------------------------
  // NAGARJUNA SAGAR
  // -------------------------
  Destination(
    name: "Nagarjuna Sagar",
    categories: const ["Weekend Trips", "Budget Trips", "Hidden Gems"],
    image: "assets/images/destinations/nagarjunasagar.jpg",
    description:
        "One of India's earliest big masonry dams, next to an island "
        "museum holding Buddhist relics excavated before the "
        "reservoir flooded the valley.",
    duration: "2 Days",
    distance: "150 km",
    budget: "₹2500+",
    rating: 4.4,

    nearbyPlaces: [
      NearbyPlace(
        name: "Nagarjunakonda",
        type: "Museum",
        description:
            "An island museum of 3rd-century Ikshvaku Buddhist "
            "remains, moved here stone by stone. Reached by ferry, "
            "which runs on a fixed timetable.",
        distance: "11 km",
        icon: Icons.directions_boat,
        isPaid: true,
        price: 150,
        address: "Nagarjunakonda Island Museum, Nalgonda District, "
            "Telangana",
      ),

      NearbyPlace(
        name: "Nagarjuna Sagar Dam",
        type: "Dam",
        description:
            "A masonry dam across the Krishna, among the tallest of "
            "its kind. Crest gates open in a good monsoon.",
        distance: "0 km",
        icon: Icons.water_drop,
        isPaid: false,
        address: "Nagarjuna Sagar Dam, Telangana",
      ),

      NearbyPlace(
        name: "Ethipothala Falls",
        type: "Waterfall",
        description:
            "A roughly 70-foot fall on the Chandravanka, with a "
            "crocodile breeding pool below. Best after rain.",
        distance: "11 km",
        icon: Icons.water,
        isPaid: true,
        price: 20,
        address: "Ethipothala Waterfalls, Guntur District, Andhra Pradesh",
      ),

      NearbyPlace(
        name: "Anupu",
        type: "Heritage",
        description:
            "Relocated Buddhist excavations with a stone amphitheatre "
            "and a reconstructed monastery. Rarely crowded.",
        distance: "13 km",
        icon: Icons.account_balance,
        isPaid: false,
        address: "Anupu, Nagarjuna Sagar, Telangana",
      ),
    ],
  ),

  // -------------------------
  // GANDIKOTA
  // -------------------------
  Destination(
    name: "Gandikota",
    categories: const [
      "Weekend Trips",
      "Adventure Trips",
      "Hidden Gems",
    ],
    image: "assets/images/destinations/gandikota.jpg",
    description:
        "A fort on the edge of a deep gorge cut by the Penna river, "
        "often called the Grand Canyon of India. Camping on the rim "
        "is the reason most people come.",
    duration: "2 Days",
    distance: "330 km",
    budget: "₹3000+",
    rating: 4.5,

    nearbyPlaces: [
      NearbyPlace(
        name: "Gandikota Fort",
        type: "Fort",
        description:
            "A 13th-century hill fort later held by the Pemmasani "
            "Nayakas. Largely unrestored, so wear proper shoes.",
        distance: "0 km",
        icon: Icons.castle,
        isPaid: false,
        address: "Gandikota Fort, Kadapa District, Andhra Pradesh",
      ),

      NearbyPlace(
        name: "Penna Gorge Viewpoint",
        type: "View Point",
        description:
            "The canyon itself, where the Penna narrows between "
            "Erramala hills. No railings anywhere along the rim.",
        distance: "1 km",
        icon: Icons.landscape,
        isPaid: false,
        address: "Gandikota Gorge View Point, Kadapa District, "
            "Andhra Pradesh",
      ),

      NearbyPlace(
        name: "Madhavaraya Temple",
        type: "Temple",
        description:
            "A Vijayanagara-era temple inside the fort walls, with "
            "carved pillars and a tall unfinished gopuram.",
        distance: "1 km",
        icon: Icons.temple_hindu,
        isPaid: false,
        address: "Madhavaraya Temple, Gandikota, Andhra Pradesh",
      ),

      NearbyPlace(
        name: "Belum Caves",
        type: "Caves",
        description:
            "The longest cave system open to visitors on the Indian "
            "subcontinent, with over 3 km explored. Hot and humid "
            "inside, even in winter.",
        distance: "65 km",
        icon: Icons.landscape,
        isPaid: true,
        price: 65,
        address: "Belum Caves, Kurnool District, Andhra Pradesh",
      ),
    ],
  ),

  // -------------------------
  // BHADRACHALAM
  // -------------------------
  Destination(
    name: "Bhadrachalam",
    categories: const ["Spiritual Trips", "Budget Trips"],
    image: "",
    description:
        "A temple town on the banks of the Godavari, tied closely to "
        "the Ramayana and to the 17th-century devotee-poet "
        "Bhakta Ramadasu.",
    duration: "2 Days",
    distance: "310 km",
    budget: "₹2500+",
    rating: 4.6,

    nearbyPlaces: [
      NearbyPlace(
        name: "Sita Ramachandraswamy Temple",
        type: "Temple",
        description:
            "The town's main temple, built in the 17th century by "
            "Kancherla Gopanna. Busiest at Sri Rama Navami.",
        distance: "0 km",
        icon: Icons.temple_hindu,
        isPaid: false,
        address: "Sri Sita Ramachandraswamy Temple, Bhadrachalam, "
            "Telangana",
      ),

      NearbyPlace(
        name: "Parnasala",
        type: "Heritage",
        description:
            "Held to be where Rama, Sita and Lakshmana lived in "
            "exile. A quiet riverside spot with rock formations.",
        distance: "35 km",
        icon: Icons.forest,
        isPaid: false,
        address: "Parnasala, Bhadradri Kothagudem District, Telangana",
      ),

      NearbyPlace(
        name: "Godavari Ghats",
        type: "River Ghat",
        description:
            "Bathing steps along the river below the temple. Boats "
            "run short trips when the water is high enough.",
        distance: "1 km",
        icon: Icons.water,
        isPaid: false,
        address: "Godavari River Ghat, Bhadrachalam, Telangana",
      ),

      NearbyPlace(
        name: "Kinnerasani Wildlife Sanctuary",
        type: "Wildlife",
        description:
            "Forest and a reservoir around the Kinnerasani river, "
            "with a deer park. Roads in are rough after rain.",
        distance: "40 km",
        icon: Icons.forest,
        isPaid: true,
        price: 50,
        address: "Kinnerasani Wildlife Sanctuary, Bhadradri Kothagudem "
            "District, Telangana",
      ),
    ],
  ),

  // -------------------------
  // BHONGIR
  // -------------------------
  Destination(
    name: "Bhongir",
    categories: const [
      "Weekend Trips",
      "Budget Trips",
      "Adventure Trips",
      "Spiritual Trips",
    ],
    image: "assets/images/destinations/bhongir.jpg",
    description:
        "A single egg-shaped granite rock rising straight out of the "
        "plains, with a fort on top. Close enough to Hyderabad to "
        "leave after breakfast and be back by night.",
    duration: "1 Day",
    distance: "50 km",
    budget: "₹1200+",
    rating: 4.3,

    nearbyPlaces: [
      NearbyPlace(
        name: "Bhongir Fort",
        type: "Fort",
        description:
            "A Western Chalukyan fort on a monolithic rock about 500 "
            "feet high. The climb is stepped but fully exposed - go "
            "early or late, not at midday.",
        distance: "0 km",
        icon: Icons.castle,
        isPaid: true,
        price: 25,
        address: "Bhongir Fort, Yadadri Bhuvanagiri District, Telangana",
      ),

      NearbyPlace(
        name: "Rock Climbing Site",
        type: "Adventure",
        description:
            "The rock face is one of the better known climbing and "
            "rappelling spots in the state, run by operators on site.",
        distance: "0 km",
        icon: Icons.hiking,
        isPaid: true,
        price: 800,
        address: "Bhongir Rock, Yadadri Bhuvanagiri District, Telangana",
      ),

      NearbyPlace(
        name: "Yadadri Temple",
        type: "Temple",
        description:
            "The Lakshmi Narasimha hill temple, rebuilt in recent "
            "years entirely in black granite.",
        distance: "35 km",
        icon: Icons.temple_hindu,
        isPaid: false,
        address: "Yadadri Lakshmi Narasimha Swamy Temple, Yadagirigutta, "
            "Telangana",
      ),

      NearbyPlace(
        name: "Kolanupaka Jain Temple",
        type: "Temple",
        description:
            "A very old Jain centre with a jade Mahavira idol. Small, "
            "calm, and almost never busy.",
        distance: "20 km",
        icon: Icons.account_balance,
        isPaid: false,
        address: "Kolanupaka Jain Temple, Aler, Telangana",
      ),
    ],
  ),

  // -------------------------
  // MEDAK
  // -------------------------
  Destination(
    name: "Medak",
    // Spiritual as well: the cathedral is a working church and one of
    // the largest in Asia, so a devotional traveller looking for
    // Christian sites should find it under Spiritual Trips rather than
    // only under a day-out heading.
    categories: const [
      "Weekend Trips",
      "Budget Trips",
      "Spiritual Trips",
      "Hidden Gems",
    ],
    image: "",
    description:
        "A cathedral with stained glass that few outside the state "
        "have heard of, under a Kakatiya-era hill fort. An easy day "
        "out that most people drive past.",
    duration: "1 Day",
    distance: "100 km",
    budget: "₹1200+",
    rating: 4.4,

    nearbyPlaces: [
      NearbyPlace(
        name: "Medak Cathedral",
        type: "Church",
        description:
            "Consecrated in 1924 and among the largest cathedrals in "
            "Asia. The stained glass windows are the reason to come.",
        distance: "0 km",
        icon: Icons.church,
        isPaid: false,
        address: "Medak Cathedral, Medak, Telangana",
      ),

      NearbyPlace(
        name: "Medak Fort",
        type: "Fort",
        description:
            "A hilltop Kakatiya fort above the town, with a cannon "
            "still on the ramparts and a wide view of the plains.",
        distance: "3 km",
        icon: Icons.castle,
        isPaid: true,
        price: 20,
        address: "Medak Fort, Medak, Telangana",
      ),

      NearbyPlace(
        name: "Pocharam Wildlife Sanctuary",
        type: "Wildlife",
        description:
            "Forest around Pocharam lake, with a deer park and a "
            "viewpoint over the water.",
        distance: "15 km",
        icon: Icons.forest,
        isPaid: true,
        price: 50,
        address: "Pocharam Wildlife Sanctuary, Medak District, Telangana",
      ),

      NearbyPlace(
        name: "Singur Dam",
        type: "Dam",
        description:
            "A reservoir on the Manjeera that supplies Hyderabad, "
            "with birdlife along the backwaters in winter.",
        distance: "25 km",
        icon: Icons.water_drop,
        isPaid: false,
        address: "Singur Dam, Sangareddy District, Telangana",
      ),
    ],
  ),

  // -------------------------
  // KUNTALA
  // -------------------------
  Destination(
    name: "Kuntala",
    categories: const [
      "Adventure Trips",
      "Budget Trips",
      "Hidden Gems",
    ],
    image: "assets/images/destinations/kuntala.jpg",
    description:
        "The tallest waterfall in Telangana, in the Adilabad forests. "
        "Worth the drive only in and just after the monsoon - it "
        "thins to a trickle by summer.",
    duration: "2 Days",
    distance: "250 km",
    budget: "₹2000+",
    rating: 4.2,

    nearbyPlaces: [
      NearbyPlace(
        name: "Kuntala Waterfall",
        type: "Waterfall",
        description:
            "A drop of about 45 metres on the Kadem river, reached "
            "by a long stairway. Rocks at the base stay slippery.",
        distance: "0 km",
        icon: Icons.water,
        isPaid: true,
        price: 30,
        address: "Kuntala Waterfall, Nirmal District, Telangana",
      ),

      NearbyPlace(
        name: "Pochera Waterfall",
        type: "Waterfall",
        description:
            "Wider and shorter than Kuntala, falling into a deep "
            "pool. The pool is dangerous - swimming is not advised.",
        distance: "25 km",
        icon: Icons.water,
        isPaid: true,
        price: 30,
        address: "Pochera Waterfall, Nirmal District, Telangana",
      ),

      NearbyPlace(
        name: "Basar Saraswati Temple",
        type: "Temple",
        description:
            "One of the few Saraswati temples in India, on the "
            "Godavari. Children are brought here for Akshara Abhyasam.",
        distance: "50 km",
        icon: Icons.temple_hindu,
        isPaid: false,
        address: "Gnana Saraswati Temple, Basar, Nirmal District, "
            "Telangana",
      ),

      NearbyPlace(
        name: "Kawal Tiger Reserve",
        type: "Wildlife",
        description:
            "Teak and bamboo forest on the Godavari catchment. Safari "
            "permits are limited and must be arranged ahead.",
        distance: "60 km",
        icon: Icons.forest,
        isPaid: true,
        price: 300,
        address: "Kawal Tiger Reserve, Jannaram, Mancherial District, "
            "Telangana",
      ),
    ],
  ),
  // -------------------------
  // GULBARGA (KALABURAGI)
  // -------------------------
  Destination(
    name: "Gulbarga",
    categories: const ["Spiritual Trips", "Weekend Trips", "Budget Trips"],
    image: "",
    description:
        "A Bahmani capital in north Karnataka, and one of the most "
        "visited Sufi shrines in south India. The fort's mosque was "
        "built without a courtyard - the only one of its kind in the "
        "country.",
    duration: "2 Days",
    distance: "220 km",
    budget: "₹2000+",
    rating: 4.5,

    nearbyPlaces: [
      NearbyPlace(
        name: "Khwaja Bandanawaz Dargah",
        type: "Dargah",
        description:
            "The shrine of the 14th-century Sufi saint Khwaja "
            "Bandanawaz Gesudaraz. Visited by people of every faith, "
            "busiest during the annual Urs.",
        distance: "0 km",
        icon: Icons.mosque,
        isPaid: false,
        address: "Khwaja Bandanawaz Dargah, Kalaburagi, Karnataka",
      ),

      NearbyPlace(
        name: "Jama Masjid, Gulbarga Fort",
        type: "Mosque",
        description:
            "Built in 1367 inside the fort, and the only mosque in "
            "India with no open courtyard - the whole prayer hall is "
            "roofed with domes.",
        distance: "3 km",
        icon: Icons.mosque,
        isPaid: false,
        address: "Jama Masjid, Gulbarga Fort, Kalaburagi, Karnataka",
      ),

      NearbyPlace(
        name: "Gulbarga Fort",
        type: "Fort",
        description:
            "A moated Bahmani fort, largely ruined but walkable, with "
            "the Jama Masjid still standing inside it.",
        distance: "3 km",
        icon: Icons.castle,
        isPaid: false,
        address: "Gulbarga Fort, Kalaburagi, Karnataka",
      ),

      NearbyPlace(
        name: "Sharana Basaveshwara Temple",
        type: "Temple",
        description:
            "A working Lingayat temple with a large tank beside it, in "
            "the middle of the city.",
        distance: "2 km",
        icon: Icons.temple_hindu,
        isPaid: false,
        address: "Sharana Basaveshwara Temple, Kalaburagi, Karnataka",
      ),
    ],
  ),

  // -------------------------
  // HYDERABAD OLD CITY
  // -------------------------
  //
  // The one destination where `distance` is not a journey out of
  // Hyderabad - it is Hyderabad. Kept because the old city is a
  // genuine devotional and heritage destination in its own right, and
  // a traveller coming in from elsewhere in the state is exactly who
  // this list is for.
  Destination(
    name: "Hyderabad Old City",
    categories: const ["Spiritual Trips", "Budget Trips", "Hidden Gems"],
    image: "",
    description:
        "Four hundred years of Qutb Shahi city packed into a few "
        "streets - one of India's largest mosques, the Charminar, and "
        "the bazaars around them.",
    duration: "1 Day",
    distance: "0 km",
    budget: "₹800+",
    rating: 4.6,

    nearbyPlaces: [
      NearbyPlace(
        name: "Mecca Masjid",
        type: "Mosque",
        description:
            "One of the largest mosques in India, begun in 1614 and "
            "finished under Aurangzeb. Bricks made from soil brought "
            "from Mecca are set into the central arch.",
        distance: "0 km",
        icon: Icons.mosque,
        isPaid: false,
        address: "Mecca Masjid, Charminar, Hyderabad, Telangana",
      ),

      NearbyPlace(
        name: "Charminar",
        type: "Heritage",
        description:
            "The 1591 monument the old city is built around, with a "
            "mosque on its upper floor.",
        distance: "0 km",
        icon: Icons.account_balance,
        isPaid: true,
        price: 25,
        address: "Charminar, Hyderabad, Telangana",
      ),

      NearbyPlace(
        name: "St. Joseph's Cathedral",
        type: "Church",
        description:
            "The Gunfoundry parish dates to 1820, when it started in a "
            "hut on this spot. The present church was begun in 1870, "
            "opened on Christmas Eve 1875, and named the cathedral of "
            "the diocese in 1887 - Gothic arches, imported stained "
            "glass and five bells brought from Milan.",
        distance: "4 km",
        icon: Icons.church,
        isPaid: false,
        images: const ["assets/images/destinations/stjosephs.jpg"],
        address: "St. Joseph's Cathedral, Gunfoundry, Hyderabad, Telangana",
      ),

      NearbyPlace(
        name: "Birla Mandir",
        type: "Temple",
        description:
            "A white marble hill temple above Hussain Sagar, open to "
            "all. Best at sunset, and no photography inside.",
        distance: "5 km",
        icon: Icons.temple_hindu,
        isPaid: false,
        address: "Birla Mandir, Naubat Pahad, Hyderabad, Telangana",
      ),

      NearbyPlace(
        name: "Qutb Shahi Tombs",
        type: "Heritage",
        description:
            "The domed tombs of seven Qutb Shahi sultans, in a garden "
            "complex beside Golconda.",
        distance: "9 km",
        icon: Icons.account_balance,
        isPaid: true,
        price: 20,
        address: "Qutb Shahi Tombs, Ibrahim Bagh, Hyderabad, Telangana",
      ),
    ],
  ),

  // -------------------------
  // BHADRACHALAM
  // -------------------------
  Destination(
    name: "Bhadrachalam",
    // A temple town first, and a cheap one - the darshan is free and
    // the town is small enough to walk. Heritage because the temple
    // and the Godavari ghats are the whole reason to come.
    categories: const [
      "Spiritual Trips",
      "Budget Trips",
      "Heritage",
    ],
    image: "assets/images/destinations/bhadrachalam.jpg",
    description:
        "Sri Sita Ramachandraswamy temple on the banks of the "
        "Godavari, and the ghats below it.",
    duration: "2 Days",
    distance: "310 km",
    budget: "₹2000+",
    rating: 4.6,

    nearbyPlaces: [
      NearbyPlace(
        name: "Sri Sita Ramachandraswamy Temple",
        type: "Temple",
        description:
            "The temple the town is built around, on a hillock above "
            "the Godavari. Busiest at Sri Rama Navami, when the "
            "kalyanam draws crowds from across both states.",
        distance: "0.5 km",
        icon: Icons.temple_hindu,
        isPaid: false,
        address:
            "Sri Sita Ramachandraswamy Temple, Bhadrachalam, "
            "Bhadradri Kothagudem, Telangana",
      ),

      NearbyPlace(
        name: "Godavari Ghat",
        type: "River",
        description:
            "The bathing steps below the temple. Quietest at first "
            "light, before the queues start.",
        distance: "1 km",
        icon: Icons.water,
        isPaid: false,
        address: "Godavari Ghat, Bhadrachalam, Telangana",
      ),

      NearbyPlace(
        name: "Parnasala",
        type: "Pilgrimage",
        description:
            "Riverside spot held to be where Rama, Sita and Lakshmana "
            "stayed in exile. An easy half-day from the temple.",
        distance: "35 km",
        icon: Icons.forest,
        isPaid: false,
        address: "Parnasala, Bhadradri Kothagudem, Telangana",
      ),

      NearbyPlace(
        name: "Kinnerasani Wildlife Sanctuary",
        type: "Wildlife",
        description:
            "Deciduous forest around the Kinnerasani reservoir, with "
            "a deer park. Worth the detour if you are staying a "
            "second day.",
        distance: "60 km",
        icon: Icons.pets,
        isPaid: true,
        price: 50,
        address: "Kinnerasani Wildlife Sanctuary, Palvancha, Telangana",
      ),
    ],
  ),

  // -------------------------
  // HYDERABAD OLD CITY
  // -------------------------
  Destination(
    name: "Hyderabad Old City",
    // Not a trip out of the city - a day inside it. Kept in Weekend
    // Trips because that is where someone with a free Saturday and no
    // budget for fuel will look.
    categories: const [
      "Heritage",
      "Budget Trips",
      "Weekend Trips",
    ],
    image: "assets/images/destinations/hyderabad_old_city.jpg",
    description:
        "Charminar, Mecca Masjid and Laad Bazaar - a day on foot in "
        "the oldest part of the city.",
    duration: "1 Day",
    distance: "6 km",
    budget: "₹600+",
    rating: 4.5,

    nearbyPlaces: [
      NearbyPlace(
        name: "Charminar",
        type: "Heritage",
        description:
            "The 1591 monument the quarter is named for. You can "
            "climb to the first balcony; go early, the stairs are "
            "narrow and the queue is not.",
        distance: "0 km",
        icon: Icons.account_balance,
        isPaid: true,
        price: 25,
        address: "Charminar, Char Kaman, Hyderabad, Telangana",
      ),

      NearbyPlace(
        name: "Mecca Masjid",
        type: "Mosque",
        description:
            "One of the oldest and largest mosques in the country, a "
            "minute's walk from Charminar. Dress modestly; it is a "
            "working mosque, not a monument.",
        distance: "0.2 km",
        icon: Icons.mosque,
        isPaid: false,
        address: "Mecca Masjid, Charminar, Hyderabad, Telangana",
      ),

      NearbyPlace(
        name: "Laad Bazaar",
        type: "Market",
        description:
            "The lane of bangle shops running west from Charminar. "
            "Lacquer and stone bangles, pearls, and wedding shopping "
            "at every price.",
        distance: "0.3 km",
        icon: Icons.shopping_bag,
        isPaid: false,
        address: "Laad Bazaar, Charminar, Hyderabad, Telangana",
      ),

      NearbyPlace(
        name: "Chowmahalla Palace",
        type: "Palace",
        description:
            "The Nizams' seat, with the durbar hall, vintage cars and "
            "a courtyard that is the quietest place in the Old City.",
        distance: "1 km",
        icon: Icons.castle,
        isPaid: true,
        price: 80,
        address: "Chowmahalla Palace, Khilwat, Hyderabad, Telangana",
      ),

      NearbyPlace(
        name: "Salar Jung Museum",
        type: "Museum",
        description:
            "One family's collection, large enough to need a whole "
            "afternoon. Closed on Fridays.",
        distance: "2 km",
        icon: Icons.museum,
        isPaid: true,
        price: 50,
        address: "Salar Jung Museum, Darushifa, Hyderabad, Telangana",
      ),
    ],
  ),

  // -------------------------
  // MEDAK
  // -------------------------
  Destination(
    name: "Medak",
    // Close, cheap, and almost nobody outside the state has heard of
    // the cathedral - which is what Hidden Gems is for.
    categories: const [
      "Weekend Trips",
      "Budget Trips",
      "Heritage",
      "Hidden Gems",
    ],
    image: "assets/images/destinations/medak.jpg",
    description:
        "A cathedral with stained glass you would not expect, and a "
        "Kakatiya fort above the town.",
    duration: "1 Day",
    distance: "100 km",
    budget: "₹900+",
    rating: 4.4,

    nearbyPlaces: [
      NearbyPlace(
        name: "Medak Cathedral",
        type: "Church",
        description:
            "Consecrated in 1924 and among the largest churches in "
            "Asia. The stained glass is the reason to time a visit "
            "for late afternoon.",
        distance: "0.5 km",
        icon: Icons.church,
        isPaid: false,
        address: "Medak Cathedral, Medak, Telangana",
      ),

      NearbyPlace(
        name: "Medak Fort",
        type: "Fort",
        description:
            "Kakatiya-era fort on the hill above the town, with the "
            "cannon and the gateways still standing. A short, steep "
            "climb for the view over Medak.",
        distance: "3 km",
        icon: Icons.castle,
        isPaid: false,
        address: "Medak Fort, Medak, Telangana",
      ),

      NearbyPlace(
        name: "Pocharam Wildlife Sanctuary",
        type: "Wildlife",
        description:
            "Forest and a lake around the Pocharam reservoir, with a "
            "deer park. Best between November and February.",
        distance: "45 km",
        icon: Icons.pets,
        isPaid: true,
        price: 50,
        address: "Pocharam Wildlife Sanctuary, Medak, Telangana",
      ),

      NearbyPlace(
        name: "Singur Dam",
        type: "Dam",
        description:
            "Reservoir on the Manjira that supplies the city. An easy "
            "stop on the way back to Hyderabad.",
        distance: "35 km",
        icon: Icons.water,
        isPaid: false,
        address: "Singur Dam, Sangareddy, Telangana",
      ),
    ],
  ),
];
