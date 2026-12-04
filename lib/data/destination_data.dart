import 'package:flutter/material.dart';
import '../models/destination_model.dart';
import '../models/nearby_place_model.dart';
import 'india_places.dart';

// No stock photos (removed 21 Oct 2026): they weren't these places - the
// Taj Mahal for a Telangana temple, the pyramids for Araku's Tribal
// Museum, the Alps for Ananthagiri - and three no longer loaded. A guide
// shows its own photo (assets/images/destinations); a place to visit
// shows its icon until it has a real photo of itself.

// Entry fees are indicative only. Batasari does not collect them -
// they are paid at the location.

// `distance` is approximate road distance from Hyderabad, for every
// destination. Araku Valley used to read "120 km", which is the
// distance from Visakhapatnam - anything deriving travel cost or
// time from it was off by a factor of five.

// `rating` is an editorial figure, not an average of real reviews.
// Nothing in the app collects ratings yet, so these should be
// replaced the moment there is real review data to average.

/// The sights in Batasari's guides whose names match [query], best
/// first - so Home's search shows a temple by its own name, not only the
/// guide it is in. Swarnagiri Temple is in no public list, and typed as
/// "swaranagiri" found nothing at all (Lokesh, 4 Dec 2026). A sight in
/// two guides is listed once.
List<(Destination, NearbyPlace)> searchGuidePlaces(
  String query, {
  int limit = 6,
}) {
  // A letter or two is only the start of a name: the place list answers
  // those, as a guide's sights did before.
  if (query.trim().length < 3) return const [];

  final hits = <(int, Destination, NearbyPlace)>[];
  final seen = <String>{};

  for (final d in destinations) {
    for (final p in d.nearbyPlaces) {
      final tier = nameMatch(p.name, query);

      if (tier != null && seen.add(p.name.toLowerCase())) {
        hits.add((tier, d, p));
      }
    }
  }

  hits.sort((a, b) => a.$1.compareTo(b.$1));

  return [for (final (_, d, p) in hits.take(limit)) (d, p)];
}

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
    // Two lines on the page, the rest on "Read more" (Lokesh, 10 Nov 2026).
    description:
        "Tirumala, in the seven Seshachalam hills above Tirupati, is home "
        "to the Sri Venkateswara Swamy temple - one of the most visited "
        "temples in the world, with tens of thousands of pilgrims every "
        "day. Pilgrims climb the Alipiri or Srivari Mettu footpaths, or "
        "take the ghat road by bus or car. Darshan is free in the Sarva "
        "Darshan queue, or with a ₹300 Special Entry ticket booked online "
        "with TTD; a tonsure and the famous laddu prasadam are part of most "
        "visits. Close by: the Padmavathi Ammavari temple at Tiruchanoor, "
        "Kapila Theertham and the Akasa Ganga falls.",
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
        address:
            "Srisailam Mallikarjuna Swamy Temple, Srisailam, "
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
        // By road round the gorge; 3 km as the crow flies (read 8).
        distance: "14 km",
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
        address:
            "Nagarjunakonda Island Museum, Nalgonda District, "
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
    categories: const ["Weekend Trips", "Adventure Trips", "Hidden Gems"],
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
        address:
            "Gandikota Gorge View Point, Kadapa District, "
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
    image: "assets/images/destinations/bhadrachalam.jpg",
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
        address:
            "Sri Sita Ramachandraswamy Temple, Bhadrachalam, "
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
        address:
            "Kinnerasani Wildlife Sanctuary, Bhadradri Kothagudem "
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

      // Lokesh, 24 Oct 2026: "you missed the famous temples swarnagiri".
      // Its place is from the Google Maps link he sent.
      NearbyPlace(
        name: "Swarnagiri Temple",
        type: "Temple",
        description:
            "Sri Venkateswara's temple on the Manepally hills, carved "
            "in grey stone, with a temple tank.",
        distance: "5 km",
        icon: Icons.temple_hindu,
        isPaid: false,
        address:
            "Swarnagiri Sree Venkateswara Swamy Devasthanam, Manepally "
            "Hills, Bhuvanagiri, Telangana",
      ),

      // Road distances from Bhongir: Yadagirigutta is 10 km away as the
      // crow flies, Kolanupaka 25 (they read 35 and 20).
      NearbyPlace(
        name: "Yadadri Temple",
        type: "Temple",
        description:
            "The Lakshmi Narasimha hill temple, rebuilt in recent "
            "years entirely in black granite.",
        distance: "13 km",
        icon: Icons.temple_hindu,
        isPaid: false,
        address:
            "Yadadri Lakshmi Narasimha Swamy Temple, Yadagirigutta, "
            "Telangana",
      ),

      NearbyPlace(
        name: "Kolanupaka Jain Temple",
        type: "Temple",
        description:
            "A very old Jain centre with a jade Mahavira idol. Small, "
            "calm, and almost never busy.",
        distance: "30 km",
        icon: Icons.account_balance,
        isPaid: false,
        address: "Kolanupaka Jain Temple, Aler, Telangana",
      ),
    ],
  ),

  // -------------------------
  // KUNTALA
  // -------------------------
  Destination(
    name: "Kuntala",
    categories: const ["Adventure Trips", "Budget Trips", "Hidden Gems"],
    image: "assets/images/destinations/kuntala.jpg",
    description:
        "The tallest waterfall in Telangana, in the Adilabad forests. "
        "Worth the drive only in and just after the monsoon - it "
        "thins to a trickle by summer.",
    duration: "2 Days",
    // Road distance from Hyderabad, by NH44 and Nirmal (read 250).
    distance: "280 km",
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
        address:
            "Kuntala Waterfall, Neradigonda, Adilabad District, "
            "Telangana",
      ),

      // Road distances from the falls (Lokesh, 27 Oct 2026: "those km
      // are wrong"): Pochera 40, Basar 135, Kawal at Jannaram 80 - they
      // read 25, 50 and 60. Both falls are in Adilabad district, not
      // Nirmal.
      NearbyPlace(
        name: "Pochera Waterfall",
        type: "Waterfall",
        description:
            "Wider and shorter than Kuntala, falling into a deep "
            "pool. The pool is dangerous - swimming is not advised.",
        distance: "40 km",
        icon: Icons.water,
        isPaid: true,
        price: 30,
        address: "Pochera Waterfall, Boath, Adilabad District, Telangana",
      ),

      NearbyPlace(
        name: "Basar Saraswati Temple",
        type: "Temple",
        description:
            "One of the few Saraswati temples in India, on the "
            "Godavari. Children are brought here for Akshara Abhyasam.",
        distance: "135 km",
        icon: Icons.temple_hindu,
        isPaid: false,
        address:
            "Gnana Saraswati Temple, Basar, Nirmal District, "
            "Telangana",
      ),

      NearbyPlace(
        name: "Kawal Tiger Reserve",
        type: "Wildlife",
        description:
            "Teak and bamboo forest on the Godavari catchment. Safari "
            "permits are limited and must be arranged ahead.",
        distance: "80 km",
        icon: Icons.forest,
        isPaid: true,
        price: 300,
        address:
            "Kawal Tiger Reserve, Jannaram, Mancherial District, "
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
    image: "assets/images/destinations/hyderabad_old_city.jpg",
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
];
