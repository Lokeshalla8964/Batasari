// ============================================================
// FAMOUS PLACES - NEAR YOU, OR IN ANY PLACE YOU SEARCH
// ============================================================
//
// GET /api/places/famous?lat=19.076&lng=72.8777
//     The best-known sights within a day trip of the traveller:
//     Gateway of India and Elephanta Caves in Mumbai, Marina Beach and
//     the Shore Temple in Chennai, Charminar in Hyderabad.
//
// GET /api/places/suggest?q=raj
//     Places in India whose names start with what the traveller has
//     typed (Rajasthan, Rajkot, Rajahmundry...), to scroll and pick.
//
// GET /api/places/famous?id=Q1437[&lat=..&lng=..]
//     The best-known sights in the place they picked - a city, a state,
//     a hill station, a landmark. With lat/lng, each sight also says how
//     far it is from the traveller. ?q=Goa does the same for typed text,
//     taking the best match.
//
// Home showed the same twelve Telangana and Andhra places to everyone,
// "nearest first, from Hyderabad", whether they lived there or not.
//
// HOW A PLACE IS CHOSEN
// ---------------------
// Wikidata (the database behind Wikipedia) knows where things are, what
// they are, and how many Wikipedia editions write about them. That
// count - its "sitelinks" - is a fair measure of how famous a place is:
// the Taj Mahal has well over a hundred, a neighbourhood shrine none.
//
//   1. Everything within the radius that has an English Wikipedia
//      article and enough editions (MIN_SITELINKS).
//   2. Of those, only sights: forts, temples, mosques, churches,
//      beaches, waterfalls, museums, parks, lakes, hills, monuments, or
//      a UNESCO World Heritage Site of any kind. Towns, rivers, schools,
//      stations and offices are left out.
//   3. Ranked by fame, less a little for every kilometre from the
//      centre, so the place's own landmarks lead and famous places
//      further out still make the list.
//
// A search ("Ooty", "Rajasthan", "Charminar") is looked up on Wikidata
// too, kept to places in India. Its size sets the radius: about 40 km
// for a town or a landmark, up to 250 km for a state.
//
// Distances are measured on every request; only lists are cached.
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
  approxLocation,
  USER_AGENT,
  normalWebsite,
  linkWorks,
  whatsappOf,
  overpass,
} = require("./nearby.js");
const { bookingFor } = require("./official-booking.js");
const { directCommonsPhoto } = require("./commons-photo.js");

const SPARQL_URL = "https://query.wikidata.org/sparql";

// Around the traveller: a day trip.
const NEAR_RADIUS_KM = 120;

// Around a searched place: its own size, within these bounds.
const SEARCH_MIN_KM = 50;
const SEARCH_MAX_KM = 250;

const RESULTS = 20;

// Stored per area this many places, so a traveller anywhere in the
// area still gets a full list after re-ranking from where they are.
const STORED_PLACES = 80;

// Fame score lost per kilometre from the centre, as a share of the
// radius. Near you (120 km) that is 1/30 per km: a place 30 km away
// needs about 2.7 times the Wikipedia editions of one next door to rank
// level with it - so from Lonavala, Karla Caves (8 km) comes before
// Elephanta (55 km). A searched place is the destination itself, so
// distance from its centre counts for less.
const NEAR_PENALTY_SHARE = 4;
const SEARCH_PENALTY_SHARE = 1.5;

// Around one sight picked from Home's search (a temple, a fort): the
// traveller is going to that spot, so what is close to it comes first.
// 1/12 per km: from Swarnagiri Temple, Bhongir Fort (5 km) and
// Yadagirigutta (15 km) come before Hyderabad's Charminar (42 km),
// which near you would lead. Same circle and stored list as near you.
const PLACE_PENALTY_SHARE = 10;

// A World Heritage Site is worth the trip.
const HERITAGE_BONUS = 0.5;

// No more than this many places from one small area lead the list, so
// one street of churches in Old Goa, or Mumbai's Fort district, cannot
// fill all twenty. The rest follow the spread-out places.
const PER_CLUSTER = 3;
const CLUSTER_KM = 2;

// Nor more than this many of one kind: a list of famous places should
// be a mix, not six mosques (Hyderabad) or six churches (Goa) before a
// single beach. Temples, mosques, churches and other places of worship
// count together.
const PER_KIND = 3;
const PER_WORSHIP = 4;
const WORSHIP = new Set(["Temple", "Mosque", "Church", "Place of worship"]);
const kindGroup = (kind) => (WORSHIP.has(kind) ? "worship" : kind);

// Wikidata files some workplaces under "park" (HITEC City, a technology
// park), and a hospital in an old palace as a palace ("TB and Chest
// Hospital" was among Hyderabad's sights). Their descriptions give them
// away; hospitals belong under Emergency.
const NOT_A_SIGHT = /business district|technology park|\bIT park|software park|special economic zone|industrial (area|estate|park)|office (building|complex)|\bhospital\b/i;

// Lists hold two weeks (places do not move); a search's answer holds
// two months.
const STORE_TTL_MS = 14 * 24 * 60 * 60 * 1000;
const PLACE_TTL_MS = 60 * 24 * 60 * 60 * 1000;
const MEMORY_TTL_MS = 6 * 60 * 60 * 1000;

const LOOKUP_TIMEOUT_MS = 22000;

// India and its islands, with a margin. Batasari is an Indian travel
// app, and the bound keeps the endpoint from being used to map the
// world through Wikidata on our account.
const INDIA = { minLat: 6, maxLat: 37.6, minLng: 68, maxLng: 97.5 };
const INDIA_QID = "Q668";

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
  // Laad Bazaar, Chandni Chowk's markets; Nagarjuna Sagar and Srisailam's
  // dams, sights in their own right.
  ["Q132510", "Market"],
  ["Q12323", "Dam"],
  ["Q839954", "Heritage site"],
  ["Q4989906", "Monument"],
  ["Q24398318", "Place of worship"],
  ["Q570116", "Attraction"],
];

const WORLD_HERITAGE = "Q9259";
const HERITAGE_SITE = "Q839954";

// A place that is gone is no sight: one with an end date (Babri Masjid,
// demolished 1992; Delhi's Natural History museum, burnt down 2016) or
// filed as demolished or destroyed (Bashirbagh Palace). Closed or under
// repair is not gone.
const DEMOLISHED = "Q56556915";
const NOT_GONE = `FILTER NOT EXISTS { ?item wdt:P576 ?ended . }
  FILTER NOT EXISTS { ?item wdt:P5817 wd:${DEMOLISHED} . }`;

