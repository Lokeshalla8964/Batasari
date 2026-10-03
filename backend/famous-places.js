// ============================================================
// FAMOUS PLACES NEAR YOU - ANYWHERE IN INDIA
// ============================================================
//
// GET /api/places/famous?lat=19.076&lng=72.8777
//
// The best-known sights within a day trip of where the traveller is:
// Gateway of India and Elephanta Caves in Mumbai, Marina Beach and the
// Shore Temple in Chennai, Charminar in Hyderabad. Home showed the same
// twelve Telangana and Andhra places to everyone, "nearest first, from
// Hyderabad", whether they lived there or not.
//
// HOW A PLACE IS CHOSEN
// ---------------------
// Wikidata (the database behind Wikipedia) knows where things are, what
// they are, and how many Wikipedia editions write about them. That
// count - its "sitelinks" - is a fair measure of how famous a place is:
// the Taj Mahal has well over a hundred, a neighbourhood shrine none.
//
//   1. Everything within RADIUS_KM that has an English Wikipedia
//      article and at least MIN_SITELINKS editions.
//   2. Of those, only sights: forts, temples, mosques, churches,
//      beaches, waterfalls, museums, parks, lakes, hills, monuments, or
//      a UNESCO World Heritage Site of any kind. Towns, rivers, schools,
//      stations and offices are left out.
//   3. Ranked by fame, less a little for every kilometre, so the city's
//      own landmarks lead and a famous place 80 km out still makes the
//      list.
//
// Distances are measured from the traveller's exact position on every
// request; only the list of places is cached.
//
// ATTRIBUTION
// -----------
// Place data is Wikidata (CC0). Photos are from Wikimedia Commons, each
// under its own licence: the app shows "Photo: Wikimedia Commons" and
// links to the photo's page, which names the author and licence.

const {
  makeStore,
  readStore,
  writeStore,
  metresBetween,
  USER_AGENT,
} = require("./nearby.js");

const SPARQL_URL = "https://query.wikidata.org/sparql";

const RADIUS_KM = 120;
const MIN_SITELINKS = 5;
const RESULTS = 20;

// Stored per area this many places, so a traveller at the edge of an
// area still gets a full, re-ranked list.
const STORED_PLACES = 80;

// Each kilometre costs this much of a place's fame score (log of its
// Wikipedia editions). At 1/30, a place 30 km away needs about 2.7
// times the editions of one next door to rank level with it - so from
// Lonavala, Karla Caves (8 km) comes before Elephanta (55 km).
const KM_PENALTY = 1 / 30;

// A World Heritage Site is worth the trip.
const HERITAGE_BONUS = 0.5;

// Areas are about 11 km across; places do not move, so a list holds for
// two weeks.
const STORE_TTL_MS = 14 * 24 * 60 * 60 * 1000;
const MEMORY_TTL_MS = 6 * 60 * 60 * 1000;

const LOOKUP_TIMEOUT_MS = 22000;

// India and its islands, with a margin. Batasari is an Indian travel
// app, and the bound keeps the endpoint from being used to map the
// world through Wikidata on our account.
const INDIA = { minLat: 6, maxLat: 37.6, minLng: 68, maxLng: 97.5 };

// What a place is, most specific first: the first class a place belongs
// to names it ("Cave", not "Heritage site", for Elephanta). World
// Heritage status is reported separately.
const KINDS = [
  ["Q842402", "Temple"],
  ["Q32815", "Mosque"],
  ["Q16970", "Church"],
  ["Q1785071", "Fort"],
  ["Q23413", "Fort"],
  ["Q16560", "Palace"],
  ["Q34038", "Waterfall"],
  ["Q40080", "Beach"],
  ["Q35509", "Cave"],
  ["Q46169", "National park"],
  ["Q43501", "Zoo"],
  ["Q194195", "Amusement park"],
  ["Q33506", "Museum"],
  ["Q23397", "Lake"],
  ["Q8502", "Hilltop"],
  ["Q54050", "Hilltop"],
  ["Q12280", "Bridge"],
  ["Q12518", "Tower"],
  ["Q1107656", "Garden"],
  ["Q22698", "Park"],
  ["Q473972", "Nature reserve"],
  ["Q839954", "Heritage site"],
  ["Q4989906", "Monument"],
  ["Q24398318", "Place of worship"],
  ["Q570116", "Attraction"],
];

const WORLD_HERITAGE = "Q9259";

