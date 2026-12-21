// ============================================================
// NEARBY PLACES - LIVE, FROM OPENSTREETMAP
// ============================================================
//
// GET /api/nearby?lat=17.36&lng=78.47&category=sights&radius=5000
//
// Real places around a point: sights, food, stays, and emergency
// services, with exact distances. Replaces the hand-written lists in
// destination_data.dart, which knew five places per destination, had
// distances written by eye, and - because Home's "Nearby" opened the
// first destination in the list when you had no trip planned - showed
// most people places around Ananthagiri Hills wherever they were.
//
// WHY OPENSTREETMAP
// -----------------
// Free, no API key, no billing account, and good coverage here: a test
// around Charminar returned the Nizam's Museum, police stations and
// hospitals by name. Google Places would be richer and costs money per
// request, which this app does not have.
//
// The price of free is etiquette. The public Overpass servers ask for
// an identifying User-Agent, modest query sizes, and no hammering - so
// every answer is cached, keyed on a rounded position, and a second
// server is tried only when the first fails.
//
// ATTRIBUTION
// -----------
// OpenStreetMap data is ODbL-licensed: any screen showing it must say
// "© OpenStreetMap contributors". The app does; the response carries
// the line so it cannot be forgotten.

const dns = require("dns");
const http = require("http");
const https = require("https");
const net = require("net");
const { createClient } = require("@supabase/supabase-js");
const { addedPlacesNear, addedPlacesNamed } = require("./added-places.js");
const { withBooking } = require("./official-booking.js");
const { memoryLimiter, clientIp } = require("./rate-limit.js");

const OVERPASS_SERVERS = [
  "https://overpass-api.de/api/interpreter",
  // One of the two machines behind overpass-api.de, asked directly:
  // the main name sometimes hands a query to the other, busier one,
  // which answers 504 (seen 2026-10-04: lz4 3 s, z 504 after 14 s).
  "https://lz4.overpass-api.de/api/interpreter",
  "https://overpass.private.coffee/api/interpreter",
  "https://maps.mail.ru/osm/tools/overpass/api/interpreter",
  "https://overpass.osm.jp/api/interpreter",
  "https://overpass.nchc.org.tw/api/interpreter",
];

// Servers asked at the very start. The busiest public server often
// answers "504, too busy" at once, and Vercel's shared network address
// queues behind other apps' queries on it, so one server alone is a
// gamble.
const START_WITH = 2;

// A server that has not answered in this long is usually queued behind
// heavier work. The next server starts while the first keeps going, and
// whichever answers first wins. One slow server used to spend the whole
// budget on its own, so nothing but places already cached around
// Hyderabad loaded - Mumbai and Chennai got "unavailable".
const HEDGE_AFTER_MS = 2000;

const USER_AGENT = "Batasari/1.0 (support@batasariapp.com)";

// Default search radius per category, in metres. Sights are worth a
// longer trip than a cup of tea; emergency help is worth a longer one
// than either.
const DEFAULT_RADIUS = {
  sights: 10000,
  // 2 km is a walk; a 3 km food query in a busy city centre is what
  // made the public map server time out.
  food: 2000,
  stays: 8000,
  emergency: 10000,
  // Fun (Lokesh, 19 Oct 2026): amusement and water parks, zoos,
  // go-karting, bowling and the like - worth a longer drive than a cup
  // of tea. Wonderla is 30 km out of Hyderabad.
  fun: 40000,
  // Town: cinemas, malls, gyms - across a city, not just round the corner.
  town: 8000,
  // Temples (Lokesh, 24 Oct 2026: "some of the temples are missing"):
  // every named temple, Jain temple, gurudwara and Buddhist site, not
  // only the famous few that Sights shows - worth a drive across a city.
  temples: 15000,
  // A rider stuck on a ride (Lokesh's notebook, 4 Dec 2026): the petrol
  // pumps and the bike repair and puncture shops near them - on a
  // highway the next one can be well out of town.
  fuel: 15000,
  repair: 15000,
  // Rest stops (Lokesh, 13 Dec 2026: "Beds, wash room, water ... Only
  // free not with money"): only free places - highway rest areas, petrol
  // pumps, gurudwaras, free toilets and drinking water. Sparse on a
  // highway, so further than petrol.
  rest: 25000,
};

// Petrol pumps and repair shops are worth knowing about without a name
// on the map: by their brand ("Indian Oil"), or by what they are. A
// stuck rider needs the one 2 km away, named or not.
const REPAIR_SHOPS = /^(motorcycle_repair|motorcycle|car_repair|tyres)$/;

function roadside(tags) {
  const t = tags || {};

  return t.amenity === "fuel" || REPAIR_SHOPS.test(t.shop || "") || t.craft === "mechanic" ||
    // A highway rest area is worth stopping at with no name on the map,
    // and so are a free toilet and a drinking water tap.
    t.highway === "rest_area" || t.highway === "services" ||
    t.amenity === "toilets" || t.amenity === "drinking_water";
}

// Rest stops by name: government rest houses and bungalows, the driver
// rest stops on highways (Indian Oil and Tata's Saarthi Aaram Kendra,
// the government's Apna Ghar, Nindra Daan Kendra between Jaipur and
// Ajmer), sleeping pods and railway retiring rooms.
const REST_NAMES = "rest ?house|inspection bungalow|travell?ers'? bungalow|dak bungalow|circuit house|" +
  "dormitory|sleeping pod|capsule hotel|capsule pod|retiring room|aa?ram kendra|apna ghar|nin?dra daan";

/// What kind of rest stop a place is, from its tags and name, or null.
function restKindOf(t) {
  const name = String(t.name || "").toLowerCase();

  if (t.highway === "rest_area") return "Highway rest area";
  if (t.highway === "services") return "Highway services";
  if (t.amenity === "toilets") return /^no$/i.test(String(t.fee || "").trim()) ? "Free toilet" : "Toilet";
  if (t.amenity === "drinking_water") return "Drinking water";
  if (/aa?ram kendra|apna ghar|nin?dra daan/.test(name)) return "Driver rest stop";
  if (/sleeping pod|capsule (hotel|pod)/.test(name)) return "Sleeping pods";
  if (/dormitory|retiring room/.test(name)) return "Dorm beds";
  if (/rest ?house|bungalow|circuit house/.test(name)) return "Rest house";
  if (t.amenity === "restaurant" && /dhaba/.test(name)) return "Dhaba";
  return null;
}

/// What stopping at a rest stop costs (Lokesh, 13 Dec 2026: "very cheap
/// and best ... in ascending order"), or null when it isn't known - never
/// guessed. From the map where it says (charge, fee), otherwise only what
/// is free for everyone: a petrol pump must give free toilets and
/// drinking water (the oil companies' rules for their dealers), a highway
/// rest area is free to stop at, and a gurudwara's langar is free to all.
/// { amount: rupees, label: the pin's few characters, detail: the line
/// under the name }.
function restPriceOf(tags, kind) {
  const t = tags || {};
  const charge = String(t.charge || "").trim();
  const rupees = chargeRupees(charge);

  // A free stop's line says what it's free for.
  const free = FREE_STOPS[kind || restKindOf(t) || (t.amenity === "fuel" ? "Petrol pump" : "")];
  const freeLine = { amount: 0, label: "Free", detail: free ? free.detail : "Free" };

  if (rupees === 0) return freeLine;

  if (rupees !== null) {
    const per = /night/i.test(charge) ? " a night"
      : /(hour|hr)/i.test(charge) ? " an hour"
      : /(person|head|bed)/i.test(charge) ? " a person"
      : /day/i.test(charge) ? " a day"
      : "";
    return { amount: rupees, label: `\u20b9${rupees}`, detail: `\u20b9${rupees}${per}` };
  }

  // Paid, with no amount on the map.
  if (/^yes$/i.test(String(t.fee || "").trim())) return null;
  if (/^no$/i.test(String(t.fee || "").trim()) || free) return freeLine;

  return null;
}

// The free rest stops (Lokesh, 13 Dec 2026: "Beds, wash room, water ...
// Only free not with money"): what each is free for, and what it has.
// A petrol pump must let anyone use its toilet and drinking water (the
// oil companies' rules for their dealers); a gurudwara's langar is free
// to all, with water and a washroom, and many give a traveller a bed -
// to be asked for, so "beds_ask", never promised. A rest area or a free
// toilet says more where its map tags do (toilets, drinking_water).
const FREE_STOPS = {
  "Highway rest area": { detail: "Free to stop and rest", offers: [] },
  "Petrol pump": { detail: "Free washroom and drinking water", offers: ["washroom", "water"] },
  Gurudwara: {
    detail: "Free langar, water and washroom - often a bed, ask",
    offers: ["beds_ask", "washroom", "water", "food"],
  },
  "Free toilet": { detail: "Free washroom", offers: ["washroom"] },
  "Drinking water": { detail: "Free drinking water", offers: ["water"] },
};

/// What a free rest stop has - "beds_ask", "washroom", "water", "food" -
/// from its kind and, where the map says, its tags. [] for anything else.
function restOffersOf(tags, kind) {
  const t = tags || {};
  const free = FREE_STOPS[kind];

  if (!free) return [];

  const offers = new Set(free.offers);
  if (/^yes$/i.test(String(t.toilets || "").trim())) offers.add("washroom");
  if (/^yes$/i.test(String(t.drinking_water || "").trim())) offers.add("water");

  return ["beds", "beds_ask", "washroom", "water", "food"].filter((o) => offers.has(o));
}

/// Rupees from a map's charge tag ("100 INR", "INR 150/night", "Rs. 50",
/// "free"), or null: another currency, or no number.
function chargeRupees(text) {
  const s = String(text || "").trim().toLowerCase();

  if (!s) return null;
  if (/^(0|free|none|no charge)$/.test(s)) return 0;
  if (/(usd|eur|gbp|\$|\u20ac|\u00a3)/.test(s)) return null;

  const m = s.match(/\d{1,5}/);
  if (!m) return null;

  const n = Number(m[0]);
  return n <= 20000 ? n : null;
}

// A gurudwara's free langar is promised only where the name says it's
// one: a "saibaba temple" near Shamshabad was mapped as Sikh. Spellings
// on the map vary - Gurudwara, Gurdwara, Grudwara, ... Sahib.
const GURUDWARA_NAMES = /\bg[ua]?r?u?d+w?a?ra\b|\bsahib\b|singh sabha|khalsa|nanak/i;

/// A rest stop a rider can use for free: one of the free kinds, not
/// marked paid on the map. From any source - the map, Photon, Geoapify,
/// or a list kept from before (a dhaba or a hostel there is left out).
function isRestStop(p) {
  if (!FREE_STOPS[p.kind]) return false;
  if (p.paid || (p.price && p.price.amount > 0)) return false;
  if (p.kind === "Gurudwara" && !GURUDWARA_NAMES.test(String(p.name || ""))) return false;
  return true;
}

// How many of the commonest free stops a list keeps, nearest first: the
// three nearest pumps and taps, not every one within 8 km.
const REST_CAPS = { "Petrol pump": 3, "Drinking water": 3, "Free toilet": 5 };

/// The free rest stops in [places], nearest first, each with what it's
/// free for and what it has (a list kept from before may lack them), and
/// only the nearest few pumps, taps and toilets.
function freeRestStops(places) {
  const counts = {};

  return places
    .filter(isRestStop)
    .map((p) => ({
      ...p,
      price: { amount: 0, label: "Free", detail: FREE_STOPS[p.kind].detail },
      offers: p.offers?.length ? p.offers : restOffersOf({}, p.kind),
    }))
    .sort((a, b) => a.distanceM - b.distanceM)
    .filter((p) => {
      counts[p.kind] = (counts[p.kind] || 0) + 1;
      return !REST_CAPS[p.kind] || counts[p.kind] <= REST_CAPS[p.kind];
    });
}

const MAX_RADIUS = 30000;
const MAX_FUN_RADIUS = 40000;
// Rest stops are sparse on a highway: "Search 50 km" when none are
// within 25.
const MAX_REST_RADIUS = 50000;

// Results live six hours. Places do not move; a museum's opening hours
// changing within the afternoon is not a risk worth another query to a
// free public server.
const CACHE_TTL_MS = 6 * 60 * 60 * 1000;

// The persistent cache (nearby_cache in Supabase) keeps an area for a
// week. The in-memory map above is only a fast first check that dies
// with the function instance; this is the one that makes a slow free
// server tolerable.
const STORE_TTL_MS = 7 * 24 * 60 * 60 * 1000;