// What counts as somewhere to go in a search: human settlements (city,
// town, village, hill station), administrative areas (district,
// state), islands, every kind of sight above, and a city's own places
// people go to: roads and streets (Marine Drive, MG Road, Necklace
// Road - Wikidata files promenades as roads) and shopping centres.
// Highways are roads too; NOT_A_DESTINATION keeps them out.
const ROAD = "Q34442";
const SHOPPING_CENTRE = "Q11315";
const DESTINATION_CLASSES = ["Q486972", "Q56061", "Q23442", ...KINDS.map(([q]) => q), ROAD, SHOPPING_CENTRE]
  .map((q) => `wd:${q}`)
  .join(", ");

/// Fewer, better-known places over a wide area, or a state-sized search
/// would weigh thousands of minor entries.
const minSitelinks = (radiusKm) => (radiusKm > 150 ? 10 : 5);

function sparqlFor(lat, lng, radiusKm = NEAR_RADIUS_KM, minLinks = minSitelinks(radiusKm)) {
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
    bd:serviceParam wikibase:radius "${radiusKm}" .
  }
  ?item wikibase:sitelinks ?links .
  FILTER(?links >= ${minLinks})
  ${NOT_GONE}
  ?article schema:about ?item ;
           schema:isPartOf <https://en.wikipedia.org/> .
  {
    ?item wdt:P31/wdt:P279* ?class .
    FILTER(?class IN (${classes}))
  } UNION {
    ?item wdt:P1435 wd:${WORLD_HERITAGE} .
    BIND(wd:${WORLD_HERITAGE} AS ?class)
  } UNION {
    # Any protected heritage status - a Monument of National Importance
    # and the like. Shaniwar Wada is filed as a "wada", a kind of house,
    # and was missed without this.
    ?item wdt:P1435 ?status .
    FILTER(?status != wd:${WORLD_HERITAGE})
    BIND(wd:${HERITAGE_SITE} AS ?class)
  }
  OPTIONAL { ?item wdt:P18 ?image . }
  OPTIONAL { ?item schema:description ?desc . FILTER(LANG(?desc) = "en") }
  SERVICE wikibase:label { bd:serviceParam wikibase:language "en" . }
}`;
}

/// What a traveller typed, made safe to place inside a query: letters
/// (any script), digits, spaces and . , ' - only, at most 60 characters.
/// Anything else is dropped, so a quote can never end the string early.
function cleanSearch(q) {
  return String(q || "")
    .normalize("NFC")
    .replace(/[^\p{L}\p{M}\p{N} .,'-]/gu, " ")
    .replace(/\s+/g, " ")
    .trim()
    .slice(0, 60)
    .replace(/'/g, "\\'");
}

/// The first Wikidata match for [term] that is somewhere in India, with
/// its area in square metres when known. Wikidata's own search, so
/// "Vizag", "Ooty" and "Bombay" find Visakhapatnam, Udhagamandalam and
/// Mumbai.
function searchSparql(term) {
  return `
SELECT ?item ?itemLabel ?coord ?area ?ordinal WHERE {
  SERVICE wikibase:mwapi {
    bd:serviceParam wikibase:api "EntitySearch" ;
                    wikibase:endpoint "www.wikidata.org" ;
                    mwapi:search '${term}' ;
                    mwapi:language "en" .
    ?item wikibase:apiOutputItem mwapi:item .
    ?ordinal wikibase:apiOrdinal true .
  }
  ?item wdt:P625 ?coord ;
        wdt:P17 wd:${INDIA_QID} .
  OPTIONAL { ?item p:P2046/psn:P2046/wikibase:quantityAmount ?area . }
  SERVICE wikibase:label { bd:serviceParam wikibase:language "en" . }
}
ORDER BY ?ordinal
LIMIT 1`;
}

const WIKIDATA_API = "https://www.wikidata.org/w/api.php";

/// Two type-ahead searches together, for what the traveller has typed:
///
/// - English Wikipedia's title search, ranked by how much each article
///   is read, so "raj" brings Rajasthan, Rajkot and Rajahmundry rather
///   than the hundred people and films called exactly "Raj"; redirects
///   are followed, so "Bombay" and "Vizag" find Mumbai and Visakhapatnam.
/// - Wikidata's own search, for places with no English article under
///   that name.
///
/// Returns Wikidata IDs in that order, with a name and description where
/// the search gave one. Which of them are places in India is decided
/// after (placesAmongSparql).
async function searchEntities(text, signal) {
  const wikipedia = async () => {
    const url =
      "https://en.wikipedia.org/w/api.php?action=query&format=json&formatversion=2" +
      `&generator=prefixsearch&gpssearch=${encodeURIComponent(text)}&gpslimit=50&gpsnamespace=0` +
      "&redirects=1&prop=pageprops|description&ppprop=wikibase_item";

    const response = await fetch(url, { headers: { "User-Agent": USER_AGENT }, signal });
    if (!response.ok) throw new Error(`Wikipedia search ${response.status}`);

    const json = await response.json();

    // A page reached through another title: "swarnagiri" finds Kanakagiri
    // through its old name, Suvarnagiri - said with the place, or it
    // looks like another place was offered (Lokesh, 21 Dec 2026).
    const redirectedFrom = new Map(
      (json.query?.redirects || []).map((r) => [String(r.to || ""), String(r.from || "")])
    );

    return (json.query?.pages || [])
      .sort((a, b) => (a.index ?? 999) - (b.index ?? 999))
      .map((page) => ({
        id: page.pageprops?.wikibase_item,
        name: page.title,
        description: page.description || null,
        alsoCalled: redirectedFrom.get(page.title) || null,
      }));
  };

  const wikidata = async () => {
    const url =
      `${WIKIDATA_API}?action=wbsearchentities&format=json&type=item` +
      `&language=en&uselang=en&limit=50&search=${encodeURIComponent(text)}`;

    const response = await fetch(url, { headers: { "User-Agent": USER_AGENT }, signal });
    if (!response.ok) throw new Error(`Wikidata search ${response.status}`);

    const json = await response.json();

    return (json.search || []).map((e) => ({
      id: e.id,
      name: e.label || e.display?.label?.value || "",
      description: e.description || e.display?.description?.value || null,
      alsoCalled: e.match?.type === "alias" ? e.match.text || null : null,
    }));
  };

  // Either search alone is enough to answer with; both failing is not.
  const results = await Promise.allSettled([wikipedia(), wikidata()]);

  if (results.every((r) => r.status === "rejected")) {
    throw results[0].reason;
  }

  const seen = new Set();

  return results
    .flatMap((r) => (r.status === "fulfilled" ? r.value : []))
    .filter((e) => {
      if (!PLACE_ID.test(e.id || "") || seen.has(e.id)) return false;
      seen.add(e.id);
      return true;
    });
}

/// Which of [ids] are places in India: their position, size and how
/// many Wikipedia editions cover them.
function placesAmongSparql(ids) {
  return `
