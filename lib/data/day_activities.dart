import '../services/nearby_service.dart';

/// What a day out can hold, for Plan a day out with many stops (Lokesh,
/// 19 Oct 2026): the chips in groups, the words people search with, and
/// where each finds its real places - Near you's lists, which come from
/// Batasari's server with each place's own links checked.
class DayActivities {
  DayActivities._();

  /// The chips, in groups. Everything here is also in
  /// CompanionTrip.activities (and the database's check).
  static const List<(String, List<String>)> groups = [
    (
      "Fun",
      [
        "Movie",
        "Event or concert",
        "Go-karting",
        "Amusement or water park",
        "Bowling or gaming",
        "Boating",
      ],
    ),
    ("Food", ["Breakfast", "Lunch", "Dinner", "Food walk", "Cafe hopping"]),
    ("Chill", ["Hangout spot", "Park or lake", "Shopping"]),
    ("Active", ["Sports", "Gym", "Morning ride or trek"]),
    (
      "Explore",
      [
        "Temple visit",
        "Zoo",
        "Museum",
        "Caves",
        "Waterfall",
        "Roam the city",
        "Local sightseeing",
        "Photo walk",
      ],
    ),
  ];

  /// New in day plans with many stops: marked NEW on their chips.
  static const Set<String> fresh = {
    "Breakfast",
    "Lunch",
    "Dinner",
    "Zoo",
    "Caves",
    "Waterfall",
    "Boating",
  };

  /// Found everywhere, so never hidden: a meal, a walk, a look around.
  static const Set<String> everyday = {
    "Breakfast",
    "Lunch",
    "Dinner",
    "Food walk",
    "Cafe hopping",
    "Hangout spot",
    "Roam the city",
    "Local sightseeing",
    "Photo walk",
    "Temple visit",
    "Morning ride or trek",
  };

  /// Where an activity's real places come from: a Near you list and the
  /// kinds in it that fit. Empty kinds: any place in the list.
  static const Map<String, (String, List<String>)> sources = {
    "Breakfast": ("food", ["Restaurant", "Café", "Quick bites"]),
    "Lunch": ("food", ["Restaurant", "Quick bites", "Food court"]),
    "Dinner": ("food", ["Restaurant", "Food court"]),
    "Food walk": ("food", ["Quick bites", "Restaurant", "Food court"]),
    "Cafe hopping": ("food", ["Café"]),
    "Hangout spot": ("food", ["Café"]),
    "Movie": ("town", ["Cinema"]),
    "Shopping": ("town", ["Mall", "Market", "Department store"]),
    "Gym": ("town", ["Gym"]),
    "Sports": ("town", ["Sports centre", "Stadium"]),
    "Event or concert": (
      "town",
      ["Theatre", "Arts centre", "Event venue", "Stadium"],
    ),
    "Go-karting": ("fun", ["Go-karting"]),
    "Amusement or water park": ("fun", ["Amusement park", "Water park"]),
    "Bowling or gaming": (
      "fun",
      [
        "Bowling",
        "Gaming zone",
        "Escape room",
        "Trampoline park",
        "Mini golf",
        "Paintball",
      ],
    ),
    "Zoo": ("fun", ["Zoo", "Aquarium"]),
    "Boating": ("fun", ["Boating"]),
    // Every temple around, not only the few famous ones Sights carries
    // (Lokesh, 24 Oct 2026: "some of the temples are missing").
    "Temple visit": (
      "temples",
      ["Temple", "Jain temple", "Gurudwara", "Buddhist site"],
    ),
    "Museum": ("sights", ["Museum", "Gallery"]),
    "Park or lake": ("sights", ["Park", "Lake", "Garden", "Nature reserve"]),
    "Caves": ("sights", ["Cave"]),
    "Waterfall": ("sights", ["Waterfall"]),
    "Morning ride or trek": ("sights", ["Hilltop", "Viewpoint"]),
    "Local sightseeing": ("sights", []),
    "Photo walk": (
      "sights",
      [
        "Viewpoint",
        "Monument",
        "Fort",
        "Palace",
        "Heritage site",
        "Attraction",
        "Lake",
      ],
    ),
  };