function makeStore() {
  if (!process.env.SUPABASE_URL || !process.env.SUPABASE_SERVICE_ROLE_KEY) {
    return null;
  }

  return createClient(
    process.env.SUPABASE_URL,
    process.env.SUPABASE_SERVICE_ROLE_KEY
  );
}

async function readStore(db, key) {
  if (!db) return null;

  try {
    const { data } = await db
      .from("nearby_cache")
      .select("body, fetched_at")
      .eq("key", key)
      .maybeSingle();

    if (!data) return null;

    return { at: new Date(data.fetched_at).getTime(), body: data.body };
  } catch {
    return null;
  }
}

/// The closest cached answer for this category within [maxMetres], with
/// every distance recomputed from where the traveller actually is.
///
/// The fallback for when the public map servers are too busy to answer
/// at all - which they say outright ("The server is probably too busy
/// to handle your request"). Places carry their own coordinates, so
/// re-measuring from the real position keeps every distance true; the
/// only approximation is which area was searched, and within a few
/// kilometres that is the same neighbourhood.
async function nearestStored(db, category, lat, lng, maxMetres = 8000) {
  if (!db) return null;

  try {
    // Keys only: the stored lists are large, and only the closest one
    // is needed. Reading every body made each lookup slower as the
    // cache grew.
    const { data } = await db
      .from("nearby_cache")
      .select("key")
      .like("key", `${category}:%`);

    let best = null;

    for (const row of data || []) {
      const [, la, ln] = row.key.split(":");
      const d = metresBetween(lat, lng, Number(la), Number(ln));

      if (d <= maxMetres && (!best || d < best.d)) {
        best = { d, key: row.key };
      }
    }

    if (!best) return null;

    const { data: stored } = await db
      .from("nearby_cache")
      .select("body")
      .eq("key", best.key)
      .maybeSingle();

    if (!stored) return null;
    best.body = stored.body;

    const places = (best.body.places || [])
      .map((p) => ({ ...p, distanceM: metresBetween(lat, lng, p.lat, p.lng) }))
      .sort((a, b) =>
        a.notable !== b.notable ? (a.notable ? -1 : 1) : a.distanceM - b.distanceM
      );

    return { ...best.body, places, approximate: true };
  } catch {
    return null;
  }
}

function writeStore(db, key, body) {
  if (!db) return;

  db.from("nearby_cache")
    .upsert({ key, body, fetched_at: new Date().toISOString() })
    .then(({ error }) => {
      if (error) console.error("[nearby] cache write failed:", error.message);
    });
}
const CACHE_MAX = 500;
const cache = new Map();

// Lists being looked up again in the background, so one is not asked twice.
const refreshing = new Set();

// Names that describe what a place is rather than which place it is.
// OSM is full of nodes named just "Masjid" or "Temple"; a list of eight
// of them tells a traveller nothing and buries the ones with names.
const GENERIC_NAMES = new Set([
  "masjid", "mandir", "temple", "church", "mosque", "dargah", "gurudwara",
  "hospital", "clinic", "hotel", "restaurant", "lodge", "cafe", "café",
  "park", "police station", "pharmacy", "medical", "medical shop", "atm",
  "petrol bunk", "petrol pump", "bus stop", "view point", "viewpoint",
]);

// Fun's kinds, each asked for exactly: an exact tag uses the map
// server's index, where a pattern ("theme_park|zoo") reads every
// tourism tag in 40 km of a city - 56 seconds for Hyderabad.
const FUN_TAGS = [
  ["tourism", "theme_park"], ["tourism", "zoo"], ["tourism", "aquarium"],
  ["leisure", "water_park"], ["leisure", "amusement_arcade"], ["leisure", "bowling_alley"],
  ["leisure", "trampoline_park"], ["leisure", "ice_rink"], ["leisure", "escape_game"],
  ["leisure", "miniature_golf"], ["sport", "karting"], ["sport", "paintball"],
  ["amenity", "boat_rental"],
];

// Town: what a day out in the city needs that Food, Sights and Fun don't
// have - cinemas, malls and markets, gyms and sports, theatres and event
// venues - for Plan a day out's place picker (Lokesh, 19 Oct 2026).
// Exact tags too, for the same reason.
const TOWN_TAGS = [
  ["amenity", "cinema"], ["shop", "mall"], ["amenity", "marketplace"],
  ["shop", "department_store"], ["leisure", "fitness_centre"], ["leisure", "sports_centre"],
  ["leisure", "stadium"], ["amenity", "theatre"], ["amenity", "arts_centre"],
  ["amenity", "events_venue"],
];

/// A box around a point, as the map server writes one: (s,w,n,e).
function boxAround(lat, lng, radius) {
  const dLat = radius / 111320;
  const dLng = radius / (111320 * Math.cos((lat * Math.PI) / 180));

  return `(${(lat - dLat).toFixed(4)},${(lng - dLng).toFixed(4)},` +
    `${(lat + dLat).toFixed(4)},${(lng + dLng).toFixed(4)})`;
}

function queryFor(category, lat, lng, radius, { more = false } = {}) {
  const around = `(around:${radius},${lat},${lng})`;

  if (category === "sights" && more) return smallPlacesQuery(lat, lng, radius);

  if (category === "fun") {
    const box = boxAround(lat, lng, radius);

    return `[out:json][timeout:${Math.round(FUN_BUDGET_MS / 1000)}];(` +
      FUN_TAGS.map(([k, v]) => `nwr["${k}"="${v}"]["name"]${box};`).join("") +
      // Boat rides are often mapped as a jetty named for its boats -
      // "Boats to Budha Statue" on Hussain Sagar - not as boat rental.
      `nwr["amenity"="ferry_terminal"]["name"~"boat",i]${box};` +
      ");out center tags 120;";
  }

  // Stays (Lokesh's notebook, 20 Dec 2026: the hotels nearest you, "even
  // 100 m"): the map server sends the first places it finds, in no
  // particular order, so in a busy city all 80 could be 5 km away while
  // the lodge next door is left out. Three rings, each with its own
  // limit - 600 m, 2 km, then the whole radius - keep the closest ones
  // in every list; shape() drops the repeats.
  if (category === "stays") {
    const kinds = '["tourism"~"^(hotel|guest_house|hostel|resort|motel)$"]["name"]';
    const ring = (metres, most) =>
      `(nwr${kinds}(around:${Math.min(metres, radius)},${lat},${lng}););out center tags ${most};`;

    return `[out:json][timeout:12];${ring(600, 50)}${ring(2000, 60)}${ring(radius, 80)}`;
  }

  if (category === "town") {
    const box = boxAround(lat, lng, radius);

    return "[out:json][timeout:12];(" +
      TOWN_TAGS.map(([k, v]) => `nwr["${k}"="${v}"]["name"]${box};`).join("") +
      ");out center tags 100;";
  }

  const parts = {
    sights: [
      `nwr["tourism"~"^(attraction|viewpoint|museum|zoo|theme_park|gallery)$"]${around};`,
      `nwr["historic"~"^(monument|fort|castle|memorial|archaeological_site|ruins|palace)$"]${around};`,
      `nwr["natural"~"^(waterfall|peak|cave_entrance|beach)$"]["name"]${around};`,
      `nwr["leisure"~"^(park|nature_reserve)$"]["name"]${around};`,
      // Places of worship only when notable enough to have a Wikipedia
      // or Wikidata entry - otherwise every neighbourhood shrine in a
      // 15 km radius drowns the list.
      `nwr["amenity"="place_of_worship"]["wikidata"]${around};`,
    ],
    // Points only: eateries are mapped as points, and skipping buildings
    // makes the query several times quicker.
    food: [
      `node["amenity"~"^(restaurant|cafe|fast_food)$"]["name"]${around};`,
    ],
    emergency: [
      `nwr["amenity"~"^(hospital|clinic|police|pharmacy|fire_station)$"]["name"]${around};`,
    ],
    temples: [
      `nwr["amenity"="place_of_worship"]["religion"~"^(hindu|jain|buddhist|sikh)$"]["name"]${around};`,
    ],
    // Named or not: see roadside().
    fuel: [
      `nwr["amenity"="fuel"]${around};`,
    ],
    repair: [
      `nwr["shop"~"^(motorcycle_repair|motorcycle|car_repair|tyres)$"]${around};`,
      `nwr["craft"="mechanic"]${around};`,
    ],
    // Somewhere free to stop and rest on a ride (Lokesh, 13 Dec 2026:
    // "Only free not with money"): highway rest areas, petrol pumps,
    // gurudwaras, free toilets and drinking water - named or not (see
    // roadside()).
    //
    // Each kind is its own exact tag, never "~^(a|b)$": the map server
    // finds an exact tag from its index, but has to look through every
    // value for a pattern. On 13 Dec 2026, a busy day, highway rest
    // areas came back in under 2 seconds asked exactly and not within 60
    // as a pattern.
    rest: [
      `nwr["highway"="rest_area"]${around};`,
      // A petrol pump: free toilets and drinking water by the oil
      // companies' rules - the nearest few (freeRestStops), within 8 km.
      `nwr["amenity"="fuel"](around:${Math.min(radius, 8000)},${lat},${lng});`,
      // A gurudwara: langar is free to everyone, and many have rooms.
      `nwr["amenity"="place_of_worship"]["religion"="sikh"]["name"]${around};`,
      // Toilets only where the map says they're free: many charge.
      `nwr["amenity"="toilets"]["fee"="no"]${around};`,
      `node["amenity"="drinking_water"](around:${Math.min(radius, 8000)},${lat},${lng});`,
    ],
  };

  // 80 places are plenty for a list; asking for fewer is what keeps a
  // busy city centre's food query quick. A city has hundreds of temples:
  // 150 of them, the famous ones added on top (mergeTemples).
  const most = category === "temples" || category === "rest" ? 150 : 80;

  return `[out:json][timeout:12];(${(parts[category] || parts.sights).join("")});out center tags ${most};`;
}

/// "See all places around here": the small places locals know - a
/// viewpoint, a lake, a picnic spot, a garden, an old temple - within
/// 5 km. Points for most kinds and outlines only for parks, gardens and
/// lakes: the public map server answers this in about 6 seconds, where
/// the full sights query across 10 km timed out.
function smallPlacesQuery(lat, lng, radius) {
  const around = `(around:${Math.min(radius, 5000)},${lat},${lng})`;

  return (
    "[out:json][timeout:20];(" +
    [
      `node["tourism"~"^(attraction|viewpoint|picnic_site|museum)$"]${around};`,
      `way["tourism"~"^(attraction|viewpoint)$"]${around};`,
      `node["natural"~"^(waterfall|peak|cave_entrance)$"]["name"]${around};`,
      `node["historic"]["name"]${around};`,
      `way["leisure"~"^(park|garden|nature_reserve)$"]["name"]${around};`,
      `way["natural"="water"]["water"~"^(lake|reservoir)$"]["name"]${around};`,
    ].join("") +
    ");out center tags 150;"
  );
}

function kindOf(tags) {
  const t = tags || {};

  const rest = restKindOf(t);
  if (rest) return rest;

  // A go-kart track is mapped as a race track, or a sports centre, with
  // the sport saying what is raced.
  if (/(^|;)\s*karting\s*($|;)/.test(t.sport || "")) return "Go-karting";
  if (/(^|;)\s*paintball\s*($|;)/.test(t.sport || "")) return "Paintball";

  if (t.amenity === "place_of_worship") {
    return ({ hindu: "Temple", muslim: "Mosque", christian: "Church",
              sikh: "Gurudwara", buddhist: "Buddhist site", jain: "Jain temple" })[t.religion]
      || "Place of worship";
  }

  const labels = {
    viewpoint: "Viewpoint", museum: "Museum", attraction: "Attraction",
    zoo: "Zoo", theme_park: "Amusement park", gallery: "Gallery",
    // Fun.
    aquarium: "Aquarium", water_park: "Water park", amusement_arcade: "Gaming zone",
    bowling_alley: "Bowling", trampoline_park: "Trampoline park", ice_rink: "Snow & ice",
    escape_game: "Escape room", miniature_golf: "Mini golf", boat_rental: "Boating",
    // Only boat rides reach a list as one (the Fun query asks for jetties
    // named for their boats).
    ferry_terminal: "Boating",
    // Town.
    cinema: "Cinema", mall: "Mall", marketplace: "Market", department_store: "Department store",
    fitness_centre: "Gym", sports_centre: "Sports centre", stadium: "Stadium",
    theatre: "Theatre", arts_centre: "Arts centre", events_venue: "Event venue",
    monument: "Monument", fort: "Fort", castle: "Fort", memorial: "Memorial",
    archaeological_site: "Heritage site", ruins: "Ruins", palace: "Palace",
    waterfall: "Waterfall", peak: "Hilltop", cave_entrance: "Cave", beach: "Beach",
    park: "Park", nature_reserve: "Nature reserve",
    restaurant: "Restaurant", cafe: "Café", fast_food: "Quick bites",
    hotel: "Hotel", guest_house: "Guest house", hostel: "Hostel",
    resort: "Resort", motel: "Motel",
    hospital: "Hospital", clinic: "Clinic", police: "Police",
    pharmacy: "Pharmacy", fire_station: "Fire station",
    fuel: "Petrol pump", motorcycle_repair: "Bike repair", motorcycle: "Bike shop",
    drinking_water: "Drinking water",
    car_repair: "Mechanic", tyres: "Tyres & puncture", mechanic: "Mechanic",
    // "See all": the small places.
    picnic_site: "Picnic spot", garden: "Garden", water: "Lake",
    temple: "Temple", wayside_shrine: "Shrine", tomb: "Tomb",
    city_gate: "Old gate", building: "Heritage building",
  };

  const key = t.tourism || t.historic || t.natural || t.leisure || t.amenity || t.shop || t.craft;

  if (labels[key]) return labels[key];

  // Some other old thing worth a look.
  return t.historic ? "Heritage site" : "Place";
}