SELECT ?item ?itemLabel ?itemDescription ?coord ?area ?links WHERE {
  VALUES ?item { ${ids.map((id) => `wd:${id}`).join(" ")} }
  ?item wdt:P625 ?coord ;
        wdt:P17 wd:${INDIA_QID} ;
        wikibase:sitelinks ?links .
  ${NOT_GONE}
  # Somewhere to go: a city, town or village, a district or state, an
  # island, a sight, a street or a mall, or anything with heritage
  # status. Not an event, a port, a power station, a parliament or a
  # hotel.
  FILTER EXISTS {
    { ?item wdt:P31/wdt:P279* ?cls . FILTER(?cls IN (${DESTINATION_CLASSES})) }
    UNION { ?item wdt:P1435 ?status . }
  }
  OPTIONAL { ?item p:P2046/psn:P2046/wikibase:quantityAmount ?area . }
  SERVICE wikibase:label { bd:serviceParam wikibase:language "en" . }
}`;
}

/// One place by its Wikidata ID - the suggestion the traveller picked.
function placeSparql(id) {
  return `
SELECT ?item ?itemLabel ?coord ?area WHERE {
  VALUES ?item { wd:${id} }
  ?item wdt:P625 ?coord ;
        wdt:P17 wd:${INDIA_QID} .
  OPTIONAL { ?item p:P2046/psn:P2046/wikibase:quantityAmount ?area . }
  SERVICE wikibase:label { bd:serviceParam wikibase:language "en" . }
}
LIMIT 1`;
}

const PLACE_ID = /^Q\d{1,10}$/;

const lastSegment = (uri) => String(uri || "").split("/").pop();

/// "Point(72.83 18.92)" -> { lat: 18.92, lng: 72.83 }
function parsePoint(wkt) {
  const m = /Point\(\s*(-?[\d.]+)\s+(-?[\d.]+)\s*\)/i.exec(String(wkt || ""));

  return m ? { lat: Number(m[2]), lng: Number(m[1]) } : null;
}

const inIndia = ({ lat, lng }) =>
  lat >= INDIA.minLat && lat <= INDIA.maxLat && lng >= INDIA.minLng && lng <= INDIA.maxLng;

/// How far around a searched place to look: the radius of a circle its
/// size, and more again, within the bounds above. Places are not
/// circles, and their centre point is often well inland - Goa's sits 30
/// km from its beaches.
function radiusForArea(areaM2) {
  const area = Number(areaM2);

  if (!Number.isFinite(area) || area <= 0) return SEARCH_MIN_KM;

  const km = Math.sqrt(area / 1e6 / Math.PI) * 1.6;

  return Math.min(SEARCH_MAX_KM, Math.max(SEARCH_MIN_KM, Math.round(km / 10) * 10));
}

function shapeSearch(bindings) {
  const row = (bindings || [])[0];
  const point = parsePoint(row?.coord?.value);

  if (!row || !point || !inIndia(point)) return null;

  const id = lastSegment(row.item?.value);
  const name = row.itemLabel?.value || "";

  return {
    id,
    name: name && name !== id ? name : null,
    lat: point.lat,
    lng: point.lng,
    radiusKm: radiusForArea(row.area?.value),
  };
}

// Things with a position that nobody travels to see.
const NOT_A_DESTINATION = /railway station|metro station|bus (station|stand|depot)|airport|air (force )?station|naval|military|army|constituency|school|college|university|hospital|company|headquarters|power (station|plant)|highway|expressway/i;

const SUGGESTIONS = 10;

/// Search matches and their place rows -> up to [SUGGESTIONS] places
/// in India to pick from, best known first ("raj": Rajasthan, Rajkot,
/// Rajahmundry...), each with what it is ("city in Gujarat, India").
/// Stations, airports, schools and other non-destinations are left out.
function shapeSuggestions(matches, bindings) {
  const rows = new Map();

  for (const row of bindings || []) {
    const id = lastSegment(row.item?.value);
    const point = parsePoint(row.coord?.value);

    if (id && point && inIndia(point) && !rows.has(id)) {
      rows.set(id, {
        point,
        area: row.area?.value,
        fame: Number(row.links?.value) || 0,
        label: row.itemLabel?.value,
        description: row.itemDescription?.value,
      });
    }
  }

  const seen = new Set();
  const out = [];

  (matches || []).forEach((m, order) => {
    const row = rows.get(m.id);
    if (!row) return;

    // Wikidata's own name and description where it has them: the same
    // wording for every place, whichever search found it.
    const name = row.label && row.label !== m.id ? row.label : m.name;
    const description = row.description || m.description || null;

    if (!name || name === m.id) return;
    if (NOT_A_DESTINATION.test(description || "")) return;

    // The same name and description twice is one place filed twice.
    const twin = `${name}|${description}`.toLowerCase();
    if (seen.has(twin)) return;
    seen.add(twin);

    // Found by another of its names: that name goes with it.
    const other = String(m.alsoCalled || "").trim();
    const alsoCalled = other && !name.toLowerCase().includes(other.toLowerCase()) ? other : null;

    out.push({
      id: m.id,
      name,
      description,
      ...(alsoCalled ? { alsoCalled } : {}),
      lat: row.point.lat,
      lng: row.point.lng,
      radiusKm: radiusForArea(row.area),
      fame: row.fame,
      order,
    });
  });

  return out
    .sort((a, b) => b.fame - a.fame || a.order - b.order)
    .slice(0, SUGGESTIONS)
    .map(({ fame, order, ...place }) => place);
}

// The app waits 12 seconds for suggestions. The name searches take
// under a second and the place check one or two, but Wikidata has slow
// moments: past these limits the answer is an error the app can retry
// on the next letter, never a list that arrives after it gave up.
const SUGGEST_SEARCH_MS = 3000;
const SUGGEST_PLACES_MS = 8000;

/// Places in India whose names start with [text].
async function findSuggestions(text) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), SUGGEST_SEARCH_MS);

  try {
    const matches = await searchEntities(text, controller.signal);
    if (!matches.length) return [];

    const bindings = await sparql(
      placesAmongSparql(matches.map((m) => m.id)),
      SUGGEST_PLACES_MS
    );

    return shapeSuggestions(matches, bindings);
  } finally {
    clearTimeout(timer);
  }
}

/// A Commons file URL from Wikidata, as a direct 500-pixel-wide picture
/// (commons-photo.js: the Special:FilePath redirect can't be read by the
/// web app) and the file's own page (author and licence).
function commonsPhoto(uri) {
  if (!uri) return { image: null, imagePage: null };

  const file = lastSegment(uri);

  return {
    image: directCommonsPhoto(`https://commons.wikimedia.org/wiki/Special:FilePath/${file}`),
    imagePage: `https://commons.wikimedia.org/wiki/File:${file}`,
  };
}

