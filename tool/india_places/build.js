// ============================================================
// INDIA PLACE INDEX - FOR INSTANT SEARCH SUGGESTIONS
// ============================================================
//
//   node tool/india_places/build.js
//
// Writes assets/data/india_places.tsv: states, districts, cities,
// towns, hill stations and sights across India, best known first, for
// the search boxes on Home and Explore to suggest from as each letter
// is typed - on the phone, with no network round trip.
//
// Source: Wikidata (CC0), the database behind Wikipedia. How well known
// a place is = how many Wikipedia editions write about it ("sitelinks"):
// Rajasthan has hundreds, a village shrine none.
//
// Steps:
//   1. Every item in India with a position and at least MIN_LINKS
//      sitelinks, fetched in 3-degree tiles so no query runs long.
//   2. What each one is, from its classes ("instance of") and the
//      subclass trees of the kinds below.
//   3. Which state it is in, for the places kept.
//
// Answers are cached in the system temp folder, so a re-run after a
// rule change does not ask Wikidata again. Delete the folder to refresh.

const fs = require("fs");
const os = require("os");
const path = require("path");

const SPARQL_URL = "https://query.wikidata.org/sparql";
const USER_AGENT = "BatasariPlaceIndex/1.0 (support@batasariapp.com)";
const CACHE = path.join(os.tmpdir(), "batasari-india-places");
const OUT = path.join(__dirname, "..", "..", "assets", "data", "india_places.tsv");

const MIN_LINKS = 4;

// India and its islands, with a margin; items outside India are
// dropped by country anyway.
const BOX = { minLat: 6, maxLat: 37.5, minLng: 68, maxLng: 97.5 };
const TILE = 3;

// Regions and places to stay, checked first: Jaipur is a city before it
// is a World Heritage Site. [qid, label, minimum sitelinks to be kept].
const REGIONS = [
  ["Q12443800", "State", 0],
  ["Q467745", "Union territory", 0],
  ["Q2393184", "Hill station", 4],
  ["Q1149652", "District", 10],
  // Areas of a city people start a trip from - Kukatpally, Ameerpet.
  ["Q123705", "Neighbourhood", 5],
];

const SETTLEMENT = "Q486972";

// Sights, most specific first: the first kind whose subclass tree holds
// one of an item's classes names it.
const KINDS = [
  // Temples people visit, well known or not (Chilkur Balaji, Karmanghat
  // Hanuman: six or seven Wikipedia editions - 4 Dec 2026).
  ["Q842402", "Temple", 5],
  ["Q2613100", "Jain temple", 5],
  ["Q5393308", "Buddhist temple", 5],
  ["Q180987", "Stupa", 5],
  ["Q337986", "Gurudwara", 5],
  ["Q2639699", "Dargah", 5],
  ["Q32815", "Mosque", 6],
  ["Q16970", "Church", 6],
  ["Q1785071", "Fort", 5],
  ["Q23413", "Fort", 5],
  ["Q16560", "Palace", 5],
  ["Q162875", "Mausoleum", 8],
  ["Q1473950", "Stepwell", 6],
  ["Q1010155", "Ghat", 6],
  ["Q34038", "Waterfall", 4],
  ["Q40080", "Beach", 4],
  ["Q23442", "Island", 5],
  ["Q35509", "Cave", 5],
  ["Q46169", "National park", 4],
  ["Q5533772", "Tiger reserve", 4],
  ["Q1377575", "Wildlife sanctuary", 5],
  ["Q158454", "Biosphere reserve", 4],
  ["Q473972", "Nature reserve", 6],
  ["Q133056", "Mountain pass", 5],
  ["Q39816", "Valley", 5],
  ["Q8502", "Mountain", 6],
  ["Q54050", "Hill", 6],
  ["Q23397", "Lake", 6],
  ["Q131681", "Lake", 8],
  ["Q12323", "Dam", 8],
  ["Q43501", "Zoo", 6],
  ["Q194195", "Amusement park", 6],
  ["Q167346", "Botanical garden", 6],
  ["Q1107656", "Garden", 8],
  ["Q22698", "Park", 10],
  ["Q33506", "Museum", 8],
  ["Q839954", "Heritage site", 8],
  ["Q4989906", "Monument", 8],
  ["Q24398318", "Place of worship", 5],
  ["Q570116", "Attraction", 8],
];