function metresBetween(lat1, lng1, lat2, lng2) {
  const toRad = (d) => (d * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;

  return Math.round(2 * 6371000 * Math.asin(Math.sqrt(a)));
}

/// The place's own WhatsApp number from the map, as wa.me wants it
/// (digits, with the country code), or null. Only a WhatsApp tag counts:
/// a phone number may not be on WhatsApp at all.
function whatsappOf(tags) {
  const raw = String(tags["contact:whatsapp"] || tags.whatsapp || "").split(";")[0];
  let digits = raw.replace(/\D/g, "");

  if (digits.length === 11 && digits.startsWith("0")) digits = digits.slice(1);
  if (digits.length === 10 && /^[6-9]/.test(digits)) digits = "91" + digits;

  return digits.length >= 11 && digits.length <= 13 ? digits : null;
}

// ------------------------------------------------------------
// LINKS THAT WORK
// ------------------------------------------------------------
//
// A Fun place's own website is shown only if it opens (Lokesh, 19 Oct
// 2026, as for the temples: "they should be only in working condition").
// Checked when an area's list is made, and stored with it for a week. A
// site that answers at all - even "forbidden" to a robot - is kept; one
// that's gone (404, 410, 5xx) or silent for 3 seconds is left out.

const LINK_TIMEOUT_MS = 3000;
const LINK_CHECKS_AT_ONCE = 10;

// A site may move a few times (to https, to www, to /en/); more than
// this is a loop or a trap.
const LINK_REDIRECTS = 5;

// Addresses a website check must never reach (security review, 24 Oct
// 2026): the server's own machine and network, and anything else that
// isn't the public internet. A website's address comes from
// OpenStreetMap or Wikidata, which anyone can edit - without this, an
// edit could point our server at itself.
// Two lists: one holding both kinds would also test an IPv4 address
// against the IPv6 rules, as ::ffff:a.b.c.d, and refuse every one.
const NOT_PUBLIC_V4 = new net.BlockList();
const NOT_PUBLIC_V6 = new net.BlockList();

for (const [address, bits] of [
  ["0.0.0.0", 8], // "this network"
  ["10.0.0.0", 8], // private
  ["100.64.0.0", 10], // carrier-grade NAT
  ["127.0.0.0", 8], // this machine
  ["169.254.0.0", 16], // link-local, cloud metadata
  ["172.16.0.0", 12], // private
  ["192.0.0.0", 24], // protocol assignments
  ["192.0.2.0", 24], // documentation
  ["192.88.99.0", 24], // old 6to4 relays
  ["192.168.0.0", 16], // private
  ["198.18.0.0", 15], // benchmarking
  ["198.51.100.0", 24], // documentation
  ["203.0.113.0", 24], // documentation
  ["224.0.0.0", 4], // multicast
  ["240.0.0.0", 4], // reserved, broadcast
]) {
  NOT_PUBLIC_V4.addSubnet(address, bits, "ipv4");
}

// IPv6: only global addresses (2000::/3), less the special ones in it.
for (const [address, bits] of [
  ["::", 3], // this machine, IPv4-mapped, everything below 2000::
  ["4000::", 2],
  ["8000::", 1], // private (fc00::/7), link-local (fe80::/10), multicast
  ["2001::", 23], // protocol assignments, Teredo
  ["2001:db8::", 32], // documentation
  ["2002::", 16], // 6to4, which can wrap a private IPv4 address
]) {
  NOT_PUBLIC_V6.addSubnet(address, bits, "ipv6");
}

function isPublicAddress(address) {
  const family = net.isIP(address);

  if (!family) return false;

  try {
    return family === 4 ? !NOT_PUBLIC_V4.check(address, "ipv4") : !NOT_PUBLIC_V6.check(address, "ipv6");
  } catch {
    return false;
  }
}

/// The address a website check may open: http or https on the usual
/// port, with no name and password in it, and - when it is written as
/// numbers - a public one. Null for anything else. A name is checked
/// where the connection is made (publicLookup), so it can't be switched
/// to a private address after being checked.
function checkableUrl(raw) {
  let url;

  try {
    url = new URL(raw);
  } catch {
    return null;
  }

  if (!/^https?:$/.test(url.protocol) || url.username || url.password) return null;
  if (url.port && !["80", "443"].includes(url.port)) return null;

  const host = url.hostname.replace(/^\[|\]$/g, "");

  if (net.isIP(host)) return isPublicAddress(host) ? url : null;

  // A name needs a dot, and can't be one that works only inside a network.
  if (!host.includes(".") || /\.(localhost|local|internal|lan|home\.arpa)\.?$/i.test(host)) return null;

  return url;
}

/// dns.lookup that refuses a name if any of its addresses isn't public.
/// It's what the connection itself uses, so what was checked is exactly
/// what is reached.
function publicLookup(hostname, options, callback) {
  const opts = options && typeof options === "object" ? options : {};

  dns.lookup(hostname, { ...opts, all: true }, (error, addresses) => {
    if (error) return callback(error);

    if (!addresses.length || addresses.some((a) => !isPublicAddress(a.address))) {
      const refused = new Error(`${hostname} is not on the public internet`);

      refused.code = "ENOTPUBLIC";
      return callback(refused);
    }

    if (opts.all) return callback(null, addresses);

    return callback(null, addresses[0].address, addresses[0].family);
  });
}

/// Opens [url] for its status and where it moves to, without downloading
/// the page. Connects only to public addresses.
function statusOf(url, signal) {
  return new Promise((resolve, reject) => {
    const request = (url.protocol === "https:" ? https : http).request(
      url,
      {
        method: "GET",
        headers: { "User-Agent": USER_AGENT, Accept: "text/html,*/*" },
        lookup: publicLookup,
        agent: false,
        signal,
      },
      (response) => {
        resolve({ status: response.statusCode, location: response.headers.location || null });

        // The status is all that matters; don't download the page.
        response.destroy();
      }
    );

    request.on("error", reject);
    request.end();
  });
}

// How a website is opened to check it. Tests put their own here.
const linkCheck = { open: statusOf };

function normalWebsite(raw) {
  let url = String(raw || "").split(";")[0].trim();

  if (!url) return null;
  if (!/^https?:\/\//i.test(url)) url = "https://" + url;

  try {
    const u = new URL(url);

    return /^https?:$/.test(u.protocol) && u.hostname.includes(".") ? u.toString() : null;
  } catch {
    return null;
  }
}

async function linkWorks(raw) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), LINK_TIMEOUT_MS);

  try {
    let url = checkableUrl(raw);

    for (let moves = 0; url && moves <= LINK_REDIRECTS; moves++) {
      const { status, location } = await linkCheck.open(url, controller.signal);

      if (status >= 300 && status < 400 && location) {
        // Where it moves to is checked as the first address was.
        url = checkableUrl(new URL(location, url).toString());
        continue;
      }

      return status < 400 || [401, 403, 405, 429].includes(status);
    }

    return false;
  } catch {
    return false;
  } finally {
    clearTimeout(timer);
  }
}

/// The map's Fun places, with Wikidata's big ones added where the map
/// lacks them - and Wikidata's website where the map has none. The same
/// place is matched by its Wikidata id when the map has one, otherwise
/// by name close by ("Wonderla" and "Wonderla amusement park").
function mergeFun(fromMap, fromWikidata) {
  const places = [...fromMap];
  const firstWord = (name) => name.toLowerCase().split(/\s+/)[0];

  for (const w of fromWikidata) {
    const qid = w.id.replace("wikidata/", "");
    const same = places.find(
      (p) =>
        p.wikidata === qid ||
        (metresBetween(p.lat, p.lng, w.lat, w.lng) < 2000 &&
          (p.name.toLowerCase().includes(firstWord(w.name)) ||
            w.name.toLowerCase().includes(firstWord(p.name))))
    );

    if (same) {
      same.notable = true;
      if (!same.website && w.website) same.website = w.website;
    } else {
      places.push(w);
    }
  }

  return places.sort((a, b) => a.distanceM - b.distanceM).slice(0, 100);
}

/// Leaves each place's website only if it opens.
async function keepWorkingLinks(places) {
  for (const p of places) p.website = normalWebsite(p.website);

  const todo = places.filter((p) => p.website);
  let next = 0;

  await Promise.all(
    Array.from({ length: Math.min(LINK_CHECKS_AT_ONCE, todo.length) }, async () => {
      while (next < todo.length) {
        const p = todo[next++];

        if (!(await linkWorks(p.website))) p.website = null;
      }
    })
  );

  return places;
}

function shape(elements, lat, lng, limit = 60, { nearestFirst = false } = {}) {
  const byName = new Map();

  for (const el of elements || []) {
    const tags = el.tags || {};
    const onTheRoad = roadside(tags);
    let name = (tags["name:en"] || tags.name || "").trim();

    if (onTheRoad && (name.length < 3 || GENERIC_NAMES.has(name.toLowerCase()))) {
      name = (tags["brand:en"] || tags.brand || tags.operator || "").trim() || kindOf(tags);
    }

    if (name.length < 3 || (!onTheRoad && GENERIC_NAMES.has(name.toLowerCase()))) continue;

    const pLat = el.lat ?? el.center?.lat;
    const pLng = el.lon ?? el.center?.lon;

    if (typeof pLat !== "number" || typeof pLng !== "number") continue;

    const place = {
      id: `${el.type}/${el.id}`,
      name,
      kind: kindOf(tags),
      lat: pLat,
      lng: pLng,
      distanceM: metresBetween(lat, lng, pLat, pLng),
      notable: Boolean(tags.wikidata || tags.wikipedia),
      wikidata: /^Q\d+$/.test(tags.wikidata || "") ? tags.wikidata : null,
      openingHours: tags.opening_hours || null,
      phone: tags.phone || tags["contact:phone"] || null,
      // A web address only: the map's tag can hold anything.
      website: normalWebsite(tags.website || tags["contact:website"]),
      whatsapp: whatsappOf(tags),
    };

    const price = restPriceOf(tags, place.kind);
    if (price) place.price = price;

    const offers = restOffersOf(tags, place.kind);
    if (offers.length) place.offers = offers;
    if (/^yes$/i.test(String(tags.fee || "").trim())) place.paid = true;

    // The same place is often mapped twice - a node and the building
    // around it. Keep whichever is closer. Two petrol pumps of one brand
    // are two pumps: those go by where they are (about 100 m) too.
    const key = onTheRoad
      ? `${name.toLowerCase()}@${pLat.toFixed(3)},${pLng.toFixed(3)}`
      : name.toLowerCase();
    const existing = byName.get(key);

    if (!existing || place.distanceM < existing.distanceM) {
      byName.set(key, place);
    }
  }

  // Notable first, then nearest: the fort people travel for belongs
  // above the café that happens to be a hundred metres closer. A place
  // to sleep is the other way round: the nearest, famous or not.
  const sorted = [...byName.values()].sort((a, b) =>
    !nearestFirst && a.notable !== b.notable
      ? (a.notable ? -1 : 1)
      : a.distanceM - b.distanceM
  );

  return (nearestFirst ? withoutNearTwins(sorted) : sorted).slice(0, limit);
}