// ------------------------------------------------------------
// PHOTOS FROM WIKIPEDIA, WHERE WIKIDATA HAS NONE
// ------------------------------------------------------------
//
// About one sight in ten has no photo on Wikidata - in smaller places
// one in three (Pochera Falls, Kolleru Lake) - yet most of those have a
// photo at the top of their Wikipedia article. Wikipedia hands those
// over for fifty articles in one request, and only free ones: a film
// poster or a logo used under fair use is never returned.

const WIKIPEDIA_API = "https://en.wikipedia.org/w/api.php";
const WIKIPEDIA_PHOTO_TIMEOUT_MS = 4000;

/// The English Wikipedia title in an article URL, or null.
function wikipediaTitle(url) {
  const match = /^https:\/\/en\.wikipedia\.org\/wiki\/(.+)$/.exec(String(url || ""));
  if (!match) return null;

  try {
    return decodeURIComponent(match[1]).replace(/_/g, " ");
  } catch {
    return null;
  }
}

/// Gives each place in [places] that has no photo its Wikipedia
/// article's lead photo, where there is one. Every place asked about is
/// marked (photoChecked), so a stored list is asked about only once.
/// True when anything changed - the caller then stores the list again.
async function addWikipediaPhotos(places) {
  const wanting = (places || []).filter(
    (p) => !p.image && !p.photoChecked && wikipediaTitle(p.wikipedia)
  );

  let changed = false;

  for (let i = 0; i < wanting.length; i += 50) {
    const batch = wanting.slice(i, i + 50);
    const titles = batch.map((p) => wikipediaTitle(p.wikipedia));

    const url =
      `${WIKIPEDIA_API}?action=query&format=json&formatversion=2&redirects=1` +
      "&prop=pageimages&piprop=thumbnail|name&pithumbsize=640" +
      `&titles=${encodeURIComponent(titles.join("|"))}`;

    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), WIKIPEDIA_PHOTO_TIMEOUT_MS);

    try {
      const response = await fetch(url, {
        headers: { "User-Agent": USER_AGENT },
        signal: controller.signal,
      });

      if (!response.ok) throw new Error(`Wikipedia ${response.status}`);

      const query = (await response.json()).query || {};
      const normalized = new Map((query.normalized || []).map((n) => [n.from, n.to]));
      const redirected = new Map((query.redirects || []).map((r) => [r.from, r.to]));
      const pages = new Map((query.pages || []).map((page) => [page.title, page]));

      batch.forEach((place, j) => {
        let title = normalized.get(titles[j]) || titles[j];
        title = redirected.get(title) || title;

        const page = pages.get(title);

        place.photoChecked = true;
        changed = true;

        if (page?.thumbnail?.source && page.pageimage) {
          place.image = page.thumbnail.source;
          place.imagePage = `https://en.wikipedia.org/wiki/File:${encodeURIComponent(page.pageimage)}`;
        }
      });
    } catch (error) {
      // Not marked: the next request asks again.
      console.error("[famous] Wikipedia photos failed:", error.message);
    } finally {
      clearTimeout(timer);
    }
  }

  return changed;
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
    // place recorded twice.
    const key = p.name.toLowerCase();
    if (seenNames.has(key)) continue;

    const kinds = [...p.classes]
      .filter((c) => rank.has(c))
      .sort((a, b) => rank.get(a) - rank.get(b));

    const { classes, ...rest } = p;

    const worldHeritage = classes.has(WORLD_HERITAGE);
    let kind = kinds.length ? KINDS[rank.get(kinds[0])][1] : "Attraction";

    // CSMT is a railway station: "World Heritage Site" says more than
    // "Attraction".
    if (kind === "Attraction" && worldHeritage) kind = "World Heritage Site";

    places.push({ ...rest, kind, worldHeritage });

    seenNames.add(key);
  }

  return places;
}

const roundKm = (km) => (km < 10 ? Math.round(km * 10) / 10 : Math.round(km));

/// Best first, but before the list moves on: at most [PER_CLUSTER]
/// places within [CLUSTER_KM] of one another, and at most [PER_KIND] of
/// one kind ([PER_WORSHIP] places of worship). The held-back places
/// come after, best first.
function spread(ranked, limit) {
  const first = [];
  const held = [];
  const kinds = new Map();

  for (const p of ranked) {
    const close = first.filter(
      (q) => metresBetween(p.lat, p.lng, q.lat, q.lng) <= CLUSTER_KM * 1000
    ).length;

    const group = kindGroup(p.kind);
    const sameKind = kinds.get(group) || 0;
    const kindCap = group === "worship" ? PER_WORSHIP : PER_KIND;

    if (close < PER_CLUSTER && sameKind < kindCap) {
      first.push(p);
      kinds.set(group, sameKind + 1);
    } else {
      held.push(p);
    }
  }

  return [...first, ...held].slice(0, limit);
}

/// Places ranked by fame less distance from [lat, lng], within
/// [radiusKm]. With [you], each also says how far it is from there.
function rankFrom(places, lat, lng, options = {}) {
  const {
    radiusKm = NEAR_RADIUS_KM,
    penaltyShare = NEAR_PENALTY_SHARE,
    limit = RESULTS,
    you = null,
  } = options;

  const perKm = penaltyShare / radiusKm;

  const ranked = places
    .filter((p) => !NOT_A_SIGHT.test(p.description || ""))
    .map((p) => {
      const km = metresBetween(lat, lng, p.lat, p.lng) / 1000;
      const score =
        Math.log(1 + p.fame) - km * perKm + (p.worldHeritage ? HERITAGE_BONUS : 0);

      return {
        ...p,
        // Lists stored before this rule still say "Attraction".
        kind: p.kind === "Attraction" && p.worldHeritage ? "World Heritage Site" : p.kind,
        distanceKm: roundKm(km),
        ...(you ? { fromYouKm: roundKm(metresBetween(you.lat, you.lng, p.lat, p.lng) / 1000) } : {}),
        score: Math.round(score * 1000) / 1000,
      };
    })
    .filter((p) => p.distanceKm <= radiusKm)
    .sort((a, b) => b.score - a.score);

  return spread(ranked, limit);
}

async function sparql(query, timeoutMs = LOOKUP_TIMEOUT_MS) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);

  try {
    const response = await fetch(SPARQL_URL, {
      method: "POST",
      headers: {
        "User-Agent": USER_AGENT,
        Accept: "application/sparql-results+json",
        "Content-Type": "application/x-www-form-urlencoded",
      },
      body: "query=" + encodeURIComponent(query),
      signal: controller.signal,
    });

    if (!response.ok) {
      throw new Error(`Wikidata ${response.status}`);
    }

    const json = await response.json();

    return json.results?.bindings || [];
  } finally {
    clearTimeout(timer);
  }
}