const WORLD_HERITAGE = "Q9259";

// How much a kind's fame counts in the ranking. A travel app's search
// should lead with cities, hill stations and sights; a district or a
// village with the same letters can follow.
const WEIGHT = {
  District: 0.6,
  Neighbourhood: 0.6,
  Village: 0.8,
  "Hill station": 1.3,
};

// Never a destination, whatever else Wikidata says they are.
const NOT_A_PLACE =
  /business district|technology park|\bIT park|software park|special economic zone|industrial (area|estate|park|town)|office (building|complex)|railway station|metro station|bus station|airport|\bschool\b|college|university|hospital|constituency|cantonment board|power station|stadium|cricket ground|cemetery|graveyard|prison|\bjail\b|police station|military|air force|naval|army base/i;

// An area of government, not a place to go: "mandal in Nalgonda
// district". Only when the description starts with it - a town is
// described as "town in Kodad mandal of Suryapet district", and
// matching the word anywhere left out Miryalaguda, Kodad, Bodhan, Tuni
// and most other towns in Telangana and Andhra Pradesh (3 Dec 2026).
const ADMIN_UNIT =
  /^(an? )?(tehsil|taluka?|mandal(am)?|community development block|c\.? ?d\.? block|block|revenue division|sub-?division|gram panchayat|ward)\b/i;

// Described as a place people live, for an item Wikidata files only as a
// "municipality" or a local government: Shimoga, a city of three lakh,
// was left out for it.
const PLACE_WORDS =
  /^(an? )?(city|town|census town|nagar panchayat|municipality|municipal corporation|suburb|neighbou?rhood|locality|human settlement)\b/i;

// Towns people start trips from that Wikidata barely covers - too few
// Wikipedia editions to pass the rules below. Kept whatever their fame.
const EXTRA = [
  "Q7460412", // Shadnagar
  "Q13000630", // Narsampet
  "Q59902686", // Paderu
  "Q3413618", // Kollapur
  "Q61634427", // Madhira
  "Q59081805", // Sathupalli
  "Q3413545", // Kodangal
  "Q6749627", // Manikonda, Hyderabad
  "Q6428594", // Kompally, Hyderabad
];

fs.mkdirSync(CACHE, { recursive: true });

async function sparql(query, cacheName) {
  const file = cacheName && path.join(CACHE, `${cacheName}.json`);

  if (file && fs.existsSync(file)) {
    return JSON.parse(fs.readFileSync(file, "utf8"));
  }

  for (let attempt = 1; ; attempt++) {
    const response = await fetch(SPARQL_URL, {
      method: "POST",
      headers: {
        "Content-Type": "application/x-www-form-urlencoded",
        Accept: "application/sparql-results+json",
        "User-Agent": USER_AGENT,
      },
      body: "query=" + encodeURIComponent(query),
    });

    if (response.ok) {
      const rows = (await response.json()).results.bindings.map((b) =>
        Object.fromEntries(Object.entries(b).map(([k, v]) => [k, v.value]))
      );

      if (file) fs.writeFileSync(file, JSON.stringify(rows));
      return rows;
    }

    if (attempt >= 4) {
      throw new Error(`${cacheName}: Wikidata answered ${response.status}`);
    }

    // 429 and 5xx: back off and try again.
    await new Promise((r) => setTimeout(r, 5000 * attempt));
  }
}