function sparqlFor(lat, lng) {
  const classes = KINDS.map(([q]) => `wd:${q}`).join(", ");

  // The optimizer is switched off so the query runs in the order
  // written: the places near the point first, then their checks. Left
  // to itself it may start from "every temple in the world".
  return `
SELECT ?item ?itemLabel ?desc ?coord ?links ?image ?article ?class WHERE {
  hint:Query hint:optimizer "None" .
  SERVICE wikibase:around {
    ?item wdt:P625 ?coord .
    bd:serviceParam wikibase:center "Point(${lng} ${lat})"^^geo:wktLiteral .
    bd:serviceParam wikibase:radius "${RADIUS_KM}" .
  }
  ?item wikibase:sitelinks ?links .
  FILTER(?links >= ${MIN_SITELINKS})
  ?article schema:about ?item ;
           schema:isPartOf <https://en.wikipedia.org/> .
  {
    ?item wdt:P31/wdt:P279* ?class .
    FILTER(?class IN (${classes}))
  } UNION {
    ?item wdt:P1435 wd:${WORLD_HERITAGE} .
    BIND(wd:${WORLD_HERITAGE} AS ?class)
  }
  OPTIONAL { ?item wdt:P18 ?image . }
  OPTIONAL { ?item schema:description ?desc . FILTER(LANG(?desc) = "en") }
  SERVICE wikibase:label { bd:serviceParam wikibase:language "en" . }
}`;
}

const lastSegment = (uri) => String(uri || "").split("/").pop();

/// "Point(72.83 18.92)" -> { lat: 18.92, lng: 72.83 }
function parsePoint(wkt) {
  const m = /Point\(\s*(-?[\d.]+)\s+(-?[\d.]+)\s*\)/i.exec(String(wkt || ""));

  return m ? { lat: Number(m[2]), lng: Number(m[1]) } : null;
}

/// A Commons file URL from Wikidata, as a 640-pixel-wide picture and the
/// file's own page (author and licence).
function commonsPhoto(uri) {
  if (!uri) return { image: null, imagePage: null };

  const file = lastSegment(uri);

  return {
    image: `https://commons.wikimedia.org/wiki/Special:FilePath/${file}?width=640`,
    imagePage: `https://commons.wikimedia.org/wiki/File:${file}`,
  };
}

/// SPARQL rows -> one entry per place. A place comes back once per
/// class it matches and per photo it has.
function shapeRows(bindings) {
  const byId = new Map();
  const rank = new Map(KINDS.map(([q], i) => [q, i]));

  for (const row of bindings || []) {
    const id = lastSegment(row.item?.value);
    const point = parsePoint(row.coord?.value);

    if (!id || !point) continue;

    let place = byId.get(id);

    if (!place) {
      const name = row.itemLabel?.value || "";

      // No English label: the label service hands back the bare ID.
      if (!name || name === id) continue;

      place = {
        id,
        name,
        description: row.desc?.value || null,
        lat: point.lat,
        lng: point.lng,
        fame: Number(row.links?.value) || 0,
        wikipedia: row.article?.value || null,
        ...commonsPhoto(row.image?.value),
        classes: new Set(),
      };

      byId.set(id, place);
    }

    if (!place.image && row.image?.value) {
      Object.assign(place, commonsPhoto(row.image.value));
    }

    const cls = lastSegment(row.class?.value);
    if (cls) place.classes.add(cls);
  }

  const seenNames = new Set();
  const places = [];

  // Better known first, so a name clash keeps the famous one and the
  // stored list keeps the places worth keeping.
  const byFame = [...byId.values()].sort((a, b) => b.fame - a.fame);

  for (const p of byFame) {
    // Two Wikidata entries with one name are nearly always the same
    // place recorded twice; keep the better known.
    const key = p.name.toLowerCase();
    if (seenNames.has(key)) continue;

    const kinds = [...p.classes]
      .filter((c) => rank.has(c))
      .sort((a, b) => rank.get(a) - rank.get(b));

    const { classes, ...rest } = p;

    places.push({
      ...rest,
      kind: kinds.length ? KINDS[rank.get(kinds[0])][1] : "Attraction",
      worldHeritage: classes.has(WORLD_HERITAGE),
    });

    seenNames.add(key);
  }

  return places;
}

/// Distances from [lat, lng], ranked by fame less distance.
function rankFrom(places, lat, lng, limit = RESULTS) {
  return places
    .map((p) => {
      const km = metresBetween(lat, lng, p.lat, p.lng) / 1000;
      const score =
        Math.log(1 + p.fame) - km * KM_PENALTY + (p.worldHeritage ? HERITAGE_BONUS : 0);

      return {
        ...p,
        distanceKm: km < 10 ? Math.round(km * 10) / 10 : Math.round(km),
        score: Math.round(score * 1000) / 1000,
      };
    })
    .filter((p) => p.distanceKm <= RADIUS_KM)
    .sort((a, b) => b.score - a.score)
    .slice(0, limit);
}