/// Nearby's Sights tab: places with a Wikipedia article within
/// [radiusKm], the close and the well known first, in Nearby's shape.
/// Wikidata answers in a second or two; the map servers Nearby used for
/// sights took up to twenty. Lesser-known places count here (two
/// Wikipedia editions), since they are around the corner.
async function wikidataSights(lat, lng, radiusKm) {
  const places = shapeRows(await sparql(sparqlFor(lat, lng, radiusKm, 2), 9000));

  const sights = rankFrom(places, lat, lng, { radiusKm, penaltyShare: 4, limit: 60 }).map((p) => ({
    id: `wikidata/${p.id}`,
    name: p.name,
    kind: p.kind,
    lat: p.lat,
    lng: p.lng,
    distanceM: metresBetween(lat, lng, p.lat, p.lng),
    notable: true,
    openingHours: null,
    phone: null,
    website: null,
    description: p.description,
    image: p.image,
    imagePage: p.imagePage,
    wikipedia: p.wikipedia,
  }));

  await addWikipediaPhotos(sights);

  return sights;
}

/// Nearby's Emergency tab, the fast part: hospitals and police stations
/// Wikidata knows of within [radiusKm], nearest first, with a phone
/// number where it has one. The map adds clinics, pharmacies and the
/// rest when its servers answer; this way the big hospitals show at
/// once even when they do not.
function emergencySparql(lat, lng, radiusKm) {
  return `
SELECT ?item ?itemLabel ?coord ?type ?phone WHERE {
  hint:Query hint:optimizer "None" .
  SERVICE wikibase:around {
    ?item wdt:P625 ?coord .
    bd:serviceParam wikibase:center "Point(${lng} ${lat})"^^geo:wktLiteral .
    bd:serviceParam wikibase:radius "${radiusKm}" .
  }
  ?item wdt:P31/wdt:P279* ?type .
  FILTER(?type IN (wd:Q16917, wd:Q861951))
  OPTIONAL { ?item wdt:P1329 ?phone . }
  SERVICE wikibase:label { bd:serviceParam wikibase:language "en" . }
}`;
}

// Fun (Near you > Fun): the big places - amusement, theme and water
// parks, zoos and aquariums - from Wikidata, with their official
// websites. It answers in a second or two, where the busy public map
// servers can take a minute for the same area (19 Oct 2026: 43 s for
// Hyderabad); the map adds the small places (go-karting, bowling) when
// it answers in time.
const FUN_CLASSES = {
  Q194195: "Amusement park",
  Q2416723: "Amusement park",
  Q740326: "Water park",
  Q43501: "Zoo",
  Q2281788: "Aquarium",
};

function funSparql(lat, lng, radiusKm) {
  return `
SELECT ?item ?itemLabel ?coord ?class ?site WHERE {
  SERVICE wikibase:around {
    ?item wdt:P625 ?coord .
    bd:serviceParam wikibase:center "Point(${lng} ${lat})"^^geo:wktLiteral .
    bd:serviceParam wikibase:radius "${radiusKm}" .
  }
  VALUES ?class { ${Object.keys(FUN_CLASSES).map((q) => `wd:${q}`).join(" ")} }
  ?item wdt:P31 ?class .
  OPTIONAL { ?item wdt:P856 ?site . }
  ${NOT_GONE}
  SERVICE wikibase:label { bd:serviceParam wikibase:language "en" . }
}`;
}

async function wikidataFun(lat, lng, radiusKm) {
  const bindings = await sparql(funSparql(lat, lng, radiusKm), 8000);
  const byId = new Map();

  for (const row of bindings) {
    const id = lastSegment(row.item?.value);
    const point = parsePoint(row.coord?.value);
    const name = row.itemLabel?.value || "";

    if (!id || !point || !name || name === id) continue;

    const existing = byId.get(id);

    // One row per website: keep the first that has one.
    if (existing) {
      if (!existing.website && row.site?.value) existing.website = row.site.value;
      continue;
    }

    byId.set(id, {
      id: `wikidata/${id}`,
      name,
      kind: FUN_CLASSES[lastSegment(row.class?.value)] || "Amusement park",
      lat: point.lat,
      lng: point.lng,
      distanceM: metresBetween(lat, lng, point.lat, point.lng),
      notable: true,
      openingHours: null,
      phone: null,
      website: row.site?.value || null,
      whatsapp: null,
    });
  }

  return [...byId.values()].sort((a, b) => a.distanceM - b.distanceM).slice(0, 40);
}

// Nearby's Temples list (Lokesh, 24 Oct 2026: "some of the temples are
// missing"): every temple around with any Wikipedia article - Telugu or
// Hindi too - not just the few that Sights mixes in with forts and lakes.
// Hindu, Jain and Buddhist temples, gurudwaras, temples of any kind, and
// religious buildings - Birla Mandir and Peddamma temple are filed only
// as that. Mosques, churches and dargahs are religious buildings too
// (Charminar came in as a temple), so their classes are asked for as
// well, and anything that is one is left out. Leaving them out inside
// the query instead took Hyderabad past the time limit.
const TEMPLE_CLASSES = [
  "Q842402", // Hindu temple
  "Q2613100", // Jain temple
  "Q337986", // gurdwara
  "Q5393308", // Buddhist temple
  "Q44539", // temple
  "Q24398318", // religious building
];
const NOT_TEMPLE_CLASSES = [
  "Q32815", // mosque
  "Q16970", // church building
  "Q2639699", // dargah
];
const TEMPLE_KIND_OF = { Q2613100: "Jain temple", Q337986: "Gurudwara", Q5393308: "Buddhist site" };

function templeSparql(lat, lng, radiusKm) {
  return `
SELECT ?item ?itemLabel ?desc ?coord ?links ?image ?article ?class WHERE {
  hint:Query hint:optimizer "None" .
  SERVICE wikibase:around {
    ?item wdt:P625 ?coord .
    bd:serviceParam wikibase:center "Point(${lng} ${lat})"^^geo:wktLiteral .
    bd:serviceParam wikibase:radius "${radiusKm}" .
  }
  ?item wikibase:sitelinks ?links .
  FILTER(?links >= 1)
  ${NOT_GONE}
  ?item wdt:P31/wdt:P279* ?class .
  FILTER(?class IN (${[...TEMPLE_CLASSES, ...NOT_TEMPLE_CLASSES].map((q) => `wd:${q}`).join(", ")}))
  OPTIONAL {
    ?article schema:about ?item ;
             schema:isPartOf <https://en.wikipedia.org/> .
  }
  OPTIONAL { ?item wdt:P18 ?image . }
  OPTIONAL { ?item schema:description ?desc . FILTER(LANG(?desc) = "en") }
  SERVICE wikibase:label { bd:serviceParam wikibase:language "en" . }
}`;
}