  /// The words people search with, beyond the activities' own names.
  static const Map<String, List<String>> synonyms = {
    "Boating": ["boat", "boating", "lake ride", "paddle"],
    "Movie": ["movie", "film", "cinema", "theatre", "pvr", "inox"],
    "Shopping": ["shop", "mall", "market", "bazaar", "clothes"],
    "Go-karting": ["kart", "karting", "go kart", "racing"],
    "Amusement or water park": [
      "amusement",
      "water park",
      "theme park",
      "wonderla",
      "rides",
      "snow",
    ],
    "Bowling or gaming": [
      "bowling",
      "gaming",
      "arcade",
      "escape room",
      "trampoline",
      "paintball",
      "mini golf",
    ],
    "Zoo": ["zoo", "animals", "aquarium", "safari", "wildlife"],
    "Temple visit": ["temple", "mandir", "darshan", "pooja"],
    "Museum": ["museum", "gallery", "exhibition"],
    "Caves": ["cave", "caves"],
    "Waterfall": ["waterfall", "falls", "jalapatham"],
    "Park or lake": ["park", "lake", "garden", "picnic"],
    "Cafe hopping": ["cafe", "coffee", "chai", "tea"],
    "Lunch": ["lunch", "biryani", "meals", "thali", "restaurant"],
    "Dinner": ["dinner", "biryani", "restaurant"],
    "Breakfast": ["breakfast", "tiffin", "idli", "dosa"],
    "Food walk": ["street food", "food walk", "chaat"],
    "Gym": ["gym", "workout", "fitness"],
    "Sports": ["sports", "cricket", "football", "badminton", "turf"],
    "Event or concert": [
      "event",
      "concert",
      "show",
      "standup",
      "comedy",
      "play",
    ],
    "Morning ride or trek": [
      "trek",
      "hike",
      "ride",
      "cycling",
      "hill",
      "sunrise",
    ],
    "Hangout spot": ["hangout", "chill"],
    "Photo walk": ["photo", "photography", "pictures"],
    "Roam the city": ["roam", "walk", "explore"],
    "Local sightseeing": ["sightseeing", "sights", "tour"],
  };

  /// What Google Maps is searched for, for more of an activity's places
  /// than the free map knows: "go-karting", "restaurants".
  static String mapsWords(String activity) => switch (activity) {
    "Breakfast" => "breakfast places",
    "Lunch" || "Dinner" => "restaurants",
    "Food walk" => "street food",
    "Cafe hopping" || "Hangout spot" => "cafes",
    "Movie" => "cinemas",
    "Shopping" => "malls",
    "Gym" => "gyms",
    "Sports" => "sports centres",
    "Event or concert" => "event venues",
    "Go-karting" => "go-karting",
    "Amusement or water park" => "amusement parks",
    "Bowling or gaming" => "bowling and gaming",
    "Zoo" => "zoos",
    "Boating" => "boating",
    "Temple visit" => "temples",
    "Museum" => "museums",
    "Park or lake" => "parks",
    "Caves" => "caves",
    "Waterfall" => "waterfalls",
    "Morning ride or trek" => "treks",
    "Local sightseeing" || "Photo walk" => "tourist attractions",
    _ => activity.toLowerCase(),
  };

  /// Every activity in a chip, in order.
  static List<String> get all => [for (final g in groups) ...g.$2];

  /// Activities matching [query], by name or a word people use for it.
  static List<String> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.length < 2) return const [];

    return [
      for (final a in all)
        if (a.toLowerCase().contains(q) ||
            (synonyms[a] ?? const []).any(
              (w) => w.contains(q) || q.contains(w),
            ))
          a,
    ];
  }

  /// Whether [activity]'s kind of place is in [lists] (Near you's lists
  /// around the plan's city, by category). True when it's everyday,
  /// has no places, or its list isn't known - only a list that arrived
  /// without one hides it (Lokesh: "if they are available only show in
  /// that city or place, if not don't show them").
  static bool isThere(String activity, Map<String, List<LivePlace>?> lists) {
    if (everyday.contains(activity)) return true;

    final source = sources[activity];
    if (source == null) return true;

    final places = lists[source.$1];
    if (places == null) return true;

    return placesFor(activity, places).isNotEmpty;
  }

  /// The places in [places] that fit [activity], nearest first - for a
  /// temple or a sight, the famous ones first (Birla Mandir before the
  /// shrine round the corner).
  static List<LivePlace> placesFor(String activity, List<LivePlace> places) {
    final source = sources[activity];
    final kinds = source?.$2 ?? const <String>[];
    final famousFirst = source?.$1 == "temples" || source?.$1 == "sights";

    return [
      for (final p in places)
        if (kinds.isEmpty || kinds.contains(p.kind)) p,
    ]..sort(
      (a, b) => famousFirst && a.notable != b.notable
          ? (a.notable ? -1 : 1)
          : a.distanceM.compareTo(b.distanceM),
    );
  }
}