/// A place mapped twice under nearly one name - "Vishnu Nivasam(TTD)"
/// and "Vishnu Nivasam" 49 m apart at Tirupati station, 20 Dec 2026 -
/// is one place: the same name once brackets, spaces and marks are set
/// aside, within 250 m. The first (nearer) is kept. Two of a chain
/// across a city are two places, and stay.
function withoutNearTwins(places) {
  const core = (name) =>
    String(name).toLowerCase().replace(/\([^)]*\)/g, " ").replace(/[^\p{L}\p{N}]+/gu, "");
  const kept = [];

  for (const p of places) {
    const c = core(p.name);
    const twin = c.length >= 3 && kept.some((k) =>
      core(k.name) === c && metresBetween(k.lat, k.lng, p.lat, p.lng) <= 250
    );

    if (!twin) kept.push(p);
  }

  return kept;
}

// The whole lookup shares one 15-second budget. Past that a traveller
// has given up; better to answer from a stored area, or say so, than
// keep the spinner going to the function's 30-second limit.
const LOOKUP_BUDGET_MS = 15000;

// Fun's map lookup gets less: Wikidata's big places are already in hand
// by then, and the websites still have to be checked. When the public
// servers answer at all, a city takes a few seconds.
const FUN_BUDGET_MS = 10000;

// A Fun list with only Wikidata's places (the map was too busy) is kept
// six hours rather than the week, so the map is asked again later and
// nobody waits on it in between.
const PARTIAL_TTL_MS = 6 * 60 * 60 * 1000;

// The first person to open a list for an area waits at most about
// firstAnswerMs: then Photon's or Wikidata's places are shown, the map
// servers being too busy, and the full lookup carries on in the
// background for the next person - done by backgroundByMs after the
// request came in, inside Vercel's 30-second limit. Lokesh, 27 Oct 2026:
// tabs "stuck" for 16 seconds, showing only after a refresh. In one
// object so the tests can make them short.
const timing = {
  firstAnswerMs: 6000,
  backgroundByMs: 27000,
};

/// Work that carries on after the answer has gone. Vercel's waitUntil -
/// read the way @vercel/functions reads it, without that package's two
/// dozen dependencies - keeps the function alive until the work ends or
/// the time limit comes. Elsewhere (a local server, the tests) the
/// promise simply runs. [run] is replaced in the tests.
const background = {
  run(promise) {
    globalThis[Symbol.for("@vercel/request-context")]?.get?.()?.waitUntil?.(promise);

    return promise;
  },
};

// Wikidata not answering in the time left.
const LATE = Symbol("late");

/// [promise]'s answer, or [fallback] if it hasn't come in [ms]. The
/// request isn't cancelled, only no longer waited for.
function within(promise, ms, fallback) {
  let timer;

  return Promise.race([
    promise,
    new Promise((resolve) => {
      timer = setTimeout(() => resolve(fallback), ms);
    }),
  ]).finally(() => clearTimeout(timer));
}

/// A free service that keeps failing gets a rest: after [after] failures
/// in a row it isn't asked for [restMs], and lists answer without it at
/// once instead of waiting on it. 28 Oct 2026: a burst of lookups got
/// this server ignored by Photon, and every list then waited six seconds
/// on it for nothing. Each function instance keeps its own count.
function breaker(name, after, restMs) {
  let failures = 0;
  let until = 0;

  return {
    get resting() {
      return Date.now() < until;
    },
    ok() {
      failures = 0;
    },
    failed() {
      failures++;

      if (failures >= after && Date.now() >= until) {
        until = Date.now() + restMs;
        failures = 0;
        console.error(`[nearby] ${name} failed ${after} times in a row: not asked for ${Math.round(restMs / 60000)} minutes`);
      }
    },
    reset() {
      failures = 0;
      until = 0;
    },
  };
}

const photonBreaker = breaker("Photon", 3, 10 * 60 * 1000);
const mapBreaker = breaker("The map servers", 3, 3 * 60 * 1000);

async function askServer(server, query, signal) {
  const response = await fetch(server, {
    method: "POST",
    headers: {
      "User-Agent": USER_AGENT,
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: "data=" + encodeURIComponent(query),
    signal,
  });

  if (!response.ok) {
    throw new Error(`Overpass ${response.status} from ${new URL(server).host}`);
  }

  const json = await response.json();
  const elements = json.elements || [];

  // A query that overruns on the server still comes back 200, with the
  // reason in "remark" and nothing found.
  if (!elements.length && /runtime error/i.test(json.remark || "")) {
    throw new Error(`Overpass ${new URL(server).host}: ${json.remark}`);
  }

  return elements;
}

/// Asks the first [START_WITH] servers, adds the next one every
/// [HEDGE_AFTER_MS] while none has answered (or at once when one fails),
/// and returns the first answer. The rest are cancelled. Each server's
/// result and time is logged, so the logs show which ones work from
/// Vercel. [stop] ends the lookup early - Photon answered first.
function overpass(query, budgetMs = LOOKUP_BUDGET_MS, stop = null) {
  if (mapBreaker.resting) {
    return Promise.reject(new Error("The map servers not asked: they failed several times in a row"));
  }

  const controller = new AbortController();
  const errors = [];

  return new Promise((resolve, reject) => {
    let stopped = false;

    stop?.addEventListener("abort", () => {
      stopped = true;
      finish(new Error("Stopped: another source answered"));
    });

    let started = 0;
    let running = 0;
    let done = false;
    let hedge = null;

    const finish = (error, elements) => {
      if (done) return;
      done = true;
      clearTimeout(budget);
      clearInterval(hedge);
      controller.abort();

      // Another source answering first is no fault of the map's.
      if (!error) mapBreaker.ok();
      else if (!stopped) mapBreaker.failed();

      error ? reject(error) : resolve(elements);
    };

    const startNext = () => {
      if (done || started >= OVERPASS_SERVERS.length) return;

      const server = OVERPASS_SERVERS[started++];
      const host = new URL(server).host;
      const began = Date.now();
      running++;

      askServer(server, query, controller.signal).then(
        (elements) => {
          if (!done) console.log(`[nearby] ${host} answered in ${Date.now() - began} ms`);
          finish(null, elements);
        },
        (error) => {
          running--;
          if (done) return;

          errors.push(`${host}: ${error.message} after ${Date.now() - began} ms`);

          if (started < OVERPASS_SERVERS.length) {
            startNext();
          } else if (running === 0) {
            finish(new Error(errors.join("; ")));
          }
        }
      );
    };

    const budget = setTimeout(
      () => finish(new Error(`No Overpass server answered in time (${errors.join("; ") || "all slow"})`)),
      budgetMs
    );

    hedge = setInterval(startNext, HEDGE_AFTER_MS);
    for (let i = 0; i < START_WITH; i++) startNext();
  });
}

// ------------------------------------------------------------
// GEOAPIFY (optional, faster)
// ------------------------------------------------------------
//
// The free public map servers are shared by thousands of apps; from
// Vercel only overpass-api.de answers, and when it is busy a food
// lookup fails. Geoapify serves the same OpenStreetMap places from its
// own servers in well under a second. Its free plan (3,000 credits a
// day, no card) is plenty, because every area is stored for a week.
// Set GEOAPIFY_API_KEY in Vercel to use it; without the key nothing
// changes.

const GEOAPIFY_CATEGORIES = {
  food: "catering.restaurant,catering.cafe,catering.fast_food,catering.food_court",
  stays: "accommodation.hotel,accommodation.guest_house,accommodation.hostel,accommodation.motel",
  emergency: "healthcare.hospital,healthcare.clinic_or_praxis,healthcare.pharmacy,service.police,service.fire_station",
  fuel: "service.vehicle.fuel",
  repair: "service.vehicle.repair",
  // Free rest stops: petrol pumps (its other kinds can't say what's free).
  rest: "service.vehicle.fuel",
};

const GEOAPIFY_KINDS = [
  ["catering.restaurant", "Restaurant"],
  ["catering.cafe", "Café"],
  ["catering.fast_food", "Quick bites"],
  ["catering.food_court", "Food court"],
  ["accommodation.hotel", "Hotel"],
  ["accommodation.guest_house", "Guest house"],
  ["accommodation.hostel", "Hostel"],
  ["accommodation.motel", "Motel"],
  ["healthcare.hospital", "Hospital"],
  ["healthcare.clinic_or_praxis", "Clinic"],
  ["healthcare.pharmacy", "Pharmacy"],
  ["service.police", "Police"],
  ["service.fire_station", "Fire station"],
  ["service.vehicle.fuel", "Petrol pump"],
  ["service.vehicle.repair", "Mechanic"],
];

/// Geoapify's answer -> Nearby's places, nearest first.
function shapeGeoapify(json, lat, lng) {
  const byName = new Map();

  for (const f of json?.features || []) {
    const p = f.properties || {};
    const raw = p.datasource?.raw || {};
    const name = String(p.name || raw["name:en"] || raw.name || "").trim();

    if (name.length < 3 || GENERIC_NAMES.has(name.toLowerCase())) continue;

    const pLat = Number(p.lat ?? f.geometry?.coordinates?.[1]);
    const pLng = Number(p.lon ?? f.geometry?.coordinates?.[0]);

    if (!Number.isFinite(pLat) || !Number.isFinite(pLng)) continue;

    const categories = p.categories || [];
    const kind = (GEOAPIFY_KINDS.find(([c]) => categories.includes(c)) || [null, "Place"])[1];

    const place = {
      id: raw.osm_type && raw.osm_id
        ? `${{ n: "node", w: "way", r: "relation" }[raw.osm_type] || raw.osm_type}/${raw.osm_id}`
        : `geoapify/${p.place_id}`,
      name,
      kind,
      lat: pLat,
      lng: pLng,
      distanceM: metresBetween(lat, lng, pLat, pLng),
      notable: Boolean(raw.wikidata || raw.wikipedia),
      openingHours: p.opening_hours || raw.opening_hours || null,
      phone: p.contact?.phone || raw.phone || raw["contact:phone"] || null,
      website: normalWebsite(p.website || raw.website || raw["contact:website"]),
    };

    const key = name.toLowerCase();
    const existing = byName.get(key);

    if (!existing || place.distanceM < existing.distanceM) byName.set(key, place);
  }

  return [...byName.values()].sort((a, b) => a.distanceM - b.distanceM).slice(0, 60);
}

async function geoapify(category, lat, lng, radius) {
  const key = process.env.GEOAPIFY_API_KEY;

  if (!key || !GEOAPIFY_CATEGORIES[category]) return null;

  const url =
    "https://api.geoapify.com/v2/places" +
    `?categories=${GEOAPIFY_CATEGORIES[category]}` +
    `&filter=circle:${lng},${lat},${radius}` +
    `&bias=proximity:${lng},${lat}` +
    `&limit=80&lang=en&apiKey=${encodeURIComponent(key)}`;

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 6000);
  const began = Date.now();

  try {
    const response = await fetch(url, { signal: controller.signal });

    if (!response.ok) throw new Error(`Geoapify ${response.status}`);

    const places = shapeGeoapify(await response.json(), lat, lng);
    console.log(`[nearby] geoapify ${category}: ${places.length} places in ${Date.now() - began} ms`);

    return places;
  } finally {
    clearTimeout(timer);
  }
}

// ------------------------------------------------------------
// PHOTON (free, quick)
// ------------------------------------------------------------
//
// Photon (photon.komoot.io, run by komoot) searches the same
// OpenStreetMap places as the map servers, with no key and no account,
// and answers in about a second. The public map servers are shared by
// thousands of apps: from Vercel they often take 15 seconds or say "too
// busy", and Around Gulbarga showed "The map service is slow right now"
// on every tab (Lokesh, 24 Oct 2026).
//
// So Photon is asked when the map servers haven't answered in
// photon.afterMs (at once when they have all failed), and whichever
// answers first is shown. Photon has no phone numbers, websites or
// opening hours, so a list from it is "lite" and kept six hours, not a
// week: then the map is asked again for the fuller one.
//
// It also finds places inside a city by name, for "Where to meet" in
// Plan a day out (/api/places/search below).

// Settings in one object so the tests can point them elsewhere.
const photon = {
  url: "https://photon.komoot.io",
  afterMs: 3000,
  timeoutMs: 6000,
};

// What each list asks Photon for: the same kinds as the map query.
const PHOTON_TAGS = {
  food: ["amenity:restaurant", "amenity:cafe", "amenity:fast_food", "amenity:food_court"],
  stays: ["tourism:hotel", "tourism:guest_house", "tourism:hostel", "tourism:resort", "tourism:motel"],
  emergency: ["amenity:hospital", "amenity:clinic", "amenity:police", "amenity:pharmacy", "amenity:fire_station"],
  town: TOWN_TAGS.map(([k, v]) => `${k}:${v}`),
  temples: ["amenity:place_of_worship"],
  fuel: ["amenity:fuel"],
  repair: ["shop:motorcycle_repair", "shop:motorcycle", "shop:car_repair", "shop:tyres", "craft:mechanic"],
  // Free rest stops; places of worship for the gurudwaras among them
  // (freeRestStops keeps only those). Photon can't say a toilet is free.
  rest: ["highway:rest_area", "amenity:fuel", "amenity:place_of_worship", "amenity:drinking_water"],
};