/// Temples within [radiusKm], in Nearby's shape, the better known first.
/// A Jain temple, gurudwara or Buddhist temple says so; the rest are
/// named by nearby.js.
async function wikidataTemples(lat, lng, radiusKm) {
  const rows = await sparql(templeSparql(lat, lng, radiusKm), 9000);
  const notTemple = new Set();
  const kindOf = new Map();

  for (const row of rows) {
    const id = lastSegment(row.item?.value);
    const cls = lastSegment(row.class?.value);

    if (NOT_TEMPLE_CLASSES.includes(cls)) notTemple.add(id);
    if (TEMPLE_KIND_OF[cls]) kindOf.set(id, TEMPLE_KIND_OF[cls]);
  }

  const temples = shapeRows(rows.filter((row) => !notTemple.has(lastSegment(row.item?.value))));

  return temples.map((p) => ({
    id: `wikidata/${p.id}`,
    name: p.name,
    kind: kindOf.get(p.id) || p.kind,
    lat: p.lat,
    lng: p.lng,
    distanceM: metresBetween(lat, lng, p.lat, p.lng),
    notable: true,
    openingHours: null,
    phone: null,
    website: null,
    description: p.description,
    image: p.image,
    imagePage: p.imagePage,
    wikipedia: p.wikipedia,
  }));
}

async function wikidataEmergency(lat, lng, radiusKm) {
  const bindings = await sparql(emergencySparql(lat, lng, radiusKm), 9000);
  const byId = new Map();

  for (const row of bindings) {
    const id = lastSegment(row.item?.value);
    const point = parsePoint(row.coord?.value);
    const name = row.itemLabel?.value || "";

    if (!id || !point || !name || name === id || byId.has(id)) continue;

    byId.set(id, {
      id: `wikidata/${id}`,
      name,
      kind: lastSegment(row.type?.value) === "Q861951" ? "Police" : "Hospital",
      lat: point.lat,
      lng: point.lng,
      distanceM: metresBetween(lat, lng, point.lat, point.lng),
      notable: true,
      openingHours: null,
      phone: row.phone?.value || null,
      website: null,
    });
  }

  return [...byId.values()].sort((a, b) => a.distanceM - b.distanceM).slice(0, 40);
}

// "famous2": lists stored before gone places were left out (Babri
// Masjid in Ayodhya's) and markets and dams came in are left to expire
// unread.
const AREA_PREFIX = "famous2";
const areaKey = (lat, lng, radiusKm = NEAR_RADIUS_KM) =>
  `${AREA_PREFIX}:${lat.toFixed(1)}:${lng.toFixed(1)}:${radiusKm}`;

// Around a picked place, a list of its own, kept by closeness (below).
// Its own prefix, so the fallback that borrows a stored list near you
// (nearestStoredArea) never takes one of these.
const PLACE_AREA_PREFIX = "famous2p";
const placeAreaKey = (lat, lng, radiusKm = NEAR_RADIUS_KM) =>
  `${PLACE_AREA_PREFIX}:${lat.toFixed(1)}:${lng.toFixed(1)}:${radiusKm}`;

/// The [STORED_PLACES] worth keeping around a picked place: fame less
/// distance, as it is ranked. Kept by fame alone, the list around
/// Bhongir was all Hyderabad's, and Bhongir Fort (5 km away, 5
/// Wikipedia editions) fell out of it.
function keptAroundPlace(places, lat, lng) {
  const perKm = PLACE_PENALTY_SHARE / NEAR_RADIUS_KM;
  const score = (p) => Math.log(1 + p.fame) - (metresBetween(lat, lng, p.lat, p.lng) / 1000) * perKm;

  return places
    .map((p) => ({ p, s: score(p) }))
    .sort((a, b) => b.s - a.s)
    .slice(0, STORED_PLACES)
    .map(({ p }) => p);
}

// "v2": searches stored before the radius rule changed (Goa at 40 km)
// are left to expire unread.
const searchKey = (term) => `place:v2:${term.toLowerCase()}`;
const placeKey = (id) => `place:id:${id}`;

/// The closest stored list for the same radius within [maxKm], for when
/// Wikidata is down.
async function nearestStoredArea(db, lat, lng, radiusKm, maxKm = 40) {
  if (!db) return null;

  try {
    // Keys only, then the one closest list: see nearestStored in
    // nearby.js.
    const { data } = await db
      .from("nearby_cache")
      .select("key")
      .like("key", `${AREA_PREFIX}:%`);

    let best = null;

    for (const row of data || []) {
      const [, la, ln, r] = row.key.split(":");
      if (Number(r) !== radiusKm) continue;

      const km = metresBetween(lat, lng, Number(la), Number(ln)) / 1000;

      if (km <= maxKm && (!best || km < best.km)) best = { km, key: row.key };
    }

    if (!best) return null;

    const { data: stored } = await db
      .from("nearby_cache")
      .select("body")
      .eq("key", best.key)
      .maybeSingle();

    return stored ? stored.body : null;
  } catch {
    return null;
  }
}

// Fresh lookups per address per hour. Stored answers are free and never
// limited; this only stops one script walking the map through Wikidata.
// A phone network can put many people behind one address, and a search
// takes two lookups: 30 an hour left people seeing "Couldn't load".
const LOOKUP_WINDOW_MS = 60 * 60 * 1000;
const LOOKUPS_PER_WINDOW = 120;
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

// Typing sends a request per pause, so suggestions get a looser limit
// of their own: 60 fresh ones a minute per address.
const SUGGEST_WINDOW_MS = 60 * 1000;
const SUGGESTS_PER_WINDOW = 60;
const suggests = new Map();

function suggestLimited(ip) {
  const now = Date.now();
  const hits = (suggests.get(ip) || []).filter((t) => now - t < SUGGEST_WINDOW_MS);

  hits.push(now);
  suggests.set(ip, hits);

  if (suggests.size > 5000) {
    for (const [key, times] of suggests) {
      if (!times.some((t) => now - t < SUGGEST_WINDOW_MS)) suggests.delete(key);
    }
  }

  return hits.length > SUGGESTS_PER_WINDOW;
}

class Unavailable extends Error {}
class NotFound extends Error {}

// A place's website is looked up once a week at most.
const LINKS_TTL_MS = 7 * 24 * 60 * 60 * 1000;

// A map place's links (by its id) change rarely: a month.
const REF_LINKS_TTL_MS = 30 * 24 * 60 * 60 * 1000;

