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

const { createClient } = require("@supabase/supabase-js");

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
};

const MAX_RADIUS = 30000;
const MAX_FUN_RADIUS = 40000;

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
      ");out center tags 120;";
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
    stays: [
      `nwr["tourism"~"^(hotel|guest_house|hostel|resort|motel)$"]["name"]${around};`,
    ],
    emergency: [
      `nwr["amenity"~"^(hospital|clinic|police|pharmacy|fire_station)$"]["name"]${around};`,
    ],
  };

  // 80 places are plenty for a list; asking for fewer is what keeps a
  // busy city centre's food query quick.
  return `[out:json][timeout:12];(${(parts[category] || parts.sights).join("")});out center tags 80;`;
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
    // "See all": the small places.
    picnic_site: "Picnic spot", garden: "Garden", water: "Lake",
    temple: "Temple", wayside_shrine: "Shrine", tomb: "Tomb",
    city_gate: "Old gate", building: "Heritage building",
  };

  const key = t.tourism || t.historic || t.natural || t.leisure || t.amenity || t.shop;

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

async function linkWorks(url) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), LINK_TIMEOUT_MS);

  try {
    const response = await fetch(url, {
      method: "GET",
      redirect: "follow",
      signal: controller.signal,
      headers: { "User-Agent": USER_AGENT, Accept: "text/html,*/*" },
    });

    // The status is all that matters; don't download the page.
    try {
      await response.body?.cancel();
    } catch {
      // Already closed.
    }

    return response.status < 400 || [401, 403, 405, 429].includes(response.status);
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

function shape(elements, lat, lng, limit = 60) {
  const byName = new Map();

  for (const el of elements || []) {
    const tags = el.tags || {};
    const name = (tags["name:en"] || tags.name || "").trim();

    if (name.length < 3 || GENERIC_NAMES.has(name.toLowerCase())) continue;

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
      website: tags.website || tags["contact:website"] || null,
      whatsapp: whatsappOf(tags),
    };

    // The same place is often mapped twice - a node and the building
    // around it. Keep whichever is closer.
    const key = name.toLowerCase();
    const existing = byName.get(key);

    if (!existing || place.distanceM < existing.distanceM) {
      byName.set(key, place);
    }
  }

  // Notable first, then nearest: the fort people travel for belongs
  // above the café that happens to be a hundred metres closer.
  return [...byName.values()]
    .sort((a, b) =>
      a.notable !== b.notable ? (a.notable ? -1 : 1) : a.distanceM - b.distanceM
    )
    .slice(0, limit);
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
/// Vercel.
function overpass(query, budgetMs = LOOKUP_BUDGET_MS) {
  const controller = new AbortController();
  const errors = [];

  return new Promise((resolve, reject) => {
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
      website: p.website || raw.website || raw["contact:website"] || null,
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

function registerNearby(app) {
  const db = makeStore();

  app.get("/api/nearby", async (req, res) => {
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
      category === "fun" ? MAX_FUN_RADIUS : MAX_RADIUS,
      Math.max(500, Number(req.query.radius) || DEFAULT_RADIUS[category])
    );

    // "See all" (more=1): Sights with the small places locals know -
    // always looked up on the map as well as Wikidata, and kept as a
    // list of its own.
    const more = category === "sights" && req.query.more === "1";
    // "sights2": sights stored before gone places were left out (Babri
    // Masjid near Ayodhya) are left to expire unread.
    const listName = more ? "sights2+all" : category === "sights" ? "sights2" : category === "fun" ? "fun1" : category;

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

    if (hit && Date.now() - hit.at < CACHE_TTL_MS) {
      return res.json({ success: true, cached: true, ...(await withPhotos(hit.body, true)), ...where });
    }

    const stored = await readStore(db, key);

    if (stored && Date.now() - stored.at < (stored.body?.partial ? PARTIAL_TTL_MS : STORE_TTL_MS)) {
      cache.set(key, stored);
      return res.json({ success: true, cached: true, ...(await withPhotos(stored.body, true)), ...where });
    }

    hit = hit || stored;

    // A cached area within 3 km is the same neighbourhood: answer from
    // it at once, re-measured from here, rather than make someone wait
    // on a busy public server for a list that would barely differ.
    if (!hit) {
      const close = await nearestStored(db, listName, lat, lng, category === "fun" ? 20000 : 3000);

      if (close) {
        return res.json({ success: true, cached: true, ...(await withPhotos(close, false)), ...where });
      }
    }

    try {
      const started = Date.now();
      let places = [];
      let usedMap = false;
      let usedGeoapify = false;
      let mapFailed = false;

      // Required here, not at the top: famous-places.js requires this
      // file, and by the first request both have finished loading.
      const { wikidataSights, wikidataEmergency, wikidataFun } = require("./famous-places.js");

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
          fromMap = shape(await overpass(queryFor("fun", lat, lng, radius), FUN_BUDGET_MS), lat, lng, 100);
          usedMap = true;
        } catch (error) {
          mapFailed = true;
          console.error("[nearby] fun map lookup failed:", error.message);
        }

        places = mergeFun(fromMap, await big);

        if (!places.length && mapFailed) throw new Error("No fun places answered");
      }

      if (category === "sights") {
        places = await wikidataSights(lat, lng, radius / 1000).catch((error) => {
          console.error("[nearby] wikidata sights failed:", error.message);
          return [];
        });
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

      if (category !== "fun" && (category !== "sights" || more || places.length < ENOUGH_SIGHTS)) {
        try {
          // Geoapify when it is set up and answers; the public map
          // servers otherwise.
          const quick = await geoapify(category, lat, lng, radius).catch((error) => {
            console.error("[nearby] geoapify failed:", error.message);
            return null;
          });

          usedGeoapify = Boolean(quick && quick.length);

          const limit = more ? 150 : 60;
          const fromMap = usedGeoapify
            ? quick
            : shape(await overpass(queryFor(category, lat, lng, radius, { more })), lat, lng, limit);
          const named = new Set(places.map((p) => p.name.toLowerCase()));

          places = [...places, ...fromMap.filter((p) => !named.has(p.name.toLowerCase()))].slice(0, limit);
          usedMap = true;
        } catch (error) {
          if (emergencyFirst) places = await emergencyFirst;

          // A few Wikipedia places beat an error.
          if (!places.length) throw error;
          mapFailed = true;
          console.error("[nearby] map lookup failed, answering with Wikidata:", error.message);
        }
      }

      if (emergencyFirst && usedMap) {
        // Both answered: the map's list, plus any Wikidata hospital or
        // police station it lacks, nearest first.
        const fromWikidata = await emergencyFirst;
        const named = new Set(places.map((p) => p.name.toLowerCase()));

        places = [...places, ...fromWikidata.filter((p) => !named.has(p.name.toLowerCase()))]
          .sort((a, b) => a.distanceM - b.distanceM)
          .slice(0, 60);
      }

      // Fun: each place's own website, only if it opens.
      if (category === "fun" || category === "town") await keepWorkingLinks(places);

      console.log(`[nearby] ${category}: ${places.length} places in ${Date.now() - started} ms`);

      const body = {
        category,
        radius,
        places,
        attribution:
          (!usedMap
            ? "Places: Wikidata"
            : category === "sights" || category === "emergency" || category === "fun"
              ? "Places: Wikidata and © OpenStreetMap contributors"
              : "© OpenStreetMap contributors") + (usedGeoapify ? " · Powered by Geoapify" : ""),
      };

      // "See all" without the map's small places is only half a list:
      // say so, and keep nothing, so the next look asks the map again.
      if (more && mapFailed) {
        return res.json({ success: true, cached: false, partial: true, ...body, ...where });
      }

      // Fun with only Wikidata's big places: shown, and kept six hours
      // (PARTIAL_TTL_MS), so the next person isn't kept waiting on a busy
      // map server; then the map is asked again.
      if (category === "fun" && mapFailed) {
        const partial = { ...body, partial: true };

        cache.set(key, { at: Date.now(), body: partial });
        writeStore(db, key, partial);

        return res.json({ success: true, cached: false, ...partial, ...where });
      }

      if (cache.size >= CACHE_MAX) {
        cache.delete(cache.keys().next().value);
      }

      cache.set(key, { at: Date.now(), body });
      writeStore(db, key, body);

      return res.json({ success: true, cached: false, ...body, ...where });
    } catch (error) {
      console.error("[nearby] lookup failed:", error.message);

      // A stale answer beats none for someone standing somewhere
      // unfamiliar looking for a hospital.
      if (hit) {
        return res.json({ success: true, cached: true, stale: true, ...hit.body, ...where });
      }

      const near = await nearestStored(db, listName, lat, lng);

      if (near) {
        return res.json({ success: true, cached: true, ...near, ...where });
      }

      return res.status(502).json({
        success: false,
        message: "Nearby places are unavailable right now. Try again shortly.",
      });
    }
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
  whatsappOf,
  overpass,
  _shape: shape,
  _shapeGeoapify: shapeGeoapify,
  _queryFor: queryFor,
  _whatsappOf: whatsappOf,
  _keepWorkingLinks: keepWorkingLinks,
  _mergeFun: mergeFun,
  _overpass: overpass,
  _servers: OVERPASS_SERVERS,
};