const OSM_TYPES = { N: "node", W: "way", R: "relation" };

async function photonGet(path) {
  if (photonBreaker.resting) throw new Error("Photon not asked: it failed several times in a row");

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), photon.timeoutMs);

  try {
    const response = await fetch(photon.url + path, {
      headers: { "User-Agent": USER_AGENT },
      signal: controller.signal,
    });

    if (!response.ok) {
      if (response.status === 429 || response.status >= 500) photonBreaker.failed();
      throw new Error(`Photon ${response.status}`);
    }

    const json = await response.json();

    photonBreaker.ok();
    return json;
  } catch (error) {
    // No answer in time, or no connection.
    if (error.name === "AbortError" || error instanceof TypeError) photonBreaker.failed();
    throw error;
  } finally {
    clearTimeout(timer);
  }
}

// Places of worship that aren't temples, by name: Photon doesn't say
// which religion a place is, and "Temple visit" shouldn't offer a mosque.
const NOT_A_TEMPLE =
  /\b(masjid|masjeed|musjid|mosque|jamia|jama|eidgah|idgah|edgah|madrasa|madarsa|madrasah|imambara|ashoor|ashur|ashurkhana|dargah|darga|durgah|church|chapel|cathedral|basilica|parish|convent|kingdom hall|fellowship|ministries|tabernacle|prayer hall|kabristan|qabristan|graveyard|cemetery)\b/i;

const TEMPLE_KINDS = new Set(["Temple", "Jain temple", "Gurudwara", "Buddhist site"]);

/// What a place of worship is, from its name, when the map doesn't say.
function worshipKind(name) {
  if (/\b(masjid|masjeed|musjid|mosque|jamia|jama|eidgah|idgah|edgah)\b/i.test(name)) return "Mosque";
  if (/\b(dargah|darga|durgah)\b/i.test(name)) return "Dargah";
  if (/\b(church|chapel|cathedral|basilica|parish)\b/i.test(name)) return "Church";
  if (NOT_A_TEMPLE.test(name)) return "Place of worship";
  if (/\b(gurudwara|gurdwara|gurudwar)\b/i.test(name)) return "Gurudwara";
  if (/\b(jain|basadi|derasar|jinalaya)\b/i.test(name)) return "Jain temple";
  if (/\b(buddha|buddhist|vihar|vihara|stupa|monastery|gompa)\b/i.test(name)) return "Buddhist site";

  return "Temple";
}

/// Photon's places -> Nearby's, nearest first. For "temples", only the
/// temples (a mosque or a church is left out).
function shapePhoton(features, lat, lng, { category = null, limit = 60 } = {}) {
  const byName = new Map();

  for (const f of features || []) {
    const p = f.properties || {};
    const name = String(p.name || "").trim();
    const [pLng, pLat] = f.geometry?.coordinates || [];

    if (name.length < 3 || GENERIC_NAMES.has(name.toLowerCase())) continue;
    if (typeof pLat !== "number" || typeof pLng !== "number" || !p.osm_id) continue;

    const worship = p.osm_key === "amenity" && p.osm_value === "place_of_worship";
    const kind = worship ? worshipKind(name) : kindOf({ [p.osm_key]: p.osm_value });

    if (category === "temples" && !TEMPLE_KINDS.has(kind)) continue;

    const place = {
      id: `${OSM_TYPES[p.osm_type] || "node"}/${p.osm_id}`,
      name,
      kind,
      lat: pLat,
      lng: pLng,
      distanceM: metresBetween(lat, lng, pLat, pLng),
      notable: false,
      wikidata: null,
      openingHours: null,
      phone: null,
      website: null,
      whatsapp: null,
    };

    const key = name.toLowerCase();
    const existing = byName.get(key);

    if (!existing || place.distanceM < existing.distanceM) byName.set(key, place);
  }

  return [...byName.values()].sort((a, b) => a.distanceM - b.distanceM).slice(0, limit);
}

/// The nearest places of [category]'s kinds within [radius] metres, from
/// Photon - at most 50, the most it gives at once.
async function photonNearby(category, lat, lng, radius) {
  const params = new URLSearchParams({
    lat: lat.toFixed(5),
    lon: lng.toFixed(5),
    radius: String(Math.max(1, Math.round(radius / 1000))),
    limit: "50",
    lang: "en",
  });

  for (const tag of PHOTON_TAGS[category]) params.append("osm_tag", tag);

  const began = Date.now();
  const json = await photonGet(`/reverse?${params}`);
  const places = shapePhoton(json.features, lat, lng, { category });

  console.log(`[nearby] photon ${category}: ${places.length} places in ${Date.now() - began} ms`);

  return places;
}

// Fun when the map servers are too busy - it used to fall back to
// Wikidata's few big parks, and the go-karting for Plan a day out was
// gone (Lokesh, 24 Oct 2026): Photon's nearest places of Fun's kinds, and,
// since a go-kart track is filed as a race track or a sports centre, which
// Photon can't tell from any other, the places whose names say what they
// are ("Pitstop - Go Karting"). A whole word, so Karthik Nagar is no
// go-kart track.
const PHOTON_FUN_TAGS = [
  "tourism:theme_park", "tourism:zoo", "tourism:aquarium", "leisure:water_park",
  "leisure:amusement_arcade", "leisure:bowling_alley", "leisure:trampoline_park",
  "leisure:ice_rink", "leisure:escape_game", "leisure:miniature_golf", "amenity:boat_rental",
];

const FUN_BY_NAME = [
  ["karting", /\bkarting\b|\bgo[\s-]?karts?\b/i, "Go-karting"],
  ["go kart", /\bkarting\b|\bgo[\s-]?karts?\b/i, "Go-karting"],
  ["paintball", /\bpaintball\b/i, "Paintball"],
  ["trampoline", /\btrampoline\b/i, "Trampoline park"],
  ["bowling", /\bbowling\b/i, "Bowling"],
  ["escape room", /\bescape rooms?\b/i, "Escape room"],
  // "Boats to Budha Statue": Hussain Sagar's boat ride, a ferry jetty.
  ["boat", /\bboats?\b|\bboating\b/i, "Boating"],
];

// What a place found by name can't be: a road, an area, a bus stop.
const NOT_A_FUN_PLACE = new Set(["highway", "boundary", "landuse", "place", "railway", "public_transport", "waterway", "route"]);

async function photonFun(lat, lng, radius) {
  const dLat = radius / 111320;
  const dLng = radius / (111320 * Math.cos((lat * Math.PI) / 180));
  const bbox = [lng - dLng, lat - dLat, lng + dLng, lat + dLat].map((v) => v.toFixed(3)).join(",");

  const nearest = async () => {
    const params = new URLSearchParams({
      lat: lat.toFixed(5),
      lon: lng.toFixed(5),
      radius: String(Math.max(1, Math.round(radius / 1000))),
      limit: "50",
      lang: "en",
    });

    for (const tag of PHOTON_FUN_TAGS) params.append("osm_tag", tag);

    return shapePhoton((await photonGet(`/reverse?${params}`)).features, lat, lng, { limit: 100 });
  };

  const named = async ([word, pattern, kind]) => {
    const params = new URLSearchParams({ q: word, lat: lat.toFixed(3), lon: lng.toFixed(3), limit: "20", lang: "en", bbox });
    const features = ((await photonGet(`/api/?${params}`)).features || []).filter(
      (f) => !NOT_A_FUN_PLACE.has(f.properties?.osm_key) && pattern.test(String(f.properties?.name || ""))
    );

    return shapePhoton(features, lat, lng, { limit: 20 }).map((p) => ({ ...p, kind }));
  };

  const began = Date.now();
  const lists = await Promise.allSettled([nearest(), ...FUN_BY_NAME.map(named)]);

  if (lists.every((l) => l.status === "rejected")) throw lists[0].reason;

  // The same place found twice: the first answer's kind stays.
  const byName = new Map();

  for (const list of lists) {
    if (list.status !== "fulfilled") continue;

    for (const p of list.value) {
      if (!byName.has(p.name.toLowerCase())) byName.set(p.name.toLowerCase(), p);
    }
  }

  const places = [...byName.values()].sort((a, b) => a.distanceM - b.distanceM).slice(0, 100);
  console.log(`[nearby] photon fun: ${places.length} places in ${Date.now() - began} ms`);

  return places;
}

// Lists where the nearest place comes first, famous or not.
const NEAREST_FIRST = new Set(["stays"]);

/// The map servers' list, or Photon's if it answers first: Photon is
/// asked once the map servers have been quiet for photon.afterMs, or at
/// once when they've all failed. { places, from: "map" | "photon" }.
function mapOrPhoton(
  category,
  lat,
  lng,
  radius,
  { limit = 60, budgetMs = LOOKUP_BUDGET_MS, photon: withPhoton = true } = {}
) {
  // Photon has lists of this kind, and isn't left out.
  const usePhoton = withPhoton && Boolean(PHOTON_TAGS[category]);

  return new Promise((resolve, reject) => {
    const stop = new AbortController();
    let settled = false;
    let mapError = null;
    let photonError = null;
    let photonEmpty = null;
    let photonAsked = false;

    const done = (error, answer) => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      stop.abort();
      error ? reject(error) : resolve(answer);
    };

    // Both have failed, or Photon has no list of this kind.
    const bothFailed = () => {
      if (mapError && (photonError || !usePhoton)) done(mapError);
    };

    const askPhoton = () => {
      if (settled || photonAsked || !usePhoton) return;
      photonAsked = true;

      photonNearby(category, lat, lng, radius).then(
        (places) => {
          // Nothing of this kind near, by Photon's count: the map may
          // know better, so wait for it - unless it has failed too.
          if (places.length || mapError) return done(null, { places, from: "photon" });
          photonEmpty = { places, from: "photon" };
        },
        (error) => {
          console.error("[nearby] photon failed:", error.message);
          photonError = error;
          bothFailed();
        }
      );
    };

    const timer = setTimeout(askPhoton, photon.afterMs);

    overpass(queryFor(category, lat, lng, radius), budgetMs, stop.signal).then(
      (elements) => done(null, {
        places: shape(elements, lat, lng, limit, { nearestFirst: NEAREST_FIRST.has(category) }),
        from: "map",
      }),
      (error) => {
        if (settled) return;
        mapError = error;
        if (photonEmpty) return done(null, photonEmpty);
        askPhoton();
        bothFailed();
      }
    );
  });
}

/// Every temple around, from the map (or Photon), with Wikidata's famous
/// ones marked - or added where the map lacks them - and the famous
/// temples no free map has yet (added-places.js). Famous first, then
/// nearest.
function mergeTemples(fromMap, fromWikidata, famous) {
  const places = [...fromMap];

  // "Sri Venkateswara Temple" and "Venkateswara Swamy Temple" are the
  // same place: the first word that isn't a title of respect decides.
  const firstWord = (name) =>
    name.toLowerCase().split(/\s+/).find((w) => !/^(sri|shri|shree|sree|sre|the)$/.test(w)) || "";

  for (const w of [...famous, ...fromWikidata]) {
    const qid = w.id.startsWith("wikidata/") ? w.id.slice("wikidata/".length) : null;
    const same = places.find(
      (p) =>
        (qid && p.wikidata === qid) ||
        (metresBetween(p.lat, p.lng, w.lat, w.lng) < 1500 &&
          (p.name.toLowerCase().includes(firstWord(w.name)) ||
            w.name.toLowerCase().includes(firstWord(p.name))))
    );

    if (same) {
      same.notable = true;

      // Wikidata's photo and line about it, for the place's card.
      for (const k of ["description", "image", "imagePage", "wikipedia"]) {
        if (!same[k] && w[k]) same[k] = w[k];
      }
    } else {
      places.push({ ...w, notable: true });
    }
  }

  return places
    .sort((a, b) => (a.notable !== b.notable ? (a.notable ? -1 : 1) : a.distanceM - b.distanceM))
    .slice(0, 150);
}

// "Where to meet": what a place found by name is, for the line under it.
// Roads, borders and land use aren't places to meet.
const SEARCH_SKIP = new Set(["highway", "boundary", "landuse", "waterway", "power", "barrier", "route", "man_made"]);