/// A map place's own website (only if it opens) and WhatsApp, by its id
/// on the map - for the stops of someone else's day plan, whose links
/// never come from what the organiser typed.
async function mapPlaceLinks(type, id) {
  const elements = await overpass(`[out:json][timeout:8];${type}(${id});out tags;`, 8000);
  const tags = elements[0]?.tags || {};
  let website = normalWebsite(tags.website || tags["contact:website"]);

  if (website && !(await linkWorks(website))) website = null;

  return { website, whatsapp: whatsappOf(tags) };
}

/// The place's official website on Wikidata, if one is listed and it
/// opens. { website: null } when there's none, or it's gone.
async function officialWebsite(id) {
  const url =
    "https://www.wikidata.org/w/api.php?action=wbgetclaims&format=json" +
    `&entity=${encodeURIComponent(id)}&property=P856`;

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 5000);

  let claims;

  try {
    const response = await fetch(url, {
      headers: { "User-Agent": USER_AGENT },
      signal: controller.signal,
    });

    if (!response.ok) throw new Error(`Wikidata ${response.status}`);

    claims = (await response.json())?.claims?.P856 || [];
  } finally {
    clearTimeout(timer);
  }

  // The preferred one first; a deprecated one never.
  const order = { preferred: 0, normal: 1 };
  const sites = claims
    .filter((c) => c.rank !== "deprecated")
    .sort((a, b) => (order[a.rank] ?? 2) - (order[b.rank] ?? 2))
    .map((c) => normalWebsite(c?.mainsnak?.datavalue?.value))
    .filter(Boolean);

  for (const site of sites.slice(0, 2)) {
    if (await linkWorks(site)) return { website: site };
  }

  return { website: null };
}

const memory = new Map();
const MEMORY_MAX = 300;

function remember(key, value) {
  if (memory.size >= MEMORY_MAX) memory.delete(memory.keys().next().value);
  memory.set(key, { at: Date.now(), value });
}

function recalled(key) {
  const hit = memory.get(key);
  return hit && Date.now() - hit.at < MEMORY_TTL_MS ? hit.value : null;
}