const qid = (uri) => String(uri || "").replace(/^.*\//, "");

/// A cache name for a question about these ids: the same ids, the same
/// name, whatever order they came in. Named by its first id and size, a
/// later run's batch could be handed another batch's answers - the
/// tiles answer in a different order each run - and lost 176 places.
function batchName(prefix, ids) {
  const hash = crypto.createHash("sha1").update([...ids].sort().join(" ")).digest("hex");

  return `${prefix}_${hash.slice(0, 16)}`;
}

function tileQuery(lat, lng) {
  return `
SELECT ?item ?label ?desc ?title ?links ?lat ?lng
  (GROUP_CONCAT(DISTINCT STRAFTER(STR(?cls), "entity/"); separator=" ") AS ?classes)
  (MAX(?p) AS ?pop)
  (GROUP_CONCAT(DISTINCT STRAFTER(STR(?st), "entity/"); separator=" ") AS ?status)
WHERE {
  hint:Query hint:optimizer "None" .
  SERVICE wikibase:box {
    ?item wdt:P625 ?coord .
    bd:serviceParam wikibase:cornerSouthWest "Point(${lng} ${lat})"^^geo:wktLiteral .
    bd:serviceParam wikibase:cornerNorthEast "Point(${lng + TILE} ${lat + TILE})"^^geo:wktLiteral .
  }
  ?item wikibase:sitelinks ?links .
  FILTER(?links >= ${MIN_LINKS})
  ?item wdt:P17 wd:Q668 .
  FILTER NOT EXISTS { ?item wdt:P576 ?dissolved . }
  OPTIONAL { ?item wdt:P31 ?cls . }
  OPTIONAL { ?item wdt:P1082 ?p . }
  OPTIONAL { ?item wdt:P1435 ?st . }
  OPTIONAL { ?item rdfs:label ?label . FILTER(LANG(?label) = "en") }
  OPTIONAL { ?item schema:description ?desc . FILTER(LANG(?desc) = "en") }
  OPTIONAL { ?article schema:about ?item ; schema:isPartOf <https://en.wikipedia.org/> ; schema:name ?title . }
  BIND(geof:latitude(?coord) AS ?lat)
  BIND(geof:longitude(?coord) AS ?lng)
}
GROUP BY ?item ?label ?desc ?title ?links ?lat ?lng`;
}

/// The [EXTRA] places, asked for by id: they have too few sitelinks for
/// the tiles to return them.
async function fetchExtras() {
  const rows = await sparql(
    `
SELECT ?item ?label ?desc ?title ?links ?lat ?lng
  (GROUP_CONCAT(DISTINCT STRAFTER(STR(?cls), "entity/"); separator=" ") AS ?classes)
  (MAX(?p) AS ?pop)
WHERE {
  VALUES ?item { ${EXTRA.map((id) => `wd:${id}`).join(" ")} }
  ?item wdt:P625 ?coord ; wikibase:sitelinks ?links .
  OPTIONAL { ?item wdt:P31 ?cls . }
  OPTIONAL { ?item wdt:P1082 ?p . }
  OPTIONAL { ?item rdfs:label ?label . FILTER(LANG(?label) = "en") }
  OPTIONAL { ?item schema:description ?desc . FILTER(LANG(?desc) = "en") }
  OPTIONAL { ?article schema:about ?item ; schema:isPartOf <https://en.wikipedia.org/> ; schema:name ?title . }
  BIND(geof:latitude(?coord) AS ?lat)
  BIND(geof:longitude(?coord) AS ?lng)
}
GROUP BY ?item ?label ?desc ?title ?links ?lat ?lng`,
    batchName("extras", EXTRA)
  );

  const seen = new Set();

  return rows
    .filter((r) => !seen.has(qid(r.item)) && seen.add(qid(r.item)))
    .map((r) => ({
      id: qid(r.item),
      label: r.label || "",
      desc: r.desc || "",
      title: r.title || "",
      links: Number(r.links),
      lat: Number(r.lat),
      lng: Number(r.lng),
      pop: r.pop ? Number(r.pop) : null,
      classes: new Set((r.classes || "").split(" ").filter(Boolean)),
      status: new Set(),
      extra: true,
    }));
}

async function fetchItems() {
  const tiles = [];

  for (let lat = BOX.minLat; lat < BOX.maxLat; lat += TILE) {
    for (let lng = BOX.minLng; lng < BOX.maxLng; lng += TILE) {
      tiles.push([lat, lng]);
    }
  }

  const items = new Map();
  let done = 0;

  // Two at a time: Wikidata asks for no more than a few parallel queries.
  const queue = [...tiles];

  async function worker() {
    while (queue.length) {
      const [lat, lng] = queue.shift();
      const rows = await sparql(tileQuery(lat, lng), `tile_${lat}_${lng}`);

      for (const r of rows) {
        const id = qid(r.item);
        const old = items.get(id);
        const classes = new Set((r.classes || "").split(" ").filter(Boolean));
        const status = new Set((r.status || "").split(" ").filter(Boolean));

        if (old) {
          for (const c of classes) old.classes.add(c);
          for (const s of status) old.status.add(s);
          continue;
        }

        items.set(id, {
          id,
          label: r.label || "",
          desc: r.desc || "",
          title: r.title || "",
          links: Number(r.links),
          lat: Number(r.lat),
          lng: Number(r.lng),
          pop: r.pop ? Number(r.pop) : null,
          classes,
          status,
        });
      }

      done++;
      if (done % 10 === 0) console.log(`  tiles ${done}/${tiles.length}, ${items.size} items`);
    }
  }

  await Promise.all([worker(), worker()]);

  return items;
}

async function fetchSubclassTrees() {
  const targets = [
    ...new Set([...REGIONS, ...KINDS].map(([q]) => q).concat(SETTLEMENT)),
  ];
  const trees = new Map();

  for (const target of targets) {
    const rows = await sparql(
      `SELECT ?sub WHERE { ?sub wdt:P279* wd:${target} . }`,
      `tree_${target}`
    );

    trees.set(target, new Set(rows.map((r) => qid(r.sub))));
  }

  return trees;
}

/// City, town or village. By population when Wikidata has one; many
/// big places have none (Mathura, Haridwar, Kolhapur), so then by its
/// description ("city in Uttar Pradesh, India"), and failing that by
/// how well known it is.
function settlement(item) {
  const pop = item.pop || 0;

  const desc = item.desc.toLowerCase();

  if (pop >= 100000) return { label: "City", minLinks: 0 };

  // A suburb or locality of a city (Kukatpally, Gachibowli): Wikidata
  // files them as settlements, not neighbourhoods, with no population.
  if (/\b(suburb|neighbou?rhood|locality)\b/.test(desc)) {
    return { label: "Neighbourhood", minLinks: 5 };
  }

  if (pop >= 30000) return { label: "Town", minLinks: 6 };
  // Mandal and taluk towns people travel from (Sathupalli, Madhira).
  if (pop >= 10000) return { label: "Town", minLinks: 6 };

  if (!item.pop) {
    if (/\b(city|metropolis|capital)\b/.test(desc)) return { label: "City", minLinks: 0 };
    if (/\btown\b|municipality|nagar panchayat/.test(desc)) return { label: "Town", minLinks: 6 };
    if (/\bvillage\b/.test(desc)) return { label: "Village", minLinks: 25 };

    if (item.links >= 40) return { label: "City", minLinks: 0 };
    if (item.links >= 20) return { label: "Town", minLinks: 0 };
  }

  // Small places stay only when they are well known (Hampi, Munnar).
  return { label: pop >= 5000 ? "Town" : "Village", minLinks: 25 };
}

/// The kind an item is, and the sitelinks it needs to be kept - or null.
function classify(item, trees) {
  if (NOT_A_PLACE.test(item.desc)) return null;

  const is = (target) => [...item.classes].some((c) => trees.get(target).has(c));
  const heritage = item.status.has(WORLD_HERITAGE);
  const settled = is(SETTLEMENT);

  // An area of government - unless Wikidata files it as a town, whatever
  // its description says ("mandalam in Mahabubnagar district" is
  // Jadcherla, a census town).
  if (!settled && ADMIN_UNIT.test(item.desc)) return null;

  for (const [target, label, minLinks] of REGIONS) {
    if (is(target)) return { label, minLinks, heritage };
  }

  if (settled) return { ...settlement(item), heritage };

  for (const [target, label, minLinks] of KINDS) {
    // A World Heritage Site is kept whatever its fame, and named for
    // what it is ("Fort", "Cave"); its status shows as a tag.
    if (is(target)) return { label, minLinks: heritage ? 0 : minLinks, heritage };
  }

  if (heritage) return { label: "Heritage site", minLinks: 0, heritage };

  // Protected heritage status of any other kind - a Monument of
  // National Importance filed as a "wada" or a "baradari".
  if (item.status.size) return { label: "Heritage site", minLinks: 8 };

  if (PLACE_WORDS.test(item.desc)) return { ...settlement(item), heritage };

  return null;
}

/// The name people know a place by: English Wikipedia's title, which
/// says "Ooty" where Wikidata's label says "Udhagamandalam". "Kodagu
/// district" -> "Kodagu"; "Hampi (town)" -> "Hampi"; "Aurangabad,
/// Maharashtra" -> "Aurangabad", as the state is shown beside it.
function displayName(item, label, state) {
  let name = (item.title || item.label).replace(/\s*\([^)]*\)\s*$/, "").trim();

  if (label === "District") name = name.replace(/\s+district$/i, "").trim();

  if (state && name.toLowerCase().endsWith(`, ${state.toLowerCase()}`)) {
    name = name.slice(0, -(state.length + 2)).trim();
  }

  return name;
}