function searchKind(key, value, name) {
  if (key === "place") {
    return (
      {
        city: "City", town: "Town", village: "Village", hamlet: "Village",
        suburb: "Area", neighbourhood: "Area", quarter: "Area", locality: "Area",
      }[value] || null
    );
  }

  // Hyderabad's metro stations are named "Ameerpet (Red Line)" or just
  // "Ameerpet": only a name that says so is called a metro or railway
  // station.
  if (
    (key === "railway" && ["station", "halt", "stop"].includes(value)) ||
    (key === "public_transport" && value === "station")
  ) {
    if (/\bmetro\b|\((red|blue|green|purple|yellow|pink|aqua|orange|grey|magenta|violet) line\)/i.test(name)) {
      return "Metro station";
    }

    return /\brailway\b|\bjunction\b|\bjn\.?$/i.test(name) ? "Railway station" : "Station";
  }

  if (key === "railway" || key === "public_transport") return null;

  if (key === "aeroway") return value === "aerodrome" ? "Airport" : null;
  if (key === "amenity" && value === "bus_station") return "Bus station";
  if (key === "amenity" && value === "place_of_worship") return worshipKind(name);
  if (key === "office") return "Office";
  if (SEARCH_SKIP.has(key)) return null;

  const known = kindOf({ [key]: value });
  if (known !== "Place") return known;

  // Anything else by its own word: "shopping_centre" -> "Shopping centre".
  if (!value || value === "yes") return key === "building" ? "Building" : "Place";

  return value[0].toUpperCase() + value.slice(1).replace(/_/g, " ");
}

/// Where a found place is: its area and city ("Ghansi Bazaar, Hyderabad").
function searchArea(p, name) {
  const parts = [];

  for (const part of [p.locality || p.district, p.city || p.county]) {
    const text = String(part || "").trim();

    if (text && text !== name && !parts.includes(text)) parts.push(text);
  }

  return parts.join(", ") || String(p.state || "").trim() || null;
}

/// Photon's search answer -> places near the city, in Photon's order (the
/// best match first, nearer ones ahead).
function shapePhotonSearch(features, lat, lng) {
  const seen = new Set();
  const places = [];

  for (const f of features || []) {
    const p = f.properties || {};
    const name = String(p.name || "").trim();
    const [pLng, pLat] = f.geometry?.coordinates || [];

    if (name.length < 2 || typeof pLat !== "number" || typeof pLng !== "number" || !p.osm_id) continue;

    // Not built yet: "Charminar (u/c)" is a metro station to come.
    if (/\(u\/c\)|under construction/i.test(name)) continue;

    const kind = searchKind(p.osm_key, p.osm_value, name);
    if (!kind) continue;

    const distanceM = metresBetween(lat, lng, pLat, pLng);
    if (distanceM > 60000) continue;

    const key = `${name.toLowerCase()}|${pLat.toFixed(3)}|${pLng.toFixed(3)}`;
    if (seen.has(key)) continue;
    seen.add(key);

    places.push({
      id: `${OSM_TYPES[p.osm_type] || "node"}/${p.osm_id}`,
      name,
      kind,
      area: searchArea(p, name),
      lat: pLat,
      lng: pLng,
      distanceM,
    });
  }

  // A building known only as a building (often someone's house) comes
  // after the places people meet at.
  return [
    ...places.filter((p) => p.kind !== "Building"),
    ...places.filter((p) => p.kind === "Building"),
  ].slice(0, 8);
}

// ------------------------------------------------------------
// HOME'S SEARCH: ANY PLACE IN INDIA, AS A SEARCH ENGINE SHOWS THEM
// ------------------------------------------------------------
//
// Lokesh, 21 Dec 2026: "It should work like chrome showing places".
// Typed on Home, "swarnagiri" offered only Kanakagiri, a town in
// Karnataka once called Suvarnagiri - the app's own list and Wikipedia
// know no more. So Home also asks Photon across all of India
// (scope=india): villages, temples, forts, lakes, waterfalls, stations,
// wherever they are, nearer ones first when the app says roughly where
// the traveller is.
//
// Places to go to come from anywhere in India. A restaurant, a hotel, a
// hospital or a college of that name only from near the traveller, and
// roads, boundaries, homes and anganwadis never: "lepakshi" would
// otherwise list a shop in another state, and "kolanupaka" a childcare
// centre.

/// India's box for Photon (west, south, east, north). It also takes in
/// parts of the countries around, so each place's country is checked too.
const INDIA_BBOX = "68,6,98,37.5";

/// Within this of the traveller, everyday places by name are offered too.
const EVERYDAY_NEAR_M = 30000;

const TRAVEL_TOURISM = {
  attraction: "Attraction", viewpoint: "Viewpoint", museum: "Museum", zoo: "Zoo",
  theme_park: "Amusement park", gallery: "Gallery", aquarium: "Aquarium",
  camp_site: "Campsite", picnic_site: "Picnic spot",
};
const TRAVEL_NATURAL = {
  peak: "Hilltop", hill: "Hill", waterfall: "Waterfall", water: "Lake", beach: "Beach",
  cave_entrance: "Cave", bay: "Bay", cape: "Cape", spring: "Spring", valley: "Valley",
  glacier: "Glacier",
};
const TRAVEL_LEISURE = {
  park: "Park", nature_reserve: "Nature reserve", garden: "Garden", water_park: "Water park",
};
const EVERYDAY = {
  amenity: {
    restaurant: "Restaurant", cafe: "Café", fast_food: "Quick bites", food_court: "Food court",
    hospital: "Hospital", clinic: "Clinic", police: "Police", pharmacy: "Pharmacy",
    fuel: "Petrol pump", college: "College", university: "University", cinema: "Cinema",
    marketplace: "Market",
  },
  tourism: { hotel: "Hotel", guest_house: "Guest house", hostel: "Hostel", resort: "Resort", motel: "Motel" },
  shop: { mall: "Mall", department_store: "Department store" },
  leisure: { stadium: "Stadium", sports_centre: "Sports centre" },
};

/// What a place Photon found is, for Home's search - or null when it is
/// not one to offer. [distanceM] is from the traveller, when known.
function indiaSearchKind(key, value, name, distanceM) {
  if (key === "place") {
    return (
      {
        city: "City", town: "Town", village: "Village", hamlet: "Village",
        suburb: "Area", neighbourhood: "Area", quarter: "Area", locality: "Area",
        island: "Island", islet: "Island",
      }[value] || null
    );
  }

  if (key === "amenity" && value === "place_of_worship") return worshipKind(name);
  if (key === "historic") return kindOf({ historic: value });
  if (key === "tourism" && TRAVEL_TOURISM[value]) return TRAVEL_TOURISM[value];
  if (key === "natural" && TRAVEL_NATURAL[value]) return TRAVEL_NATURAL[value];
  if (key === "waterway" && value === "waterfall") return "Waterfall";
  if (key === "waterway" && value === "dam") return "Dam";
  if (key === "leisure" && TRAVEL_LEISURE[value]) return TRAVEL_LEISURE[value];
  if (key === "boundary" && value === "national_park") return "National park";
  if (key === "boundary" && value === "protected_area") return "Protected area";
  if (key === "aeroway") return value === "aerodrome" ? "Airport" : null;
  if (key === "amenity" && value === "bus_station") return "Bus station";

  if (
    (key === "railway" && ["station", "halt"].includes(value)) ||
    (key === "public_transport" && value === "station")
  ) {
    return searchKind(key, value, name);
  }

  if (distanceM != null && distanceM <= EVERYDAY_NEAR_M) {
    return EVERYDAY[key]?.[value] || null;
  }

  return null;
}

/// Where in India a found place is, without its state ("Ghansi Bazaar,
/// Hyderabad"): the state is a field of its own.
function indiaArea(p, name) {
  const state = String(p.state || "").trim();
  const parts = [];

  for (const part of [p.locality || p.district, p.city || p.county]) {
    const text = String(part || "").trim();

    if (text && text !== name && text !== state && !parts.includes(text)) parts.push(text);
  }

  return parts.join(", ") || null;
}

/// Photon's answer -> places in India to offer on Home, in Photon's
/// order (the best match first; nearer ones ahead when it was told
/// where the traveller is).
function shapeIndiaSearch(features, near) {
  const seen = new Set();
  const places = [];

  for (const f of features || []) {
    const p = f.properties || {};
    const name = String(p.name || "").trim();
    const [pLng, pLat] = f.geometry?.coordinates || [];

    if (name.length < 2 || typeof pLat !== "number" || typeof pLng !== "number" || !p.osm_id) continue;
    if (String(p.countrycode || "").toUpperCase() !== "IN") continue;
    if (/\(u\/c\)|under construction/i.test(name)) continue;

    const distanceM = near ? metresBetween(near.lat, near.lng, pLat, pLng) : null;
    const kind = indiaSearchKind(p.osm_key, p.osm_value, name, distanceM);
    if (!kind) continue;

    // One place mapped twice (a temple as a point and as its outline).
    const key = `${name.toLowerCase()}|${pLat.toFixed(2)}|${pLng.toFixed(2)}`;
    if (seen.has(key)) continue;
    seen.add(key);

    places.push({
      id: `${OSM_TYPES[p.osm_type] || "node"}/${p.osm_id}`,
      name,
      kind,
      area: indiaArea(p, name),
      state: String(p.state || "").trim() || null,
      lat: pLat,
      lng: pLng,
    });
  }

  return places.slice(0, 8);
}

/// Places in India whose names match [q], nearer [near] first when given.
async function photonSearchIndia(q, near) {
  const params = new URLSearchParams({ q, limit: "20", lang: "en", bbox: INDIA_BBOX });

  if (near) {
    params.set("lat", near.lat.toFixed(1));
    params.set("lon", near.lng.toFixed(1));
  }

  return shapeIndiaSearch((await photonGet(`/api/?${params}`)).features, near);
}

// ---- Spellings ------------------------------------------------------------
// Indian names are written in English many ways: Ishtakameshwari,
// Istakameswari, Istakamesvari. Lokesh typed "istakamsherwari" for the
// temple near Srisailam (21 Dec 2026), and the map found nothing.