async function wikidata(lat, lng) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), LOOKUP_TIMEOUT_MS);

  try {
    const response = await fetch(SPARQL_URL, {
      method: "POST",
      headers: {
        "User-Agent": USER_AGENT,
        Accept: "application/sparql-results+json",
        "Content-Type": "application/x-www-form-urlencoded",
      },
      body: "query=" + encodeURIComponent(sparqlFor(lat, lng)),
      signal: controller.signal,
    });

    if (!response.ok) {
      throw new Error(`Wikidata ${response.status}`);
    }

    const json = await response.json();

    return shapeRows(json.results?.bindings).slice(0, STORED_PLACES);
  } finally {
    clearTimeout(timer);
  }
}

const areaKey = (lat, lng) => `famous:${lat.toFixed(1)}:${lng.toFixed(1)}`;

/// The closest stored area within [maxKm], for when Wikidata is down.
async function nearestStoredArea(db, lat, lng, maxKm = 40) {
  if (!db) return null;

  try {
    const { data } = await db
      .from("nearby_cache")
      .select("key, body")
      .like("key", "famous:%");

    let best = null;

    for (const row of data || []) {
      const [, la, ln] = row.key.split(":");
      const km = metresBetween(lat, lng, Number(la), Number(ln)) / 1000;

      if (km <= maxKm && (!best || km < best.km)) best = { km, body: row.body };
    }

    return best ? best.body : null;
  } catch {
    return null;
  }
}

// Fresh lookups per address per hour. Stored areas are free and never
// limited; this only stops one script walking the map through Wikidata.
const LOOKUP_WINDOW_MS = 60 * 60 * 1000;
const LOOKUPS_PER_WINDOW = 30;
const lookups = new Map();

function lookupLimited(ip) {
  const now = Date.now();
  const hits = (lookups.get(ip) || []).filter((t) => now - t < LOOKUP_WINDOW_MS);

  hits.push(now);
  lookups.set(ip, hits);

  if (lookups.size > 5000) {
    for (const [key, times] of lookups) {
      if (!times.some((t) => now - t < LOOKUP_WINDOW_MS)) lookups.delete(key);
    }
  }

  return hits.length > LOOKUPS_PER_WINDOW;
}

const memory = new Map();
const MEMORY_MAX = 300;

function registerFamousPlaces(app) {
  const db = makeStore();

  app.get("/api/places/famous", async (req, res) => {
    const lat = Number(req.query.lat);
    const lng = Number(req.query.lng);

    if (!Number.isFinite(lat) || !Number.isFinite(lng)) {
      return res.status(400).json({ success: false, message: "lat and lng are required." });
    }

    if (lat < INDIA.minLat || lat > INDIA.maxLat || lng < INDIA.minLng || lng > INDIA.maxLng) {
      return res.status(400).json({
        success: false,
        message: "Famous places are available for places in India.",
      });
    }

    const reply = (places, extra = {}) =>
      res.json({
        success: true,
        places: rankFrom(places, lat, lng),
        radiusKm: RADIUS_KM,
        attribution: "Places: Wikidata. Photos: Wikimedia Commons.",
        ...extra,
      });

    const key = areaKey(lat, lng);
    const inMemory = memory.get(key);

    if (inMemory && Date.now() - inMemory.at < MEMORY_TTL_MS) {
      return reply(inMemory.places, { cached: true });
    }

    const stored = await readStore(db, key);

    if (stored && Date.now() - stored.at < STORE_TTL_MS) {
      memory.set(key, { at: Date.now(), places: stored.body.places || [] });
      return reply(stored.body.places || [], { cached: true });
    }

    const ip =
      String(req.headers["x-forwarded-for"] || "").split(",")[0].trim() ||
      req.socket?.remoteAddress ||
      "unknown";

    const fallback = async () => {
      if (stored) return reply(stored.body.places || [], { cached: true, stale: true });

      const near = await nearestStoredArea(db, lat, lng);
      if (near) return reply(near.places || [], { cached: true, approximate: true });

      return res.status(502).json({
        success: false,
        message: "Famous places are unavailable right now. Try again shortly.",
      });
    };

    if (lookupLimited(ip)) {
      return fallback();
    }

    try {
      const places = await wikidata(lat, lng);

      if (memory.size >= MEMORY_MAX) memory.delete(memory.keys().next().value);
      memory.set(key, { at: Date.now(), places });

      // An empty answer is kept only in memory: it may be a hiccup, and
      // a stored empty list would hide the area for two weeks.
      if (places.length) writeStore(db, key, { places });

      return reply(places, { cached: false });
    } catch (error) {
      console.error("[famous] lookup failed:", error.message);
      return fallback();
    }
  });
}

module.exports = {
  registerFamousPlaces,
  _sparqlFor: sparqlFor,
  _shapeRows: shapeRows,
  _rankFrom: rankFrom,
  _parsePoint: parsePoint,
  _areaKey: areaKey,
};