async function fetchStates(ids) {
  const state = new Map();

  const sorted = [...ids].sort();

  for (let i = 0; i < sorted.length; i += 250) {
    const batch = sorted.slice(i, i + 250);
    const rows = await sparql(
      `
SELECT ?item ?state ?stateLabel WHERE {
  VALUES ?item { ${batch.map((id) => `wd:${id}`).join(" ")} }
  ?item wdt:P131+ ?state .
  ?state wdt:P31 ?sc .
  VALUES ?sc { wd:Q12443800 wd:Q467745 }
  SERVICE wikibase:label { bd:serviceParam wikibase:language "en" . }
}`,
      batchName("states", batch)
    );

    for (const r of rows) {
      const id = qid(r.item);
      if (!state.has(id)) state.set(id, r.stateLabel);
    }
  }

  return state;
}

// ------------------------------------------------------------
// PHOTOS
// ------------------------------------------------------------
//
// A photo per place where a free one exists: Wikidata's (P18, always on
// Commons), else the lead photo of the place's English Wikipedia
// article (free images only). Stored as where the file lives and the
// two hex characters of its path - "c:ab/Charminar.jpg" - which is all
// the app needs to ask Wikimedia for a thumbnail of any width.

const crypto = require("crypto");

// Files Wikimedia does not thumbnail as a plain picture - and drawings:
// an .svg is nearly always a map, a flag, an emblem or a logo, and so
// are files named for one.
const NOT_A_PICTURE =
  /\.(tiff?|pdf|djvu|webm|ogv|ogg|mp4|gif|svg)$|map|locator|location|emblem|flag|seal|logo|coat_of_arms|symbol/i;