function registerFamousPlaces(app) {
  const db = makeStore();

  /// The answer kept for [key], or a fresh one from [lookup] - which is
  /// stored unless empty. [canLookUp] is checked only when nothing is
  /// kept, so stored answers never count against the limit.
  async function kept(key, ttl, canLookUp, lookup, isEmpty) {
    const fromMemory = recalled(key);
    if (fromMemory) return { value: fromMemory, cached: true };

    const stored = await readStore(db, key);

    if (stored && Date.now() - stored.at < ttl) {
      remember(key, stored.body);
      return { value: stored.body, cached: true };
    }

    const stale = stored ? { value: stored.body, cached: true, stale: true } : null;

    if (!canLookUp()) {
      if (stale) return stale;
      throw new Unavailable("lookup limit");
    }

    try {
      const value = await lookup();

      remember(key, value);

      // An empty answer is kept only in memory: it may be a hiccup, and
      // storing it would hide the area for weeks.
      if (!isEmpty(value)) writeStore(db, key, value);

      return { value, cached: false };
    } catch (error) {
      if (error instanceof NotFound) throw error;

      console.error("[famous] lookup failed:", error.message);
      if (stale) return stale;
      throw new Unavailable(error.message);
    }
  }

  // A place's own website (Wikidata's "official website", P856), only if
  // it opens - for the "book or visit" button on its page (Lokesh, 19 Oct
  // 2026: "show them their website, they can book from there directly").
  // Looked up when someone opens the place, and kept a week either way.
  app.get("/api/places/links", async (req, res) => {
    const ip =
      String(req.headers["x-forwarded-for"] || "").split(",")[0].trim() ||
      req.socket?.remoteAddress ||
      "unknown";
    const id = String(req.query.id || "").toUpperCase();

    // Its official booking page (official-booking.js), when the app says
    // which place this is - its name and where. Only that checked list
    // can answer; nothing the app sends becomes a link.
    const booking = bookingFor({ name: req.query.name, lat: req.query.lat, lng: req.query.lng }) || {};

    if (!PLACE_ID.test(id)) {
      // A place that isn't on Wikidata - only its booking page to look for.
      if (req.query.name !== undefined) {
        return res.json({ success: true, id: null, website: null, ...booking });
      }

      return res.status(400).json({ success: false, message: "id must be a Wikidata ID like Q1437." });
    }

    try {
      const { value } = await kept(
        `links1:${id}`,
        LINKS_TTL_MS,
        () => !lookupLimited(ip),
        () => officialWebsite(id),
        () => false
      );

      return res.json({ success: true, id, website: value.website || null, ...booking });
    } catch {
      if (booking.booking) return res.json({ success: true, id, website: null, ...booking });

      return res.status(503).json({ success: false, message: "Unavailable right now." });
    }
  });

  // A map place's own website and WhatsApp by its id ("node/123"), for
  // the stops of someone else's day plan (Lokesh, 19 Oct 2026): checked
  // here, never taken from what the organiser typed. Kept a month.
  app.get("/api/places/ref-links", async (req, res) => {
    const ip =
      String(req.headers["x-forwarded-for"] || "").split(",")[0].trim() ||
      req.socket?.remoteAddress ||
      "unknown";
    const ref = String(req.query.ref || "");
    const parts = /^(node|way|relation)\/([0-9]{1,12})$/.exec(ref);

    if (!parts) {
      return res.status(400).json({ success: false, message: "ref must be a map id like node/123." });
    }

    // As /api/places/links: the official booking page, from the checked
    // list only.
    const booking = bookingFor({ name: req.query.name, lat: req.query.lat, lng: req.query.lng }) || {};

    try {
      const { value } = await kept(
        `reflinks1:${ref}`,
        REF_LINKS_TTL_MS,
        () => !lookupLimited(ip),
        () => mapPlaceLinks(parts[1], parts[2]),
        () => false
      );

      return res.json({
        success: true,
        ref,
        website: value.website || null,
        whatsapp: value.whatsapp || null,
        ...booking,
      });
    } catch {
      if (booking.booking) return res.json({ success: true, ref, website: null, whatsapp: null, ...booking });

      return res.status(503).json({ success: false, message: "Unavailable right now." });
    }
  });

  app.get("/api/places/famous", async (req, res) => {
    const ip =
      String(req.headers["x-forwarded-for"] || "").split(",")[0].trim() ||
      req.socket?.remoteAddress ||
      "unknown";

    // One fresh lookup per request at most is limited; a search can
    // need two (the place, then its sights), which counts as two.
    const canLookUp = () => !lookupLimited(ip);

    const hasPosition = req.query.lat !== undefined || req.query.lng !== undefined;
    let you = hasPosition ? { lat: Number(req.query.lat), lng: Number(req.query.lng) } : null;

    // Location off and nothing searched: around the city the request
    // comes from, said plainly in the answer.
    const roughly =
      !hasPosition && req.query.q === undefined && req.query.id === undefined
        ? approxLocation(req)
        : null;

    if (roughly) you = { lat: roughly.lat, lng: roughly.lng };

    if (you && (!Number.isFinite(you.lat) || !Number.isFinite(you.lng))) {
      return res.status(400).json({ success: false, message: "lat and lng must be numbers." });
    }

    if (you && !inIndia(you)) {
      return res.status(400).json({
        success: false,
        message: "Famous places are available for places in India.",
      });
    }

    const term = cleanSearch(req.query.q);
    const id = req.query.id === undefined ? null : String(req.query.id).toUpperCase();

    if (id !== null && !PLACE_ID.test(id)) {
      return res.status(400).json({ success: false, message: "id must be a Wikidata ID like Q1437." });
    }

    if (req.query.q !== undefined && term.replace(/\\'/g, "'").length < 2) {
      return res.status(400).json({ success: false, message: "Type at least two letters to search." });
    }

    if (!id && !term && !you) {
      return res.status(400).json({
        success: false,
        message: "Turn on location to see famous places near you, or search for a place.",
      });
    }

    try {
      let centre;
      let place = null;

      if (id || term) {
        // A picked suggestion (id) is exact; typed text (q) takes
        // Wikidata's best match.
        const found = await kept(
          id ? placeKey(id) : searchKey(term),
          PLACE_TTL_MS,
          canLookUp,
          async () => {
            const query = id ? placeSparql(id) : searchSparql(term);
            const match = shapeSearch(await sparql(query));
            if (!match) throw new NotFound();
            return match;
          },
          () => false
        );

        place = found.value;
        centre = { lat: place.lat, lng: place.lng, radiusKm: place.radiusKm, penaltyShare: SEARCH_PENALTY_SHARE };
      } else {
        // around=place: the point is a sight the traveller picked, not
        // where they stand.
        const aroundPlace = hasPosition && req.query.around === "place";

        centre = {
          ...you,
          radiusKm: NEAR_RADIUS_KM,
          penaltyShare: aroundPlace ? PLACE_PENALTY_SHARE : NEAR_PENALTY_SHARE,
          aroundPlace,
        };
      }

      const key = (centre.aroundPlace ? placeAreaKey : areaKey)(centre.lat, centre.lng, centre.radiusKm);
      let list;

      try {
        list = await kept(
          key,
          STORE_TTL_MS,
          canLookUp,
          async () => {
            const found = shapeRows(await sparql(sparqlFor(centre.lat, centre.lng, centre.radiusKm)));

            return {
              places: centre.aroundPlace
                ? keptAroundPlace(found, centre.lat, centre.lng)
                : found.slice(0, STORED_PLACES),
            };
          },
          (v) => !v.places.length
        );
      } catch (error) {
        if (!(error instanceof Unavailable)) throw error;

        const near = await nearestStoredArea(db, centre.lat, centre.lng, centre.radiusKm);
        if (!near) throw error;

        list = { value: near, cached: true, approximate: true };
      }

      // Photos from Wikipedia where Wikidata has none: asked once per
      // stored list, then stored with it. A stale or borrowed list is not
      // written back - that would make it look fresh.
      if ((await addWikipediaPhotos(list.value.places)) && !list.stale && !list.approximate) {
        writeStore(db, key, list.value);
      }

      // A searched city or state is not one of its own sights ("Jaipur"
      // in Jaipur's list); a searched landmark is ("Charminar").
      const sights = (list.value.places || []).filter(
        (p) => !(place && p.id === place.id && ["Attraction", "World Heritage Site"].includes(p.kind))
      );

      return res.json({
        success: true,
        ...(place ? { place } : {}),
        places: rankFrom(sights, centre.lat, centre.lng, {
          radiusKm: centre.radiusKm,
          penaltyShare: centre.penaltyShare,
          you: place ? you : null,
        }),
        radiusKm: centre.radiusKm,
        ...(roughly ? { locatedBy: "network", around: roughly.city } : {}),
        cached: list.cached,
        ...(list.stale ? { stale: true } : {}),
        ...(list.approximate ? { approximate: true } : {}),
        attribution: "Places: Wikidata. Photos: Wikimedia Commons.",
      });
    } catch (error) {
      if (error instanceof NotFound) {
        return res.status(404).json({
          success: false,
          message: "We couldn't find that place in India. Check the spelling, or try a nearby town.",
        });
      }

      if (!(error instanceof Unavailable)) {
        console.error("[famous] failed:", error);
      }

      return res.status(502).json({
        success: false,
        message: "Famous places are unavailable right now. Try again shortly.",
      });
    }
  });

  // GET /api/places/suggest?q=raj
  //
  // Places in India whose names start with what the traveller has typed,
  // for a list to scroll and pick from. The pick then goes to
  // /api/places/famous?id=<its id>. Answers are the same for everyone,
  // so Vercel's edge keeps them a day and most keystrokes never reach
  // this function or Wikidata.
  app.get("/api/places/suggest", async (req, res) => {
    const term = cleanSearch(req.query.q);

    if (term.replace(/\\'/g, "'").length < 2) {
      return res.status(400).json({ success: false, message: "Type at least two letters." });
    }

    const key = `suggest:${term.toLowerCase()}`;
    let suggestions = recalled(key);

    if (!suggestions) {
      const ip =
        String(req.headers["x-forwarded-for"] || "").split(",")[0].trim() ||
        req.socket?.remoteAddress ||
        "unknown";

      if (suggestLimited(ip)) {
        return res.status(429).json({ success: false, message: "Too many searches. Try again in a minute." });
      }

      try {
        suggestions = await findSuggestions(term.replace(/\\'/g, "'"));
        remember(key, suggestions);
      } catch (error) {
        console.error("[famous] suggestions failed:", error.message);
        return res.status(502).json({
          success: false,
          message: "Place search is unavailable right now. Try again shortly.",
        });
      }
    }

    res.set("Cache-Control", "public, max-age=3600, s-maxage=86400, stale-while-revalidate=604800");

    return res.json({ success: true, places: suggestions });
  });
}

module.exports = {
  registerFamousPlaces,
  _officialWebsite: officialWebsite,
  addWikipediaPhotos,
  wikidataSights,
  wikidataEmergency,
  wikidataFun,
  wikidataTemples,
  _templeSparql: templeSparql,
  _sparqlFor: sparqlFor,
  _searchSparql: searchSparql,
  _placesAmongSparql: placesAmongSparql,
  _placeSparql: placeSparql,
  _shapeSuggestions: shapeSuggestions,
  _cleanSearch: cleanSearch,
  _shapeRows: shapeRows,
  _shapeSearch: shapeSearch,
  _rankFrom: rankFrom,
  _radiusForArea: radiusForArea,
  _parsePoint: parsePoint,
  _areaKey: areaKey,
};