/// [text] with the spellings that differ between writers made one:
/// sh and s, w and v, th and t (and the other h's), ee and i, oo and u,
/// doubled letters once.
function foldSpelling(text) {
  return String(text || "")
    .toLowerCase()
    .normalize("NFKD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[^a-z]/g, "")
    .replace(/ee/g, "i")
    .replace(/oo/g, "u")
    .replace(/sh/g, "s")
    .replace(/([kgcjtdpb])h/g, "$1")
    .replace(/w/g, "v")
    .replace(/([a-z])\1+/g, "$1");
}

function editDistance(a, b) {
  let row = Array.from({ length: b.length + 1 }, (_, i) => i);

  for (let i = 1; i <= a.length; i++) {
    const next = [i];

    for (let j = 1; j <= b.length; j++) {
      next[j] = Math.min(
        row[j] + 1,
        next[j - 1] + 1,
        row[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1)
      );
    }

    row = next;
  }

  return row[b.length];
}

/// How alike two spellings are once folded: 1 the same, 0 nothing alike.
function spellingLikeness(a, b) {
  const x = foldSpelling(a);
  const y = foldSpelling(b);

  if (!x || !y) return 0;

  return 1 - editDistance(x, y) / Math.max(x.length, y.length);
}

// "istakamsherwari" and "Istakameswari" are 0.86 alike; "Istana" 0.29.
const CLOSE_SPELLING = 0.7;

/// Whether [name] is spelt close to [typed]: what was typed run
/// together, or its longest word, against the whole name, one word of
/// it, or two of its words together.
function spelledClose(typed, name) {
  const typedWords = String(typed || "").split(/\s+/).filter(Boolean);
  const longest = typedWords.reduce((a, b) => (b.length > a.length ? b : a), "");
  const tries = [typedWords.join(""), longest].filter((t) => foldSpelling(t).length >= 4);

  const words = String(name || "").split(/[\s\-,()./]+/).filter(Boolean);
  const parts = [name, ...words, ...words.slice(1).map((w, i) => words[i] + w)];

  return tries.some((t) => parts.some((part) => spellingLikeness(t, part) >= CLOSE_SPELLING));
}

/// What else to ask the map when it finds nothing for [q]: its words
/// run together ("ishta kameswari"), then the start of its longest word.
/// The map completes names from their start, so "istakamsh" finds Sri
/// Istakameswari Devi Temple where "istakamsherwari" finds nothing.
function spellingRetries(q) {
  const typed = String(q || "").toLowerCase().trim();
  const words = typed.split(/\s+/).filter(Boolean);
  const tries = [];

  if (words.length > 1) tries.push(words.join(""));

  const longest = words.reduce((a, b) => (b.length > a.length ? b : a), "");

  if (longest.length >= 6) {
    const cut = Math.min(9, Math.max(5, Math.round(longest.length * 0.6)));
    if (cut < longest.length) tries.push(longest.slice(0, cut));
  }

  return [...new Set(tries)].filter((t) => t !== typed);
}

/// Places whose names match [q], near [lat], [lng] and within about
/// 50 km of it.
async function photonSearch(q, lat, lng) {
  const d = 0.45;
  const params = new URLSearchParams({
    q,
    lat: lat.toFixed(3),
    lon: lng.toFixed(3),
    limit: "15",
    lang: "en",
    bbox: [lng - d, lat - d, lng + d, lat + d].map((v) => v.toFixed(3)).join(","),
  });

  return shapePhotonSearch((await photonGet(`/api/?${params}`)).features, lat, lng);
}

// Typing sends a request per pause: 60 fresh searches a minute per
// address, as for /api/places/suggest.
const SEARCH_WINDOW_MS = 60 * 1000;
const SEARCHES_PER_WINDOW = 60;
const searchLimited = memoryLimiter(SEARCH_WINDOW_MS, SEARCHES_PER_WINDOW);

// A fresh Near you list asks the public map servers - another one every
// two seconds while none answers - and Photon and Wikidata too. One
// address may start 60 in 10 minutes; stored lists never count. Without
// a limit, a script stepping across India could get Batasari's server
// blocked by those free services, and everyone's lists would be empty
// (security review, 24 Oct 2026).
const FRESH_WINDOW_MS = 10 * 60 * 1000;
const FRESH_PER_WINDOW = 60;
const freshLimited = memoryLimiter(FRESH_WINDOW_MS, FRESH_PER_WINDOW);

const SEARCH_TTL_MS = 24 * 60 * 60 * 1000;
const searchCache = new Map();

/// Where a request comes from, roughly: the city Vercel works out from
/// the network address. For a traveller who has location off - so the
/// screen shows places around their city instead of nothing. Only in
/// India; mobile networks can place someone in the wrong city, so the
/// app says it is approximate and offers to turn location on.
function approxLocation(req) {
  const h = req.headers || {};

  if (String(h["x-vercel-ip-country"] || "").toUpperCase() !== "IN") return null;

  const lat = Number(h["x-vercel-ip-latitude"]);
  const lng = Number(h["x-vercel-ip-longitude"]);

  if (!Number.isFinite(lat) || !Number.isFinite(lng)) return null;

  let city = null;

  try {
    city = decodeURIComponent(String(h["x-vercel-ip-city"] || "")) || null;
  } catch {
    city = null;
  }

  return { lat, lng, city };
}

// A Sights answer with at least this many Wikipedia places is complete;
// fewer (a village, a highway) and the map's places are added below.
const ENOUGH_SIGHTS = 8;

function cacheKey(category, lat, lng, radius) {
  return `${category}:${lat.toFixed(2)}:${lng.toFixed(2)}:${radius}`;
}

/// Home's search across India: Batasari's own added places by name
/// first (Swarnagiri Temple is on no free map), then Photon's. [near]
/// is the traveller's rough position (a tenth of a degree), or null.
async function searchIndia(req, res, q, near) {
  const key = `india:${q.toLowerCase()}:${near ? `${near.lat}:${near.lng}` : "-"}`;
  const kept = searchCache.get(key);
  const fresh = kept && Date.now() - kept.at < SEARCH_TTL_MS;
  let places = fresh ? kept.places : null;
  let didYouMean = fresh ? Boolean(kept.didYouMean) : false;
  const added = addedPlacesNamed(q);

  if (!places) {
    if (searchLimited(clientIp(req))) {
      return res.status(429).json({ success: false, message: "Too many searches. Try again in a minute." });
    }

    try {
      places = await photonSearchIndia(q, near);

      // Nothing by that spelling: the places spelt closest to it, said
      // so ("Did you mean").
      if (!places.length && !added.length && foldSpelling(q).length >= 6) {
        for (const retry of spellingRetries(q)) {
          const close = (await photonSearchIndia(retry, near)).filter((p) => spelledClose(q, p.name));

          if (close.length) {
            places = close;
            didYouMean = true;
            break;
          }
        }
      }

      if (searchCache.size >= CACHE_MAX) searchCache.delete(searchCache.keys().next().value);
      searchCache.set(key, { at: Date.now(), places, didYouMean });
    } catch (error) {
      console.error("[places] India search failed:", error.message);

      return res.status(502).json({
        success: false,
        message: "Place search is unavailable right now. Try again shortly.",
      });
    }
  }

  const addedNames = new Set(added.map((p) => p.name.toLowerCase()));

  res.set("Cache-Control", "public, max-age=3600, s-maxage=86400, stale-while-revalidate=604800");

  return res.json({
    success: true,
    places: [...added, ...places.filter((p) => !addedNames.has(p.name.toLowerCase()))].slice(0, 8),
    ...(didYouMean ? { didYouMean: true } : {}),
    attribution: "© OpenStreetMap contributors",
  });
}

function registerNearby(app) {
  const db = makeStore();

  app.get("/api/nearby", async (req, res) => {
    const arrived = Date.now();
    let lat = Number(req.query.lat);
    let lng = Number(req.query.lng);
    const category = String(req.query.category || "sights");

    // Location off: around the city the request comes from.
    const roughly =
      req.query.lat === undefined && req.query.lng === undefined ? approxLocation(req) : null;

    if (roughly) {
      lat = roughly.lat;
      lng = roughly.lng;
    }

    const where = roughly ? { locatedBy: "network", around: roughly.city } : {};

    if (!Number.isFinite(lat) || !Number.isFinite(lng) ||
        Math.abs(lat) > 90 || Math.abs(lng) > 180) {
      return res.status(400).json({
        success: false,
        message: "Turn on location to see places near you.",
      });
    }

    if (!DEFAULT_RADIUS[category]) {
      return res.status(400).json({ success: false, message: "Unknown category." });
    }

    const radius = Math.min(
      category === "fun" ? MAX_FUN_RADIUS : category === "rest" ? MAX_REST_RADIUS : MAX_RADIUS,
      Math.max(500, Number(req.query.radius) || DEFAULT_RADIUS[category])
    );

    // "See all" (more=1): Sights with the small places locals know -
    // always looked up on the map as well as Wikidata, and kept as a
    // list of its own.
    const more = category === "sights" && req.query.more === "1";
    // "sights2": sights stored before gone places were left out (Babri
    // Masjid near Ayodhya) are left to expire unread. "fun3": Fun lists
    // stored before Photon's places came in (24 Oct 2026) - Wikidata's
    // five big parks a whole city shared for six hours, no go-karting -
    // and before boat rides mapped as jetties.
    // "rest2": rest stops stored before they were free-only (13 Dec 2026:
    // hostels and dhabas, no toilets or water). "stays2": stays stored
    // before the nearest ones were always included (20 Dec 2026).
    const listName = more ? "sights2+all" : category === "sights" ? "sights2" : category === "fun" ? "fun3"
      : category === "rest" ? "rest2" : category === "stays" ? "stays2" : category;

    // Rounded to ~1 km so travellers standing near each other share a
    // cached answer instead of each costing the public server a query.
    // Fun reaches 40 km, so its lists are shared across ~10 km: one
    // lookup a week does for a whole city.
    const key =
      category === "fun"
        ? `${listName}:${lat.toFixed(1)}:${lng.toFixed(1)}:${radius}`
        : cacheKey(listName, lat, lng, radius);
    let hit = cache.get(key);

    // Sights stored before Wikipedia photos were added get them once,
    // and are stored again with them.
    const withPhotos = async (body, storeAgain) => {
      if (category !== "sights") return body;

      const { addWikipediaPhotos } = require("./famous-places.js");

      if ((await addWikipediaPhotos(body.places)) && storeAgain) writeStore(db, key, body);

      return body;
    };

    // Every answer on its way out - stored ones too, so a change to these
    // lists shows at once, not when the stored list expires:
    // - places no free source has yet (added-places.js) lead Sights, and
    //   its temples lead Temples; Wikidata's order of the rest stays;
    // - each place's official booking page (official-booking.js), for
    //   "Book tickets" (Lokesh, 24 Oct 2026).
    const finished = (body) => {
      let places = body.places || [];

      if (category === "sights" || category === "temples") {
        const named = new Set(places.map((p) => p.name.toLowerCase()));
        const added = addedPlacesNear(lat, lng, radius, category === "temples" ? { kinds: ["Temple"] } : {})
          .filter((p) => !named.has(p.name.toLowerCase()));

        places = [...added, ...places];
      }

      if (category === "rest") places = freeRestStops(places);

      return { ...body, places: withBooking(places) };
    };

    if (hit && Date.now() - hit.at < CACHE_TTL_MS) {
      return res.json({ success: true, cached: true, ...finished(await withPhotos(hit.body, true)), ...where });
    }

    const stored = await readStore(db, key);

    // A partial or lite list (Photon's: no phones or websites) is kept six
    // hours; a full one a week.
    const shortLived = stored?.body?.partial || stored?.body?.lite;

    if (stored && Date.now() - stored.at < (shortLived ? PARTIAL_TTL_MS : STORE_TTL_MS)) {
      cache.set(key, stored);
      return res.json({ success: true, cached: true, ...finished(await withPhotos(stored.body, true)), ...where });
    }

    hit = hit || stored;

    // A cached area within 3 km is the same neighbourhood: answer from
    // it at once, re-measured from here, rather than make someone wait
    // on a busy public server for a list that would barely differ.
    if (!hit) {
      const close = await nearestStored(db, listName, lat, lng, category === "fun" ? 20000 : 3000);

      if (close) {
        return res.json({ success: true, cached: true, ...finished(await withPhotos(close, false)), ...where });
      }
    }

    // Too many fresh lists asked for from one address: what's kept for
    // here or close by, if anything, and otherwise "try again later".
    if (freshLimited(clientIp(req))) {
      const kept = hit ? hit.body : await nearestStored(db, listName, lat, lng);

      if (kept) {
        return res.json({ success: true, cached: true, stale: true, ...finished(kept), ...where });
      }

      return res.status(429).json({
        success: false,
        message: "Too many new places asked for from your network. Try again in a few minutes.",
      });
    }

    // The lookup itself: Wikidata and the map servers (or Geoapify, or
    // Photon), as each list needs, within [budgetMs]. Returns the list,
    // whether it was cut short ("degraded": the map too busy, or Wikidata
    // too slow) and whether to keep it.
    const lookUp = async (budgetMs, { withPhoton = true } = {}) => {
      const started = Date.now();
      const deadline = started + budgetMs;
      // What's left of the budget for the next wait - never under a second.
      const left = () => Math.max(1000, deadline - Date.now());

      let places = [];
      let usedMap = false;
      let usedGeoapify = false;
      let usedPhoton = false;
      let mapFailed = false;
      let wikidataFailed = false;

      // Required here, not at the top: famous-places.js requires this
      // file, and by the first request both have finished loading.
      const { wikidataSights, wikidataEmergency, wikidataFun, wikidataTemples } = require("./famous-places.js");

      // Fun: Wikidata's big places (parks, zoos - in a second or two) and
      // the map's small ones (go-karting, bowling) asked together. The
      // map is often too busy; then Wikidata's places answer alone, as a
      // partial list that isn't stored, so the next look asks again.
      if (category === "fun") {
        const big = wikidataFun(lat, lng, radius / 1000).catch((error) => {
          console.error("[nearby] wikidata fun failed:", error.message);
          return [];
        });

        let fromMap = [];

        try {
          fromMap = shape(
            await overpass(queryFor("fun", lat, lng, radius), Math.min(FUN_BUDGET_MS, left())),
            lat,
            lng,
            100
          );
          usedMap = true;
        } catch (error) {
          mapFailed = true;
          console.error("[nearby] fun map lookup failed:", error.message);

          // Photon's places then, without their websites - so still a
          // partial list, asked again in six hours.
          fromMap = !withPhoton
            ? []
            : await photonFun(lat, lng, radius).catch((photonError) => {
                console.error("[nearby] photon fun failed:", photonError.message);
                return [];
              });
          usedMap = fromMap.length > 0;
          usedPhoton = usedMap;
        }

        const fromWikidata = await within(big, left(), LATE);

        wikidataFailed = fromWikidata === LATE;
        places = mergeFun(fromMap, wikidataFailed ? [] : fromWikidata);

        if (!places.length && mapFailed) throw new Error("No fun places answered");
      }

      if (category === "sights") {
        const found = await within(
          wikidataSights(lat, lng, radius / 1000).catch((error) => {
            console.error("[nearby] wikidata sights failed:", error.message);
            return [];
          }),
          left(),
          LATE
        );

        wikidataFailed = found === LATE;
        places = wikidataFailed ? [] : found;
      }

      // Temples: every one the map has (or Photon, when the map is too
      // busy), with Wikidata's famous ones and added-places.js on top.
      if (category === "temples") {
        // Wikidata's Jain temples, gurudwaras and plain "temples" come
        // without a kind of their own: their names say which.
        const famous = wikidataTemples(lat, lng, radius / 1000)
          .then((found) =>
            found
              .map((p) => (TEMPLE_KINDS.has(p.kind) ? p : { ...p, kind: worshipKind(p.name) }))
              .filter((p) => TEMPLE_KINDS.has(p.kind))
          )
          .catch((error) => {
            console.error("[nearby] wikidata temples failed:", error.message);
            return null;
          });

        let fromMap = [];

        try {
          const answer = await mapOrPhoton("temples", lat, lng, radius, {
            limit: 150,
            budgetMs: left(),
            photon: withPhoton,
          });

          fromMap = answer.places;
          usedPhoton = answer.from === "photon";
          usedMap = fromMap.length > 0 || !usedPhoton;
        } catch (error) {
          mapFailed = true;
          console.error("[nearby] temples map lookup failed:", error.message);
        }

        const fromWikidata = await within(famous, left(), null);

        places = mergeTemples(fromMap, fromWikidata || [], []);
        wikidataFailed = fromWikidata === null;

        if (!places.length && mapFailed) throw new Error("No temples answered");
      }

      // Hospitals and police from Wikidata come back in a second; the
      // map's fuller list (clinics, pharmacies) is asked for at the same
      // time and added when it answers.
      const emergencyFirst =
        category === "emergency"
          ? wikidataEmergency(lat, lng, radius / 1000).catch((error) => {
              console.error("[nearby] wikidata emergency failed:", error.message);
              return [];
            })
          : null;

      if (
        category !== "fun" &&
        category !== "temples" &&
        (category !== "sights" || more || places.length < ENOUGH_SIGHTS)
      ) {
        try {
          // Geoapify when it is set up and answers; the public map
          // servers otherwise, with Photon when they're slow.
          const quick = await geoapify(category, lat, lng, radius).catch((error) => {
            console.error("[nearby] geoapify failed:", error.message);
            return null;
          });

          usedGeoapify = Boolean(quick && quick.length);

          const limit = more ? 150 : 60;
          let fromMap;

          if (usedGeoapify) {
            fromMap = quick;
          } else if (more) {
            fromMap = shape(await overpass(queryFor(category, lat, lng, radius, { more }), left()), lat, lng, limit);
          } else {
            const answer = await mapOrPhoton(category, lat, lng, radius, {
              limit,
              budgetMs: left(),
              photon: withPhoton,
            });

            fromMap = answer.places;
            usedPhoton = answer.from === "photon";
          }

          const named = new Set(places.map((p) => p.name.toLowerCase()));

          places = [...places, ...fromMap.filter((p) => !named.has(p.name.toLowerCase()))].slice(0, limit);
          // Photon finding nothing (the map having failed) gave no places.
          usedMap = fromMap.length > 0 || !usedPhoton;
        } catch (error) {
          if (emergencyFirst) places = await within(emergencyFirst, left(), []);

          // A few Wikipedia places beat an error.
          if (!places.length) throw error;
          mapFailed = true;
          console.error("[nearby] map lookup failed, answering with Wikidata:", error.message);
        }
      }

      if (emergencyFirst && (usedMap || usedPhoton)) {
        // Both answered: the map's list (or Photon's), plus any Wikidata
        // hospital or police station it lacks, nearest first.
        const fromWikidata = await within(emergencyFirst, left(), LATE);

        if (fromWikidata === LATE) {
          wikidataFailed = true;
        } else {
          const named = new Set(places.map((p) => p.name.toLowerCase()));

          places = [...places, ...fromWikidata.filter((p) => !named.has(p.name.toLowerCase()))]
            .sort((a, b) => a.distanceM - b.distanceM)
            .slice(0, 60);
        }
      }

      // Fun: each place's own website, only if it opens.
      if (category === "fun" || category === "town") await keepWorkingLinks(places);

      console.log(`[nearby] ${category}: ${places.length} places in ${Date.now() - started} ms`);

      const body = {
        category,
        radius,
        places,
        // Photon's list: no phones or websites, so kept six hours.
        ...(usedPhoton ? { lite: true } : {}),
        attribution:
          (!usedMap
            ? "Places: Wikidata"
            : ["sights", "emergency", "fun", "temples"].includes(category)
              ? "Places: Wikidata and © OpenStreetMap contributors"
              : "© OpenStreetMap contributors") + (usedGeoapify ? " · Powered by Geoapify" : ""),
      };

      const degraded = usedPhoton || mapFailed || wikidataFailed;

      // "See all" without the map's small places is only half a list:
      // say so, and keep nothing, so the next look asks the map again.
      if (more && mapFailed) return { body: { ...body, partial: true }, keep: false, degraded };

      // Cut short - Photon's list (no phones or websites), Wikidata's
      // places alone (the map too busy), or the map's without Wikidata's
      // (too slow) - a list is partial: kept six hours (PARTIAL_TTL_MS)
      // rather than a week, and not kept on the phone, while a fuller
      // one is looked up in the background.
      return { body: degraded ? { ...body, partial: true } : body, keep: true, degraded };
    };

    // In memory and in the store, for the next person.
    const keep = (body) => {
      if (cache.size >= CACHE_MAX) {
        cache.delete(cache.keys().next().value);
      }

      cache.set(key, { at: Date.now(), body });
      writeStore(db, key, body);
    };

    // A fresh lookup in the background, replacing [old] unless it is
    // worse: a full list is never swapped for one cut short - the full
    // one is kept another week instead, so a busy map server isn't asked
    // on every look. With a list already there, only the map is asked:
    // Photon's quick list would add nothing, and Photon limits heavy use.
    const refresh = (old) => {
      if (refreshing.has(key)) return Promise.resolve();

      refreshing.add(key);

      return lookUp(Math.max(5000, timing.backgroundByMs - (Date.now() - arrived)), { withPhoton: !old })
        .then((fresh) => {
          const oldWasFull = Boolean(old) && !old.body.partial && !old.body.lite;

          if (fresh.keep && !(fresh.degraded && oldWasFull)) keep(fresh.body);
          else if (old) keep(old.body);
        })
        .catch((error) => {
          console.error(`[nearby] ${category} background lookup failed:`, error.message);

          // The old list is kept as it is for another while, rather than
          // looked up again on every look while the map servers are down.
          if (old) keep(old.body);
        })
        .finally(() => refreshing.delete(key));
    };

    // An old list for here answers at once, and a fresh one is looked up
    // in the background for the next person. Every guide's lists had
    // expired, so each tab waited on the busy public map servers.
    // Places barely change in a week.
    if (hit) {
      background.run(refresh(hit));

      return res.json({ success: true, cached: true, stale: true, ...finished(await withPhotos(hit.body, false)), ...where });
    }

    // An area no one has asked about: the first answer within
    // timing.firstAnswerMs, and if that was cut short, the full lookup
    // in the background.
    try {
      const first = await lookUp(timing.firstAnswerMs);

      if (first.keep) keep(first.body);
      if (first.degraded) background.run(refresh(first.keep ? { body: first.body } : null));

      return res.json({ success: true, cached: false, ...finished(first.body), ...where });
    } catch (error) {
      console.error("[nearby] lookup failed:", error.message);

      // Nothing in time: the full lookup carries on in the background,
      // so a moment later there is a list.
      background.run(refresh(null));

      const near = await nearestStored(db, listName, lat, lng);

      if (near) {
        return res.json({ success: true, cached: true, ...finished(near), ...where });
      }

      return res.status(502).json({
        success: false,
        message: "Nearby places are unavailable right now. Try again shortly.",
      });
    }
  });

  // GET /api/places/search?q=charm&lat=17.4&lng=78.5
  // GET /api/places/search?q=swarnagiri&scope=india[&lat=17.4&lng=78.5]
  //
  // scope=india is Home's search: any place in India by name (see
  // HOME'S SEARCH above), nearer the rough position first when it is
  // sent. The rest of this note is the city search.
  //
  // Places in and around a city whose names match what's typed - a
  // landmark, a mall, a metro station, a temple, an area - for "Where to
  // meet" in Plan a day out, which used to offer other cities (Lokesh,
  // 24 Oct 2026). From Photon, near the city and within about 50 km of
  // it. Answers are the same for everyone, so Vercel's edge keeps them a
  // day and most keystrokes never reach this function or Photon.
  app.get("/api/places/search", async (req, res) => {
    const q = String(req.query.q || "").replace(/\s+/g, " ").trim().slice(0, 60);
    const lat = Number(req.query.lat);
    const lng = Number(req.query.lng);
    const india = req.query.scope === "india";
    const inIndia =
      req.query.lat != null && req.query.lng != null &&
      Number.isFinite(lat) && Number.isFinite(lng) && lat >= 6 && lat <= 37.5 && lng >= 68 && lng <= 98;

    if (q.length < 2) {
      return res.status(400).json({ success: false, message: "Type at least two letters." });
    }

    if (india) return searchIndia(req, res, q, inIndia ? { lat: Math.round(lat * 10) / 10, lng: Math.round(lng * 10) / 10 } : null);

    if (!inIndia) {
      return res.status(400).json({ success: false, message: "Places are searched around a city in India." });
    }

    const key = `${q.toLowerCase()}:${lat.toFixed(1)}:${lng.toFixed(1)}`;
    const kept = searchCache.get(key);
    let places = kept && Date.now() - kept.at < SEARCH_TTL_MS ? kept.places : null;

    if (!places) {
      if (searchLimited(clientIp(req))) {
        return res.status(429).json({ success: false, message: "Too many searches. Try again in a minute." });
      }

      try {
        places = await photonSearch(q, lat, lng);

        if (searchCache.size >= CACHE_MAX) searchCache.delete(searchCache.keys().next().value);
        searchCache.set(key, { at: Date.now(), places });
      } catch (error) {
        console.error("[places] search failed:", error.message);

        return res.status(502).json({
          success: false,
          message: "Place search is unavailable right now. Try again shortly.",
        });
      }
    }

    // Places no free map has yet (added-places.js) are found by name too:
    // "swarnagiri" found only Swarnagiri Colony in Ghatkesar.
    const typed = q.toLowerCase();
    const famous = addedPlacesNear(lat, lng, 60000)
      .filter((t) => t.name.toLowerCase().includes(typed) && !places.some((p) => p.name === t.name))
      .map((t) => ({ id: t.id, name: t.name, kind: t.kind, area: t.town, lat: t.lat, lng: t.lng, distanceM: t.distanceM }));

    res.set("Cache-Control", "public, max-age=3600, s-maxage=86400, stale-while-revalidate=604800");

    return res.json({
      success: true,
      places: [...famous, ...places].slice(0, 8),
      attribution: "© OpenStreetMap contributors",
    });
  });
}

module.exports = {
  registerNearby,
  DEFAULT_RADIUS,
  cacheKey,
  makeStore,
  readStore,
  writeStore,
  metresBetween,
  approxLocation,
  USER_AGENT,
  normalWebsite,
  linkWorks,
  clientIp,
  whatsappOf,
  overpass,
  _shape: shape,
  _shapeIndiaSearch: shapeIndiaSearch,
  _spelledClose: spelledClose,
  _spellingRetries: spellingRetries,
  _foldSpelling: foldSpelling,
  _indiaSearchKind: indiaSearchKind,
  _restPriceOf: restPriceOf,
  _freeRestStops: freeRestStops,
  _restOffersOf: restOffersOf,
  _isRestStop: isRestStop,
  _shapeGeoapify: shapeGeoapify,
  _queryFor: queryFor,
  _whatsappOf: whatsappOf,
  _keepWorkingLinks: keepWorkingLinks,
  _linkCheck: linkCheck,
  _checkableUrl: checkableUrl,
  _isPublicAddress: isPublicAddress,
  _publicLookup: publicLookup,
  _freshPerWindow: FRESH_PER_WINDOW,
  _mergeFun: mergeFun,
  _overpass: overpass,
  _servers: OVERPASS_SERVERS,
  _photon: photon,
  _shapePhoton: shapePhoton,
  _shapePhotonSearch: shapePhotonSearch,
  _worshipKind: worshipKind,
  _mapOrPhoton: mapOrPhoton,
  _timing: timing,
  _background: background,
  _cache: cache,
  _breakers: { photon: photonBreaker, map: mapBreaker },
  _mergeTemples: mergeTemples,
  _photonFun: photonFun,
};