/// "Charminar 2023.jpg" -> "c:3e/Charminar_2023.jpg".
function commonsRef(fileName) {
  const file = fileName.replace(/ /g, "_");
  const hash = crypto.createHash("md5").update(file).digest("hex").slice(0, 2);

  return `c:${hash}/${file}`;
}

/// A thumbnail URL from Wikipedia's answer -> "c:ab/File.jpg" or
/// "e:ab/File.jpg"; null for anything else.
function refFromThumb(url) {
  const m = /upload\.wikimedia\.org\/wikipedia\/(commons|en)\/thumb\/[0-9a-f]\/([0-9a-f]{2})\/([^/]+)\//.exec(url || "");
  if (!m) return null;

  return `${m[1] === "commons" ? "c" : "e"}:${m[2]}/${decodeURIComponent(m[3])}`;
}

/// The places in the list as it is now, by Wikidata id - empty on a
/// first build.
function readPrevious(file) {
  const rows = new Map();

  if (!fs.existsSync(file)) return rows;

  for (const line of fs.readFileSync(file, "utf8").split("\n")) {
    if (!line || line.startsWith("#")) continue;

    const [name, state, kind, lat, lng, fame, id, heritage, aliases, photo] = line.split("\t");
    if (!id) continue;

    rows.set(id, {
      name,
      state,
      kind,
      lat,
      lng,
      fame: Number(fame) || 0,
      id,
      heritage: Number(heritage) || 0,
      aliases: (aliases || "").split("|").filter(Boolean),
      photo: photo || "",
    });
  }

  return rows;
}

async function addPhotos(rows) {
  // Wikidata's own photo, 300 places a question.
  const byId = new Map(rows.map((r) => [r.id, r]));
  const ids = rows.map((r) => r.id).sort();

  for (let i = 0; i < ids.length; i += 300) {
    const batch = ids.slice(i, i + 300);
    const found = await sparql(
      `SELECT ?item ?image WHERE { VALUES ?item { ${batch.map((id) => `wd:${id}`).join(" ")} } ?item wdt:P18 ?image . }`,
      batchName("photos", batch)
    );

    for (const f of found) {
      const row = byId.get(qid(f.item));
      const file = decodeURIComponent(String(f.image).replace(/^.*Special:FilePath\//, ""));

      if (row && !row.photo && !NOT_A_PICTURE.test(file)) row.photo = commonsRef(file);
    }
  }

  // No photo of its own - often a state, whose "photo" is a map: the
  // wide banner Wikivoyage shows for it (P948), a real view.
  const noPhoto = rows.filter((r) => !r.photo).map((r) => r.id).sort();

  for (let i = 0; i < noPhoto.length; i += 300) {
    const batch = noPhoto.slice(i, i + 300);
    const found = await sparql(
      `SELECT ?item ?banner WHERE { VALUES ?item { ${batch.map((id) => `wd:${id}`).join(" ")} } ?item wdt:P948 ?banner . }`,
      batchName("banners", batch)
    );

    for (const f of found) {
      const row = byId.get(qid(f.item));
      const file = decodeURIComponent(String(f.banner).replace(/^.*Special:FilePath\//, ""));

      if (row && !row.photo && !NOT_A_PICTURE.test(file)) row.photo = commonsRef(file);
    }
  }

  // The rest: their Wikipedia article's lead photo, 50 articles a
  // question.
  const wanting = rows.filter((r) => !r.photo && r.title);

  for (let i = 0; i < wanting.length; i += 50) {
    const batch = wanting.slice(i, i + 50);
    const file = path.join(CACHE, `${batchName("pageimages", batch.map((r) => r.id))}.json`);
    let json;

    if (fs.existsSync(file)) {
      json = JSON.parse(fs.readFileSync(file, "utf8"));
    } else {
      const url =
        "https://en.wikipedia.org/w/api.php?action=query&format=json&formatversion=2&redirects=1" +
        "&prop=pageimages&piprop=thumbnail&pithumbsize=320" +
        `&titles=${encodeURIComponent(batch.map((r) => r.title).join("|"))}`;
      const response = await fetch(url, { headers: { "User-Agent": USER_AGENT } });

      if (!response.ok) throw new Error(`Wikipedia ${response.status}`);

      json = await response.json();
      fs.writeFileSync(file, JSON.stringify(json));
    }

    const query = json.query || {};
    const normalized = new Map((query.normalized || []).map((n) => [n.from, n.to]));
    const redirected = new Map((query.redirects || []).map((r) => [r.from, r.to]));
    const pages = new Map((query.pages || []).map((p) => [p.title, p]));

    for (const row of batch) {
      let title = normalized.get(row.title) || row.title;
      title = redirected.get(title) || title;

      const ref = refFromThumb(pages.get(title)?.thumbnail?.source);
      if (ref && !NOT_A_PICTURE.test(ref)) row.photo = ref;
    }
  }
}

(async () => {
  console.log("Fetching places in India from Wikidata...");
  const items = await fetchItems();

  for (const extra of await fetchExtras()) {
    const old = items.get(extra.id);
    if (old) old.extra = true;
    else items.set(extra.id, extra);
  }
  console.log(`${items.size} items with ${MIN_LINKS}+ sitelinks`);

  const trees = await fetchSubclassTrees();

  const kept = [];

  for (const item of items.values()) {
    const kind = classify(item, trees) ?? (item.extra ? settlement(item) : null);

    if (!kind || (!item.extra && item.links < kind.minLinks)) continue;
    if (!item.label && !item.title) continue;

    kept.push({ ...item, kind: kind.label, heritage: Boolean(kind.heritage) });
  }

  console.log(`${kept.length} kept; finding their states...`);

  const states = await fetchStates(kept.map((p) => p.id));

  const rows = [];

  for (const p of kept) {
    const isRegion = p.kind === "State" || p.kind === "Union territory";
    const state = isRegion ? "" : states.get(p.id);

    // Not inside an Indian state or union territory by Wikidata's own
    // account: a border feature or a mistake. Leave it out.
    if (!isRegion && !state) continue;

    const name = displayName(p, p.kind, state);
    if (name.length < 2) continue;

    const aliases = new Set();
    if (p.label && p.label.toLowerCase() !== name.toLowerCase()) aliases.add(p.label);

    rows.push({
      name,
      state: state || "",
      kind: p.kind,
      lat: p.lat.toFixed(3),
      lng: p.lng.toFixed(3),
      fame: Math.round((p.links + (p.heritage ? 20 : 0)) * (WEIGHT[p.kind] ?? 1)),
      id: p.id,
      heritage: p.heritage ? 1 : 0,
      aliases: [...aliases].join("|"),
      title: p.title,
      photo: "",
    });
  }

  // A district and its own city share a name: keep the city. Likewise a
  // district named for its union territory (Puducherry).
  const settlementKeys = new Set(
    rows
      .filter((r) => ["City", "Town", "Village", "Hill station"].includes(r.kind))
      .map((r) => `${r.name.toLowerCase()}|${r.state}`)
  );
  const regionNames = new Set(
    rows
      .filter((r) => r.kind === "State" || r.kind === "Union territory")
      .map((r) => r.name.toLowerCase())
  );

  const unique = new Map();

  for (const r of rows) {
    const key = `${r.name.toLowerCase()}|${r.state}`;

    if (r.kind === "District" && (settlementKeys.has(key) || regionNames.has(r.name.toLowerCase()))) continue;

    // The same name twice in one state (a temple and its town, mapped
    // as two items): keep the better known.
    const old = unique.get(key);
    if (!old || r.fame > old.fame) unique.set(key, r);
  }

  const out = [...unique.values()].sort((a, b) => b.fame - a.fame || a.name.localeCompare(b.name));

  console.log("Finding photos...");
  await addPhotos(out);
  console.log(`${out.filter((r) => r.photo).length} of ${out.length} have a photo`);

  // The last build's places, by Wikidata id. A place keeps the names it
  // was found by before - English Wikipedia renamed Mount Abu "Abu Raj"
  // in 2026 - and one Wikidata no longer returns stays as it was, so a
  // rebuild adds places but never loses one people could find.
  const previous = readPrevious(OUT);
  const ids = new Set(out.map((r) => r.id));
  const taken = new Set(out.map((r) => `${r.name.toLowerCase()}|${r.state}`));

  for (const r of out) {
    const old = previous.get(r.id);
    if (!old) continue;

    const names = new Set(r.aliases ? r.aliases.split("|") : []);
    for (const n of [old.name, ...old.aliases]) {
      if (n && n.toLowerCase() !== r.name.toLowerCase()) names.add(n);
    }
    r.aliases = [...names].join("|");
  }

  let keptOld = 0;
  for (const old of previous.values()) {
    if (ids.has(old.id) || taken.has(`${old.name.toLowerCase()}|${old.state}`)) continue;

    out.push({ ...old, aliases: old.aliases.join("|") });
    keptOld++;
  }
  console.log(`${keptOld} places kept from the last build`);

  out.sort((a, b) => b.fame - a.fame || a.name.localeCompare(b.name));

  const clean = (s) => String(s).replace(/[\t\r\n]+/g, " ").trim();

  const tsv = [
    "# Places in India for search suggestions. Generated by tool/india_places/build.js from Wikidata (CC0).",
    "# Photos are Wikimedia files, each under its own free licence: c:<hash>/<file> on Commons, e:<hash>/<file> on English Wikipedia.",
    "# name\tstate\tkind\tlat\tlng\tfame\twikidata\tworld_heritage\taliases\tphoto",
    ...out.map((r) =>
      [r.name, r.state, r.kind, r.lat, r.lng, r.fame, r.id, r.heritage, r.aliases, r.photo]
        .map(clean)
        .join("\t")
    ),
  ].join("\n");

  fs.mkdirSync(path.dirname(OUT), { recursive: true });
  fs.writeFileSync(OUT, tsv + "\n");

  const byKind = {};
  for (const r of out) byKind[r.kind] = (byKind[r.kind] || 0) + 1;

  console.log(`Wrote ${out.length} places to ${path.relative(process.cwd(), OUT)} (${(tsv.length / 1024).toFixed(0)} KB)`);
  console.log(byKind);
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
