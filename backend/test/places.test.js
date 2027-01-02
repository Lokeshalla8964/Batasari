// node --test test/
//
// Famous places (famous-places.js) and the Nearby map lookup
// (nearby.js), with Wikidata and the map servers stood in by local
// fakes - no network.

const test = require("node:test");
const assert = require("node:assert/strict");
const http = require("node:http");
const express = require("express");

const famous = require("../famous-places.js");
const nearby = require("../nearby.js");

// Each test starts with Photon and the map servers counted as working.
test.beforeEach(() => {
  nearby._breakers.photon.reset();
  nearby._breakers.map.reset();
});

// These lists are checked exactly: without the places added by hand
// (added-places.js), which test/photon.test.js covers.
const { ADDED_PLACES } = require("../added-places.js");
const addedByHand = ADDED_PLACES.splice(0);
test.after(() => ADDED_PLACES.push(...addedByHand));

const W = "http://www.wikidata.org/entity/";
const commons = (f) => `http://commons.wikimedia.org/wiki/Special:FilePath/${f}`;

function row(id, label, lng, lat, links, cls, extra = {}) {
  return {
    item: { value: W + id },
    itemLabel: { value: label },
    coord: { value: `Point(${lng} ${lat})` },
    links: { value: String(links) },
    article: { value: `https://en.wikipedia.org/wiki/${encodeURIComponent(label)}` },
    class: { value: W + cls },
    ...extra,
  };
}

// Mumbai, around Churchgate.
const MUMBAI = { lat: 18.9322, lng: 72.8264 };

const MUMBAI_ROWS = [
  // Elephanta: a cave, a heritage site and a World Heritage Site - one
  // place, three rows.
  row("Q1", "Elephanta Caves", 72.9315, 18.9633, 45, "Q839954", { image: { value: commons("Elephanta.jpg") } }),
  row("Q1", "Elephanta Caves", 72.9315, 18.9633, 45, "Q35509"),
  row("Q1", "Elephanta Caves", 72.9315, 18.9633, 45, "Q9259"),
  row("Q2", "Gateway of India", 72.8347, 18.922, 40, "Q4989906", { desc: { value: "arch-monument in Mumbai" } }),
  row("Q3", "Karla Caves", 73.4724, 18.7834, 22, "Q35509"),
  row("Q4", "Small Shrine", 72.83, 18.93, 5, "Q842402"),
  // No English label: the label service returns the bare ID.
  row("Q5", "Q5", 72.83, 18.93, 9, "Q842402"),
  // The same name twice: keep the better known.
  row("Q6", "Hanging Gardens", 72.8049, 18.9566, 12, "Q1107656"),
  row("Q7", "Hanging Gardens", 72.81, 18.95, 6, "Q22698"),
];

test("rows become one place each, named by their most specific kind", () => {
  const places = famous._shapeRows(MUMBAI_ROWS);
  const byName = Object.fromEntries(places.map((p) => [p.name, p]));

  assert.equal(places.length, 5);
  assert.equal(byName["Elephanta Caves"].kind, "Cave");
  assert.equal(byName["Elephanta Caves"].worldHeritage, true);
  assert.equal(
    byName["Elephanta Caves"].image,
    "https://upload.wikimedia.org/wikipedia/commons/thumb/3/3b/Elephanta.jpg/500px-Elephanta.jpg"
  );
  assert.equal(byName["Elephanta Caves"].imagePage, "https://commons.wikimedia.org/wiki/File:Elephanta.jpg");
  assert.equal(byName["Gateway of India"].kind, "Monument");
  assert.equal(byName["Gateway of India"].worldHeritage, false);
  assert.equal(byName["Gateway of India"].description, "arch-monument in Mumbai");
  assert.equal(byName["Hanging Gardens"].id, "Q6");
  assert.ok(!places.some((p) => p.name === "Q5"));
});

test("ranking: the city's landmarks first, famous places further out still listed", () => {
  const ranked = famous._rankFrom(famous._shapeRows(MUMBAI_ROWS), MUMBAI.lat, MUMBAI.lng);
  const names = ranked.map((p) => p.name);

  assert.deepEqual(names.slice(0, 2), ["Elephanta Caves", "Gateway of India"]);
  assert.ok(names.includes("Karla Caves"));
  assert.ok(names.indexOf("Karla Caves") > names.indexOf("Gateway of India"));

  const gateway = ranked.find((p) => p.name === "Gateway of India");
  assert.ok(gateway.distanceKm > 0.5 && gateway.distanceKm < 3, `got ${gateway.distanceKm}`);

  const karla = ranked.find((p) => p.name === "Karla Caves");
  assert.ok(karla.distanceKm > 60 && karla.distanceKm < 80, `got ${karla.distanceKm}`);
});

test("one street can't fill the list: at most three places within 2 km lead", () => {
  // Five famous churches on one street, then a beach and a fort apart.
  const street = [0, 1, 2, 3, 4].map((i) => ({
    id: `C${i}`, name: `Church ${i}`, kind: "Church", lat: 15.5 + i * 0.001, lng: 73.91,
    fame: 50 - i, worldHeritage: false,
  }));
  const apart = [
    { id: "B", name: "Beach", kind: "Beach", lat: 15.55, lng: 73.75, fame: 12, worldHeritage: false },
    { id: "F", name: "Fort", kind: "Fort", lat: 15.49, lng: 73.77, fame: 11, worldHeritage: false },
  ];

  const names = famous._rankFrom([...street, ...apart], 15.5, 73.85, { radiusKm: 60 })
    .map((p) => p.name);

  assert.deepEqual(names, ["Church 0", "Church 1", "Church 2", "Fort", "Beach", "Church 3", "Church 4"]);
});

test("a mix of kinds leads: no more than four places of worship, three of any other kind", () => {
  const at = (i) => ({ lat: 17.3 + i * 0.05, lng: 78.4 });
  const places = [
    ...[0, 1, 2, 3, 4, 5].map((i) => ({
      id: `M${i}`, name: `Mosque ${i}`, kind: i % 2 ? "Mosque" : "Temple",
      fame: 60 - i, worldHeritage: false, ...at(i),
    })),
    { id: "L", name: "Lake", kind: "Lake", fame: 8, worldHeritage: false, ...at(7) },
    { id: "H", name: "HITEC City", kind: "Park", description: "business district in Hyderabad, India",
      fame: 30, worldHeritage: false, ...at(8) },
  ];

  const names = famous._rankFrom(places, 17.3, 78.4).map((p) => p.name);

  assert.deepEqual(names.slice(0, 5), ["Mosque 0", "Mosque 1", "Mosque 2", "Mosque 3", "Lake"]);
  assert.ok(!names.includes("HITEC City"));
});

test("a World Heritage Site with no other kind says so", () => {
  const [csmt] = famous._shapeRows([
    row("Q235884", "Chhatrapati Shivaji Maharaj Terminus", 72.8355, 18.9398, 55, "Q9259"),
  ]);

  assert.equal(csmt.kind, "World Heritage Site");
});

test("distances are measured from where the traveller is, not the area", () => {
  const places = famous._shapeRows(MUMBAI_ROWS);
  const fromChurchgate = famous._rankFrom(places, MUMBAI.lat, MUMBAI.lng);
  const fromLonavala = famous._rankFrom(places, 18.7546, 73.4062);

  const km = (list, name) => list.find((p) => p.name === name).distanceKm;

  assert.ok(km(fromLonavala, "Karla Caves") < 10);
  assert.ok(km(fromChurchgate, "Karla Caves") > 60);
  assert.equal(fromLonavala[0].name, "Karla Caves");
});

test("the query searches around the traveller, longitude first", () => {
  const q = famous._sparqlFor(13.0827, 80.2707);

  assert.match(q, /Point\(80\.2707 13\.0827\)/);
  assert.match(q, /wikibase:radius "120"/);
  assert.match(q, /FILTER\(\?links >= 5\)/);
  assert.match(q, /hint:optimizer "None"/);
  assert.equal(famous._areaKey(13.0827, 80.2707), "famous2:13.1:80.3:120");

  // A state-sized search keeps only better-known places.
  assert.match(famous._sparqlFor(26.9, 73.8, 250), /FILTER\(\?links >= 10\)/);

  // Nothing that is gone: an end date (Babri Masjid), or demolished.
  assert.match(q, /FILTER NOT EXISTS \{ \?item wdt:P576 \?ended \. \}/);
  assert.match(q, /FILTER NOT EXISTS \{ \?item wdt:P5817 wd:Q56556915 \. \}/);
  // Markets and dams are sights.
  assert.match(q, /wd:Q132510/);
  assert.match(q, /wd:Q12323/);
});

test("search text can never break out of the query", () => {
  assert.equal(famous._cleanSearch("  Goa  "), "Goa");
  assert.equal(famous._cleanSearch("Ooty\" } DROP"), "Ooty DROP");
  assert.equal(famous._cleanSearch("a'; } SELECT * {"), "a\\' SELECT");
  assert.equal(famous._cleanSearch("\\'"), "\\'");
  assert.equal(famous._cleanSearch("బాటసారి"), "బాటసారి");
  assert.equal(famous._cleanSearch("x".repeat(100)).length, 60);

  const q = famous._searchSparql(famous._cleanSearch("Coorg's hills"));
  assert.match(q, /mwapi:search 'Coorg\\'s hills'/);
  assert.match(q, /wdt:P17 wd:Q668/);
});

test("a searched place's size sets how far around it to look", () => {
  assert.equal(famous._radiusForArea(undefined), 50); // a landmark
  assert.equal(famous._radiusForArea(36.4e6), 50); // Ooty, 36 km2
  assert.equal(famous._radiusForArea(3702e6), 50); // Goa state
  assert.equal(famous._radiusForArea(10000e6), 90);
  assert.equal(famous._radiusForArea(342239e6), 250); // Rajasthan, capped
});

test("a search match outside India, or without a position, is no match", () => {
  const hit = (lng, lat) => [{
    item: { value: W + "Q1171" },
    itemLabel: { value: "Goa" },
    coord: { value: `Point(${lng} ${lat})` },
    area: { value: "3702000000" },
  }];

  assert.deepEqual(famous._shapeSearch(hit(74.0, 15.4)), {
    id: "Q1171", name: "Goa", lat: 15.4, lng: 74, radiusKm: 50,
  });
  assert.equal(famous._shapeSearch(hit(-0.12, 51.5)), null);
  assert.equal(famous._shapeSearch([]), null);
});

// ------------------------------------------------------------
// The route, with Wikidata faked
// ------------------------------------------------------------

function serve(app) {
  return new Promise((resolve) => {
    const server = app.listen(0, () => resolve(server));
  });
}

// Website checks go through the fake network too: nearby.js opens each
// site itself (connecting only to public addresses), so it's pointed at
// the faked fetch here. test/link-safety.test.js covers the real one.
function checkLinksWithFetch(mod) {
  mod._linkCheck.open = async (url) => {
    const response = await global.fetch(url.toString(), { redirect: "manual" });

    return { status: response.status, location: response.headers.get("location") };
  };
}

// Wikipedia's photo lookup (addWikipediaPhotos), answered apart from
// Wikidata so tests that count Wikidata calls are not thrown off: no
// photos, unless a test brings its own answer.
const noWikipediaPhotos = async () =>
  new Response(JSON.stringify({ query: { pages: [] } }), { status: 200 });

const isPhotoLookup = (url) =>
  String(url).startsWith("https://en.wikipedia.org/w/api.php") && String(url).includes("prop=pageimages");

async function withRoute(fakeFetch, fn, { wikipedia = noWikipediaPhotos } = {}) {
  const realFetch = global.fetch;
  const env = { url: process.env.SUPABASE_URL, key: process.env.SUPABASE_SERVICE_ROLE_KEY };
  delete process.env.SUPABASE_URL;
  delete process.env.SUPABASE_SERVICE_ROLE_KEY;

  // Fresh module state (memory cache, limiter) for each route test.
  delete require.cache[require.resolve("../famous-places.js")];
  const { registerFamousPlaces } = require("../famous-places.js");
  checkLinksWithFetch(require("../nearby.js"));

  const app = express();
  registerFamousPlaces(app);
  const server = await serve(app);
  const base = `http://127.0.0.1:${server.address().port}`;

  global.fetch = (url, opts) =>
    String(url).startsWith(base)
      ? realFetch(url, opts)
      : isPhotoLookup(url)
        ? wikipedia(String(url), opts)
        : fakeFetch(url, opts);

  try {
    await fn(base, realFetch);
  } finally {
    global.fetch = realFetch;
    server.close();
    if (env.url) process.env.SUPABASE_URL = env.url;
    if (env.key) process.env.SUPABASE_SERVICE_ROLE_KEY = env.key;
  }
}

test("route: ranked places for a point in India, from one Wikidata call", async () => {
  let calls = 0;

  await withRoute(
    async (url, opts) => {
      calls++;
      assert.equal(url, "https://query.wikidata.org/sparql");
      assert.match(opts.headers["User-Agent"], /Batasari/);
      return new Response(JSON.stringify({ results: { bindings: MUMBAI_ROWS } }), { status: 200 });
    },
    async (base, get) => {
      const first = await (await get(`${base}/api/places/famous?lat=18.9322&lng=72.8264`)).json();

      assert.equal(first.success, true);
      assert.equal(first.cached, false);
      assert.equal(first.places[0].name, "Elephanta Caves");
      assert.match(first.attribution, /Wikimedia Commons/);

      // Same area: answered from memory, Wikidata not asked again.
      const again = await (await get(`${base}/api/places/famous?lat=18.9301&lng=72.8299`)).json();
      assert.equal(again.cached, true);
      assert.equal(calls, 1);
    }
  );
});

// Around Swarnagiri Temple, near Bhongir: Hyderabad's famous sights
// are 30-45 km away, Bhongir's own a few km.
const SWARNAGIRI = { lat: 17.49381, lng: 78.85106 };
const SWARNAGIRI_ROWS = [
  row("Q20", "Charminar", 78.4747, 17.3616, 51, "Q32815"),
  row("Q21", "Ramoji Film City", 78.6808, 17.2543, 23, "Q194195"),
  row("Q22", "Bhongir Fort", 78.889, 17.5119, 5, "Q1785071"),
  row("Q23", "Yadagirigutta Temple", 78.9455, 17.5865, 7, "Q842402"),
];

test("route: around a picked sight, what is close to it comes first; near you is unchanged", async () => {
  let calls = 0;

  await withRoute(
    async () => {
      calls++;
      return new Response(JSON.stringify({ results: { bindings: SWARNAGIRI_ROWS } }), { status: 200 });
    },
    async (base, get) => {
      const at = `lat=${SWARNAGIRI.lat}&lng=${SWARNAGIRI.lng}`;
      const names = (body) => body.places.map((p) => p.name);

      const nearYou = await (await get(`${base}/api/places/famous?${at}`)).json();
      assert.deepEqual(names(nearYou), ["Charminar", "Ramoji Film City", "Bhongir Fort", "Yadagirigutta Temple"]);

      const around = await (await get(`${base}/api/places/famous?${at}&around=place`)).json();
      assert.equal(around.success, true);
      assert.deepEqual(names(around), ["Bhongir Fort", "Yadagirigutta Temple", "Ramoji Film City", "Charminar"]);
      assert.equal(around.radiusKm, 120);
      assert.equal(around.places[0].distanceKm, 4.5);
      assert.equal(around.places[0].fromYouKm, undefined);

      // Each kept apart: the picked place's list is chosen by closeness.
      assert.equal(calls, 2);
    }
  );
});

test("route: a picked place's list keeps what is close to it, however many better-known places are further off", async () => {
  // 90 of Hyderabad's sights, each better known than Bhongir Fort, all
  // about 42 km from the temple: kept by fame alone, the fort is cut.
  const city = Array.from({ length: 90 }, (_, i) =>
    row(`Q${300 + i}`, `Hyderabad sight ${i + 1}`, 78.4747 + (i % 10) * 0.002, 17.3616 + Math.floor(i / 10) * 0.002, 6 + i, "Q33506")
  );
  const fort = row("Q22", "Bhongir Fort", 78.889, 17.5119, 5, "Q1785071");

  await withRoute(
    async () => new Response(JSON.stringify({ results: { bindings: [...city, fort] } }), { status: 200 }),
    async (base, get) => {
      const at = `lat=${SWARNAGIRI.lat}&lng=${SWARNAGIRI.lng}`;
      const names = (body) => body.places.map((p) => p.name);

      const nearYou = await (await get(`${base}/api/places/famous?${at}`)).json();
      assert.ok(!names(nearYou).includes("Bhongir Fort"));

      const around = await (await get(`${base}/api/places/famous?${at}&around=place`)).json();
      assert.equal(around.places[0].name, "Bhongir Fort");
      assert.equal(around.places[0].distanceKm, 4.5);
    }
  );
});

test("route: outside India and bad input are refused without a lookup", async () => {
  await withRoute(
    async () => assert.fail("must not call Wikidata"),
    async (base, get) => {
      assert.equal((await get(`${base}/api/places/famous?lat=51.5&lng=-0.12`)).status, 400);
      assert.equal((await get(`${base}/api/places/famous?lat=abc&lng=72`)).status, 400);
      assert.equal((await get(`${base}/api/places/famous`)).status, 400);
      assert.equal((await get(`${base}/api/places/famous?q=%22`)).status, 400);
      assert.equal((await get(`${base}/api/places/famous?q=a`)).status, 400);
    }
  );
});

// Rows for a search: Wikidata's search answer, then the sights there.
const GOA_SEARCH = [{
  item: { value: W + "Q1171" },
  itemLabel: { value: "Goa" },
  coord: { value: "Point(74.0 15.4)" },
  area: { value: "3702000000" },
}];

const GOA_ROWS = [
  row("Q10", "Basilica of Bom Jesus", 73.9116, 15.5009, 40, "Q16970", { image: { value: commons("Bom.jpg") } }),
  row("Q10", "Basilica of Bom Jesus", 73.9116, 15.5009, 40, "Q9259"),
  row("Q11", "Aguada Fort", 73.7734, 15.4925, 18, "Q1785071"),
  row("Q12", "Dudhsagar Falls", 74.3144, 15.3144, 30, "Q34038"),
];

test("route: a search finds the place, then its famous sights, with distance from you", async () => {
  const asked = [];

  await withRoute(
    async (url, opts) => {
      const query = decodeURIComponent(String(opts.body).slice("query=".length));
      asked.push(query.includes("EntitySearch") ? "search" : "sights");

      const bindings = query.includes("EntitySearch") ? GOA_SEARCH : GOA_ROWS;
      return new Response(JSON.stringify({ results: { bindings } }), { status: 200 });
    },
    async (base, get) => {
      const body = await (await get(`${base}/api/places/famous?q=goa&lat=17.385&lng=78.4867`)).json();

      assert.equal(body.success, true);
      assert.equal(body.place.name, "Goa");
      assert.equal(body.radiusKm, 50);
      assert.deepEqual(body.places.map((p) => p.name), [
        "Basilica of Bom Jesus", "Dudhsagar Falls", "Aguada Fort",
      ]);
      assert.equal(body.places[0].kind, "Church");
      assert.equal(body.places[0].worldHeritage, true);
      // Hyderabad to Old Goa is about 500 km as the crow flies.
      assert.ok(body.places[0].fromYouKm > 450 && body.places[0].fromYouKm < 560);

      // The same search again is answered from memory.
      await get(`${base}/api/places/famous?q=Goa`);
      assert.deepEqual(asked, ["search", "sights"]);
    }
  );
});

// What Wikidata's type-ahead search returns for "raj" (people and films
// among the places), and which of them are places in India.
const RAJ_MATCHES = [
  { id: "Q2340", label: "Raj", description: "given name" },
  { id: "Q1437", label: "Rajasthan", description: "state in north-western India" },
  { id: "Q312", label: "Raj Kapoor", description: "Indian actor" },
  { id: "Q7285", label: "Rajkot Junction railway station", description: "railway station in Gujarat" },
  { id: "Q200016", label: "Rajkot", description: "city in Gujarat, India" },
  { id: "Q9", label: "Rajgir", description: "city in Bihar, India" },
  { id: "Q8", label: "Rajahmundry", description: "city in Andhra Pradesh, India" },
];

const placeRow = (id, lng, lat, links, area) => ({
  item: { value: W + id },
  coord: { value: `Point(${lng} ${lat})` },
  links: { value: String(links) },
  ...(area ? { area: { value: String(area) } } : {}),
});

const RAJ_PLACES = [
  placeRow("Q1437", 73.84, 26.57, 190, 342239e6),
  // Two area values: one place, two rows.
  placeRow("Q1437", 73.84, 26.57, 190, 342240e6),
  placeRow("Q7285", 70.8, 22.31, 6),
  placeRow("Q200016", 70.78, 22.3, 80, 170e6),
  placeRow("Q9", 85.42, 25.03, 40),
  placeRow("Q8", 81.78, 17.0, 55),
];

const asMatches = (list) => list.map((m) => ({ id: m.id, name: m.label, description: m.description }));

test("suggestions: places in India to pick from, best known first, without stations", () => {
  const places = famous._shapeSuggestions(asMatches(RAJ_MATCHES), RAJ_PLACES);

  assert.deepEqual(places.map((p) => p.name), ["Rajasthan", "Rajkot", "Rajahmundry", "Rajgir"]);
  assert.equal(places[0].radiusKm, 250);
  assert.equal(places[1].description, "city in Gujarat, India");
  assert.equal(places[3].radiusKm, 50);
  assert.ok(!("fame" in places[0]));

  const q = famous._placesAmongSparql(["Q1437", "Q8"]);
  assert.match(q, /VALUES \?item \{ wd:Q1437 wd:Q8 \}/);
  // Only destinations: settlements, administrative areas, islands, sights.
  assert.match(q, /FILTER EXISTS/);
  assert.match(q, /wd:Q486972, wd:Q56061, wd:Q23442, wd:Q842402/);
  // A city's streets (Marine Drive, MG Road), markets and malls too.
  assert.match(q, /wd:Q34442/);
  assert.match(q, /wd:Q132510/);
  assert.match(q, /wd:Q11315/);
  // Never a place that is gone.
  assert.match(q, /FILTER NOT EXISTS \{ \?item wdt:P576 \?ended \. \}/);
  assert.match(q, /FILTER NOT EXISTS \{ \?item wdt:P5817 wd:Q56556915 \. \}/);
  assert.match(famous._placeSparql("Q1437"), /VALUES \?item \{ wd:Q1437 \}/);
});

test("suggestions: a place found by another of its names says that name", () => {
  // Lokesh, 21 Dec 2026: "swarnagiri" offered Kanakagiri with nothing to
  // say why. Wikipedia reached it through its old name, Suvarnagiri.
  const matches = [
    { id: "Q6360392", name: "Kanakagiri", description: "Town/taluk in Karnataka, India", alsoCalled: "Suvarnagiri" },
    // The other name inside the name itself is no news.
    { id: "Q8", name: "Rajahmundry", description: "city in Andhra Pradesh, India", alsoCalled: "Rajahmundry City" },
    { id: "Q9", name: "Rajgir", description: "city in Bihar, India", alsoCalled: "raj" },
  ];
  const rows = [placeRow("Q6360392", 76.4, 15.55, 12), placeRow("Q8", 81.78, 17.0, 55), placeRow("Q9", 85.42, 25.03, 40)];
  const places = famous._shapeSuggestions(matches, rows);

  assert.equal(places.find((p) => p.name === "Kanakagiri").alsoCalled, "Suvarnagiri");
  assert.equal(places.find((p) => p.name === "Rajahmundry").alsoCalled, "Rajahmundry City");
  assert.ok(!("alsoCalled" in places.find((p) => p.name === "Rajgir")));
});

test("suggestions: a city's streets and markets, but no highways", () => {
  const matches = [
    { id: "Q985828", name: "Marine Drive", description: "promenade in Mumbai, India" },
    { id: "Q6466530", name: "Laad Bazaar", description: "market in Hyderabad, India" },
    { id: "Q2", name: "National Highway 44", description: "national highway in India" },
    { id: "Q3", name: "Mumbai-Pune Expressway", description: "expressway in Maharashtra, India" },
  ];
  const rows = [
    placeRow("Q985828", 72.82, 18.94, 20),
    placeRow("Q6466530", 78.47, 17.36, 8),
    placeRow("Q2", 78.5, 17.4, 30),
    placeRow("Q3", 73.5, 18.8, 15),
  ];

  assert.deepEqual(
    famous._shapeSuggestions(matches, rows).map((p) => p.name),
    ["Marine Drive", "Laad Bazaar"]
  );
});

// Both searches faked (Wikipedia's finds nothing unless given pages),
// then the place query.
function fakeWikidata(matches, places, log = [], wikipediaPages = []) {
  return async (url, opts) => {
    const u = String(url);

    if (u.startsWith("https://en.wikipedia.org/w/api.php")) {
      log.push(`wikipedia ${new URL(u).searchParams.get("gpssearch")}`);
      return new Response(JSON.stringify({ query: { pages: wikipediaPages } }), { status: 200 });
    }

    if (u.startsWith("https://www.wikidata.org/w/api.php")) {
      log.push(`wikidata ${new URL(u).searchParams.get("search")}`);
      return new Response(JSON.stringify({ search: matches }), { status: 200 });
    }

    log.push("places");
    return new Response(JSON.stringify({ results: { bindings: places } }), { status: 200 });
  };
}

test("route: suggestions are cached at the edge and limited to real input", async () => {
  const log = [];

  await withRoute(fakeWikidata(RAJ_MATCHES, RAJ_PLACES, log), async (base, get) => {
    const res = await get(`${base}/api/places/suggest?q=raj`);
    const body = await res.json();

    assert.equal(res.status, 200);
    assert.deepEqual(body.places.map((p) => p.id), ["Q1437", "Q200016", "Q8", "Q9"]);
    assert.match(res.headers.get("cache-control"), /s-maxage=86400/);

    await get(`${base}/api/places/suggest?q=RAJ`);
    assert.deepEqual(log.sort(), ["places", "wikidata raj", "wikipedia raj"]);

    assert.equal((await get(`${base}/api/places/suggest?q=r`)).status, 400);
    assert.equal((await get(`${base}/api/places/suggest`)).status, 400);
  });
});

test("route: a name with an apostrophe is searched as typed", async () => {
  const log = [];

  await withRoute(fakeWikidata([], [], log), async (base, get) => {
    const body = await (await get(`${base}/api/places/suggest?q=${encodeURIComponent("Coorg's")}`)).json();

    assert.deepEqual(body.places, []);
    assert.ok(log.includes("wikidata Coorg's"));
    assert.ok(log.includes("wikipedia Coorg's"));
  });
});

test("route: a picked suggestion is looked up by its id", async () => {
  const asked = [];

  await withRoute(
    async (url, opts) => {
      const query = decodeURIComponent(String(opts.body).slice("query=".length));
      asked.push(query.includes("VALUES ?item { wd:Q1171 }") ? "by id" : "sights");

      const bindings = query.includes("VALUES") ? GOA_SEARCH : GOA_ROWS;
      return new Response(JSON.stringify({ results: { bindings } }), { status: 200 });
    },
    async (base, get) => {
      const body = await (await get(`${base}/api/places/famous?id=Q1171`)).json();

      assert.equal(body.place.name, "Goa");
      assert.equal(body.places[0].name, "Basilica of Bom Jesus");
      assert.deepEqual(asked, ["by id", "sights"]);

      assert.equal((await get(`${base}/api/places/famous?id=Q1%20}`)).status, 400);
      assert.equal((await get(`${base}/api/places/famous?id=abc`)).status, 400);
    }
  );
});

test("route: a place that isn't in India is a clear 404", async () => {
  await withRoute(
    async () => new Response(JSON.stringify({ results: { bindings: [] } }), { status: 200 }),
    async (base, get) => {
      const res = await get(`${base}/api/places/famous?q=Atlantis`);
      assert.equal(res.status, 404);
      assert.match((await res.json()).message, /couldn't find/);
    }
  );
});

test("route: Wikidata down and nothing stored gives a clear 502", async () => {
  await withRoute(
    async () => new Response("busy", { status: 503 }),
    async (base, get) => {
      const res = await get(`${base}/api/places/famous?lat=13.08&lng=80.27`);
      assert.equal(res.status, 502);
      assert.match((await res.json()).message, /unavailable/);
    }
  );
});

// ------------------------------------------------------------
// Nearby: a slow or failing map server no longer sinks the lookup
// ------------------------------------------------------------

function fakeServer(handler) {
  return new Promise((resolve) => {
    const server = http.createServer(handler);
    server.listen(0, () => resolve(server));
  });
}

async function withServers(handlers, fn) {
  const servers = await Promise.all(handlers.map(fakeServer));
  const saved = [...nearby._servers];

  nearby._servers.splice(
    0,
    nearby._servers.length,
    ...servers.map((s) => `http://127.0.0.1:${s.address().port}/api/interpreter`)
  );

  try {
    await fn();
  } finally {
    nearby._servers.splice(0, nearby._servers.length, ...saved);
    servers.forEach((s) => s.closeAllConnections?.() || s.close());
  }
}

const answer = (name) => (req, res) =>
  res.end(JSON.stringify({ elements: [{ type: "node", id: 1, lat: 1, lon: 1, tags: { name } }] }));

test("nearby: a server that fails at once hands over to the next straight away", async () => {
  await withServers(
    [(req, res) => { res.statusCode = 429; res.end("busy"); }, answer("from second")],
    async () => {
      const t = Date.now();
      const elements = await nearby._overpass("[out:json];");
      assert.equal(elements[0].tags.name, "from second");
      assert.ok(Date.now() - t < 2000);
    }
  );
});

test("nearby: two servers start together; a third joins after 2 seconds; first answer wins", async () => {
  await withServers(
    [() => {}, () => {}, answer("from third")],
    async () => {
      const t = Date.now();
      const elements = await nearby._overpass("[out:json];");
      const took = Date.now() - t;

      assert.equal(elements[0].tags.name, "from third");
      assert.ok(took >= 1900 && took < 3500, `took ${took} ms`);
    }
  );

  await withServers([() => {}, answer("from second")], async () => {
    const t = Date.now();
    const elements = await nearby._overpass("[out:json];");

    assert.equal(elements[0].tags.name, "from second");
    assert.ok(Date.now() - t < 1000);
  });
});

test("nearby: an overrun reported as a 200 with no places counts as a failure", async () => {
  await withServers(
    [
      (req, res) => res.end(JSON.stringify({ elements: [], remark: "runtime error: Query timed out" })),
      answer("from second"),
    ],
    async () => {
      const elements = await nearby._overpass("[out:json];");
      assert.equal(elements[0].tags.name, "from second");
    }
  );
});

test("nearby: every server failing is reported, not hung on", async () => {
  const fail = (req, res) => { res.statusCode = 504; res.end(); };

  await withServers([fail, fail, fail], async () => {
    await assert.rejects(nearby._overpass("[out:json];"), /504/);
  });
});

// ------------------------------------------------------------
// Nearby route: Sights from Wikidata, location off
// ------------------------------------------------------------

async function withNearby(fakeFetch, fn, { wikipedia = noWikipediaPhotos } = {}) {
  const realFetch = global.fetch;
  const env = { url: process.env.SUPABASE_URL, key: process.env.SUPABASE_SERVICE_ROLE_KEY };
  delete process.env.SUPABASE_URL;
  delete process.env.SUPABASE_SERVICE_ROLE_KEY;

  delete require.cache[require.resolve("../nearby.js")];
  delete require.cache[require.resolve("../famous-places.js")];
  const fresh = require("../nearby.js");
  const { registerNearby } = fresh;
  const { registerFamousPlaces } = require("../famous-places.js");
  checkLinksWithFetch(fresh);

  // Lookups carried on in the background go through the fakes too, and
  // finish before the fakes are taken away: [settle] waits for them.
  const pending = [];
  fresh._background.run = (promise) => {
    pending.push(promise);
    return promise;
  };
  Object.assign(fresh._timing, { backgroundByMs: 3000 });
  const settle = () => Promise.all(pending);

  const app = express();
  registerNearby(app);
  registerFamousPlaces(app);
  const server = await serve(app);
  const base = `http://127.0.0.1:${server.address().port}`;

  global.fetch = (url, opts) =>
    String(url).startsWith(base)
      ? realFetch(url, opts)
      : isPhotoLookup(url)
        ? wikipedia(String(url), opts)
        : fakeFetch(String(url), opts);

  try {
    await fn(base, realFetch, settle);
  } finally {
    await settle();
    global.fetch = realFetch;
    server.close();
    if (env.url) process.env.SUPABASE_URL = env.url;
    if (env.key) process.env.SUPABASE_SERVICE_ROLE_KEY = env.key;
  }
}

const isOverpass = (url) => /interpreter/.test(url);

// Ten Wikipedia sights around Charminar.
const OLD_CITY = [
  row("Q1771696", "Charminar", 78.4746, 17.3616, 51, "Q32815"),
  row("Q536288", "Mecca Masjid", 78.4733, 17.3605, 21, "Q32815"),
  row("Q1864572", "Salar Jung Museum", 78.4803, 17.3714, 26, "Q33506"),
  row("Q2263539", "Falaknuma Palace", 78.4675, 17.331, 17, "Q16560"),
  row("Q3275994", "Hussain Sagar", 78.4739, 17.4222, 19, "Q23397"),
  row("Q4704598", "St Joseph's Cathedral", 78.473, 17.393, 11, "Q16970"),
  row("Q3764957", "Birla Science Museum", 78.4706, 17.4033, 9, "Q33506"),
  row("Q4653501", "State Archaeology Museum", 78.4867, 17.385, 11, "Q33506"),
  row("Q7573247", "Spanish Mosque", 78.4726, 17.4438, 14, "Q32815"),
  row("Q4984164", "Buddha Statue of Hyderabad", 78.475, 17.4156, 11, "Q4989906"),
];

test("nearby route: Sights come from Wikidata alone when there are enough", async () => {
  const asked = [];

  await withNearby(
    async (url) => {
      asked.push(isOverpass(url) ? "map" : "wikidata");
      return new Response(JSON.stringify({ results: { bindings: OLD_CITY } }), { status: 200 });
    },
    async (base, get) => {
      const body = await (await get(`${base}/api/nearby?lat=17.3616&lng=78.4746&category=sights`)).json();

      assert.equal(body.success, true);
      assert.equal(body.places[0].name, "Charminar");
      assert.equal(body.places[0].id, "wikidata/Q1771696");
      assert.ok(body.places[0].distanceM < 100);
      assert.equal(body.attribution, "Places: Wikidata");
      assert.deepEqual(asked, ["wikidata"]);
    }
  );
});

test("nearby route: few Wikipedia sights get the map's places added below", async () => {
  await withNearby(
    async (url) => {
      if (isOverpass(url)) {
        return new Response(JSON.stringify({
          elements: [
            { type: "node", id: 1, lat: 17.1, lon: 78.1, tags: { name: "Village Lake View", tourism: "viewpoint" } },
            { type: "node", id: 2, lat: 17.1, lon: 78.1, tags: { name: "Charminar", tourism: "attraction" } },
          ],
        }), { status: 200 });
      }

      return new Response(JSON.stringify({ results: { bindings: OLD_CITY.slice(0, 1) } }), { status: 200 });
    },
    async (base, get) => {
      const body = await (await get(`${base}/api/nearby?lat=17.36&lng=78.47&category=sights`)).json();

      assert.deepEqual(body.places.map((p) => p.name), ["Charminar", "Village Lake View"]);
      assert.match(body.attribution, /OpenStreetMap/);
    }
  );
});

test("nearby route: location off means places around the network's city, said so", async () => {
  await withNearby(
    async () => new Response(JSON.stringify({ results: { bindings: OLD_CITY } }), { status: 200 }),
    async (base, get) => {
      const headers = {
        "x-vercel-ip-country": "IN",
        "x-vercel-ip-city": "Hyderabad",
        "x-vercel-ip-latitude": "17.385",
        "x-vercel-ip-longitude": "78.4867",
      };

      const near = await (await get(`${base}/api/nearby?category=sights`, { headers })).json();
      assert.equal(near.locatedBy, "network");
      assert.equal(near.around, "Hyderabad");
      assert.ok(near.places.length > 0);

      const famousNear = await (await get(`${base}/api/places/famous`, { headers })).json();
      assert.equal(famousNear.locatedBy, "network");
      assert.equal(famousNear.around, "Hyderabad");

      // Outside India, or no network location at all: ask for location.
      const abroad = await get(`${base}/api/nearby?category=sights`, {
        headers: { ...headers, "x-vercel-ip-country": "US" },
      });
      assert.equal(abroad.status, 400);
      assert.match((await abroad.json()).message, /Turn on location/);
      assert.equal((await get(`${base}/api/places/famous`)).status, 400);
    }
  );
});

const HOSPITALS = [
  {
    item: { value: W + "Q100" }, itemLabel: { value: "Osmania General Hospital" },
    coord: { value: "Point(78.4747 17.3713)" }, type: { value: W + "Q16917" },
    phone: { value: "+91 40 2460 0146" },
  },
  {
    item: { value: W + "Q101" }, itemLabel: { value: "Charminar Police Station" },
    coord: { value: "Point(78.4745 17.3619)" }, type: { value: W + "Q861951" },
  },
];

test("nearby route: Emergency shows Wikidata hospitals and police even when the map fails", async () => {
  await withNearby(
    async (url) => {
      if (isOverpass(url)) return new Response("busy", { status: 504 });
      return new Response(JSON.stringify({ results: { bindings: HOSPITALS } }), { status: 200 });
    },
    async (base, get) => {
      const body = await (await get(`${base}/api/nearby?lat=17.3616&lng=78.4746&category=emergency`)).json();

      assert.equal(body.success, true);
      assert.deepEqual(body.places.map((p) => [p.name, p.kind]), [
        ["Charminar Police Station", "Police"],
        ["Osmania General Hospital", "Hospital"],
      ]);
      assert.equal(body.places[1].phone, "+91 40 2460 0146");
      assert.equal(body.attribution, "Places: Wikidata");
    }
  );
});

test("nearby route: Emergency merges the map's list with Wikidata's, nearest first", async () => {
  await withNearby(
    async (url) => {
      if (isOverpass(url)) {
        return new Response(JSON.stringify({
          elements: [
            { type: "node", id: 7, lat: 17.3617, lon: 78.4747, tags: { name: "Apollo Pharmacy", amenity: "pharmacy" } },
            { type: "node", id: 8, lat: 17.3713, lon: 78.4747, tags: { name: "Osmania General Hospital", amenity: "hospital" } },
          ],
        }), { status: 200 });
      }

      return new Response(JSON.stringify({ results: { bindings: HOSPITALS } }), { status: 200 });
    },
    async (base, get) => {
      const body = await (await get(`${base}/api/nearby?lat=17.3616&lng=78.4746&category=emergency`)).json();

      assert.deepEqual(body.places.map((p) => p.name), [
        "Apollo Pharmacy", "Charminar Police Station", "Osmania General Hospital",
      ]);
      assert.match(body.attribution, /OpenStreetMap/);
    }
  );
});

// ------------------------------------------------------------
// Geoapify, when GEOAPIFY_API_KEY is set
// ------------------------------------------------------------

const GEOAPIFY_FOOD = {
  type: "FeatureCollection",
  features: [
    {
      type: "Feature",
      geometry: { type: "Point", coordinates: [73.8572, 18.5209] },
      properties: {
        name: "Vaishali", lat: 18.5209, lon: 73.8572, place_id: "abc",
        categories: ["catering", "catering.restaurant"],
        opening_hours: "07:00-23:00",
        datasource: { raw: { osm_type: "n", osm_id: 123, phone: "+91 20 2553 1244" } },
      },
    },
    {
      type: "Feature",
      geometry: { type: "Point", coordinates: [73.856, 18.5205] },
      properties: {
        name: "Cafe", lat: 18.5205, lon: 73.856, categories: ["catering.cafe"],
        datasource: { raw: {} },
      },
    },
    {
      type: "Feature",
      geometry: { type: "Point", coordinates: [73.8561, 18.5206] },
      properties: {
        name: "Cafe Goodluck", lat: 18.5206, lon: 73.8561, place_id: "xyz",
        categories: ["catering.cafe"], datasource: { raw: {} },
      },
    },
  ],
};

test("geoapify answers become Nearby places, nearest first, generic names dropped", () => {
  const places = nearby._shapeGeoapify(GEOAPIFY_FOOD, 18.5204, 73.8567);

  assert.deepEqual(places.map((p) => [p.name, p.kind]), [
    ["Cafe Goodluck", "Café"],
    ["Vaishali", "Restaurant"],
  ]);
  assert.equal(places[1].id, "node/123");
  assert.equal(places[1].phone, "+91 20 2553 1244");
  assert.equal(places[1].openingHours, "07:00-23:00");
  assert.equal(places[0].id, "geoapify/xyz");
});

test("nearby route: with a Geoapify key, Food comes from Geoapify, not the map servers", async () => {
  const saved = process.env.GEOAPIFY_API_KEY;
  process.env.GEOAPIFY_API_KEY = "test-key";
  const asked = [];

  try {
    await withNearby(
      async (url) => {
        if (url.startsWith("https://api.geoapify.com/")) {
          const u = new URL(url);
          asked.push(`geoapify ${u.searchParams.get("filter")}`);
          return new Response(JSON.stringify(GEOAPIFY_FOOD), { status: 200 });
        }

        asked.push("other");
        return new Response("no", { status: 500 });
      },
      async (base, get) => {
        const body = await (await get(`${base}/api/nearby?lat=18.5204&lng=73.8567&category=food`)).json();

        assert.equal(body.success, true);
        assert.equal(body.radius, 2000);
        assert.deepEqual(body.places.map((p) => p.name), ["Cafe Goodluck", "Vaishali"]);
        assert.match(body.attribution, /Geoapify/);
        assert.deepEqual(asked, ["geoapify circle:73.8567,18.5204,2000"]);
      }
    );
  } finally {
    if (saved === undefined) delete process.env.GEOAPIFY_API_KEY;
    else process.env.GEOAPIFY_API_KEY = saved;
  }
});

test("route: Wikipedia's search finds the cities; a redirect like Bombay finds Mumbai", async () => {
  const pages = [
    { title: "Mumbai", index: 1, pageprops: { wikibase_item: "Q1156" }, description: "Capital of Maharashtra, India" },
    { title: "Bombay Talkies", index: 2, pageprops: { wikibase_item: "Q4940" }, description: "film studio" },
  ];
  const places = [
    { ...placeRow("Q1156", 72.8775, 19.076, 250, 603e6), itemLabel: { value: "Mumbai" },
      itemDescription: { value: "capital city of Maharashtra, India" } },
  ];

  await withRoute(fakeWikidata([], places, [], pages), async (base, get) => {
    const body = await (await get(`${base}/api/places/suggest?q=bombay`)).json();

    assert.deepEqual(body.places.map((p) => [p.id, p.name, p.description]), [
      ["Q1156", "Mumbai", "capital city of Maharashtra, India"],
    ]);
  });
});

test("route: one search failing still answers from the other", async () => {
  const fake = fakeWikidata(RAJ_MATCHES, RAJ_PLACES);

  await withRoute(
    async (url, opts) =>
      String(url).startsWith("https://en.wikipedia.org/") ? new Response("down", { status: 503 }) : fake(url, opts),
    async (base, get) => {
      const body = await (await get(`${base}/api/places/suggest?q=raj`)).json();
      assert.equal(body.places[0].name, "Rajasthan");
    }
  );
});

test("photos: a place with no Wikidata photo gets its Wikipedia lead photo, asked once", async () => {
  const titlesAsked = [];

  await withRoute(
    async () =>
      new Response(JSON.stringify({ results: { bindings: MUMBAI_ROWS } }), { status: 200 }),
    async (base, get) => {
      const first = await (await get(`${base}/api/places/famous?lat=18.9322&lng=72.8264`)).json();
      const gateway = first.places.find((p) => p.name === "Gateway of India");

      assert.equal(gateway.image, "https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Gateway.jpg/640px-Gateway.jpg");
      assert.equal(gateway.imagePage, "https://en.wikipedia.org/wiki/File:Gateway.jpg");

      // Elephanta already had its Wikidata photo: not asked about.
      assert.ok(!titlesAsked.flat().includes("Elephanta Caves"));

      // Karla Caves has no free photo: still none, and not asked again.
      assert.equal(first.places.find((p) => p.name === "Karla Caves").image, null);

      await get(`${base}/api/places/famous?lat=18.9301&lng=72.8299`);
      assert.equal(titlesAsked.length, 1);
    },
    {
      wikipedia: async (url) => {
        const titles = decodeURIComponent(/titles=([^&]+)/.exec(url)[1]).split("|");
        titlesAsked.push(titles);

        return new Response(JSON.stringify({
          query: {
            pages: [
              {
                title: "Gateway of India",
                pageimage: "Gateway.jpg",
                thumbnail: { source: "https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Gateway.jpg/640px-Gateway.jpg" },
              },
              { title: "Karla Caves" },
            ],
          },
        }), { status: 200 });
      },
    }
  );
});

test("nearby route: See all adds the map's small places even when Wikidata has plenty", async () => {
  const asked = [];

  await withNearby(
    async (url, opts) => {
      if (isOverpass(url)) {
        asked.push("map");
        const query = decodeURIComponent(String(opts.body).slice("data=".length));
        // The small places: lakes, picnic spots, gardens, old temples.
        assert.match(query, /picnic_site/);
        assert.match(query, /out center tags 150/);

        return new Response(JSON.stringify({
          elements: [
            { type: "node", id: 9, lat: 17.36, lon: 78.47, tags: { name: "Secret Hill Viewpoint", tourism: "viewpoint" } },
          ],
        }), { status: 200 });
      }

      asked.push("wikidata");
      return new Response(JSON.stringify({ results: { bindings: OLD_CITY } }), { status: 200 });
    },
    async (base, get) => {
      const all = await (await get(`${base}/api/nearby?lat=17.3616&lng=78.4746&category=sights&more=1`)).json();

      assert.equal(all.places.length, OLD_CITY.length + 1);
      assert.equal(all.places[0].name, "Charminar");
      assert.equal(all.places.at(-1).name, "Secret Hill Viewpoint");
      // Wikidata first, then the map (two map servers start together).
      assert.equal(asked[0], "wikidata");
      assert.ok(asked.includes("map"));

      // The usual list is its own, and still Wikidata's alone.
      const usual = await (await get(`${base}/api/nearby?lat=17.3616&lng=78.4746&category=sights`)).json();
      assert.equal(usual.places.length, OLD_CITY.length);
    }
  );
});

// ------------------------------------------------------------
// Fun (Lokesh, 19 Oct 2026): parks, zoos, go-karting - and each place's
// own website only if it opens
// ------------------------------------------------------------

test("nearby fun: asks the map for each kind exactly, in a box around the place", () => {
  const q = nearby._queryFor("fun", 17.385, 78.4867, 40000);

  assert.match(q, /nwr\["tourism"="theme_park"\]\["name"\]\(17\.0257,78\.1102,17\.7443,78\.8632\);/);
  assert.match(q, /nwr\["sport"="karting"\]/);
  assert.match(q, /nwr\["leisure"="bowling_alley"\]/);
  assert.match(q, /nwr\["amenity"="boat_rental"\]/);
  // A name pattern after an exact tag is cheap: the tag finds the few
  // jetties first ("Boats to Budha Statue").
  assert.match(q, /nwr\["amenity"="ferry_terminal"\]\["name"~"boat",i\]/);
  assert.doesNotMatch(
    q.replace(/\["name"~"boat",i\]/g, ""),
    /~/,
    "no patterns on a kind: they read every tag of a kind"
  );
});

test("nearby fun: Wikidata's big places join the map's, the same place once", () => {
  const map = [
    { id: "way/1", name: "Wonderla amusement park", kind: "Amusement park", lat: 17.2195, lng: 78.629, distanceM: 30000, notable: false, website: null, wikidata: null },
    { id: "way/2", name: "Speed Track", kind: "Go-karting", lat: 17.44, lng: 78.35, distanceM: 15000, notable: false, website: null, wikidata: null },
    { id: "way/3", name: "Nehru Zoological Park", kind: "Zoo", lat: 17.3507, lng: 78.451, distanceM: 5000, notable: true, website: null, wikidata: "Q3348040" },
  ];
  const wikidata = [
    { id: "wikidata/Q1", name: "Wonderla", kind: "Amusement park", lat: 17.2201, lng: 78.6285, distanceM: 30000, notable: true, website: "https://www.wonderla.com/" },
    { id: "wikidata/Q3348040", name: "Hyderabad Zoo", kind: "Zoo", lat: 17.351, lng: 78.4512, distanceM: 5000, notable: true, website: "http://www.hyderabadzoo.in" },
    { id: "wikidata/Q2", name: "Ramoji Film City", kind: "Amusement park", lat: 17.2543, lng: 78.6808, distanceM: 33000, notable: true, website: "https://www.ramojifilmcity.com/" },
  ];

  const places = nearby._mergeFun(map, wikidata);
  const names = places.map((p) => p.name);

  assert.deepEqual(names, ["Nehru Zoological Park", "Speed Track", "Wonderla amusement park", "Ramoji Film City"]);
  assert.equal(places.find((p) => p.name === "Wonderla amusement park").website, "https://www.wonderla.com/");
  assert.equal(places.find((p) => p.name === "Nehru Zoological Park").website, "http://www.hyderabadzoo.in");
});

test("nearby fun: kinds read as people say them", () => {
  const places = nearby._shape([
    { type: "way", id: 1, center: { lat: 17.2, lon: 78.6 }, tags: { name: "Wonderla Hyderabad", tourism: "theme_park" } },
    { type: "way", id: 2, center: { lat: 17.45, lon: 78.35 }, tags: { name: "Speed Track", leisure: "track", sport: "karting" } },
    { type: "node", id: 3, lat: 17.4, lon: 78.4, tags: { name: "Strike Lanes", leisure: "bowling_alley" } },
    { type: "node", id: 4, lat: 17.42, lon: 78.47, tags: { name: "Lake Boats", amenity: "boat_rental" } },
  ], 17.385, 78.4867);

  const kind = (n) => places.find((p) => p.name === n).kind;
  assert.equal(kind("Wonderla Hyderabad"), "Amusement park");
  assert.equal(kind("Speed Track"), "Go-karting");
  assert.equal(kind("Strike Lanes"), "Bowling");
  assert.equal(kind("Lake Boats"), "Boating");
});

test("nearby fun: a WhatsApp number only from a WhatsApp tag, ready for wa.me", () => {
  assert.equal(nearby._whatsappOf({ "contact:whatsapp": "+91 98765 43210" }), "919876543210");
  assert.equal(nearby._whatsappOf({ whatsapp: "09876543210" }), "919876543210");
  assert.equal(nearby._whatsappOf({ "contact:whatsapp": "https://wa.me/919876543210" }), "919876543210");
  assert.equal(nearby._whatsappOf({ "contact:whatsapp": "12345" }), null);
  assert.equal(nearby._whatsappOf({ phone: "+91 98765 43210" }), null);
});

const isSparql = (url) => /query\.wikidata\.org/.test(url);

const WONDERLA_ROW = {
  item: { value: "http://www.wikidata.org/entity/Q7965937" },
  itemLabel: { value: "Wonderla" },
  coord: { value: "Point(78.6285 17.2201)" },
  class: { value: "http://www.wikidata.org/entity/Q194195" },
  site: { value: "https://wonderla.example/" },
};

test("nearby route: Fun keeps a website only if it opens", async () => {
  const checked = [];

  await withNearby(
    async (url) => {
      if (isSparql(url)) {
        return new Response(JSON.stringify({ results: { bindings: [WONDERLA_ROW] } }), { status: 200 });
      }

      if (isOverpass(url)) {
        return new Response(JSON.stringify({
          elements: [
            { type: "way", id: 1, center: { lat: 17.2195, lon: 78.629 },
              tags: { name: "Wonderla Hyderabad", tourism: "theme_park" } },
            { type: "way", id: 2, center: { lat: 17.45, lon: 78.35 },
              tags: { name: "Speed Track", leisure: "track", sport: "karting", website: "https://gone-karts.example/",
                      "contact:whatsapp": "+91 98765 43210" } },
            { type: "node", id: 3, lat: 17.4, lon: 78.4,
              tags: { name: "Strike Lanes", leisure: "bowling_alley", website: "https://slow-bowl.example/" } },
          ],
        }), { status: 200 });
      }

      checked.push(url);
      if (url.includes("wonderla.example")) return new Response("ok", { status: 200 });
      if (url.includes("gone-karts.example")) return new Response("gone", { status: 404 });
      throw new Error("timed out");
    },
    async (base, get) => {
      const body = await (await get(`${base}/api/nearby?lat=17.385&lng=78.4867&category=fun`)).json();
      const place = (n) => body.places.find((p) => p.name === n);

      assert.equal(body.success, true);
      assert.equal(body.partial, undefined);
      assert.equal(body.radius, 40000);
      assert.equal(body.places.length, 3, "Wonderla once, not twice");
      assert.equal(place("Wonderla Hyderabad").website, "https://wonderla.example/", "Wikidata's site, checked");
      assert.equal(place("Speed Track").website, null);
      assert.equal(place("Speed Track").whatsapp, "919876543210");
      assert.equal(place("Strike Lanes").website, null);
      assert.equal(checked.length, 3);
      assert.match(body.attribution, /Wikidata and © OpenStreetMap/);
    }
  );
});

test("nearby route: a busy map still gives Wikidata's parks and zoos, kept a while", async () => {
  let mapAsked = 0;

  await withNearby(
    async (url) => {
      if (isSparql(url)) {
        return new Response(JSON.stringify({ results: { bindings: [WONDERLA_ROW] } }), { status: 200 });
      }

      if (isOverpass(url)) {
        mapAsked++;
        return new Response("busy", { status: 504 });
      }

      return new Response("ok", { status: 200 });
    },
    async (base, get, settle) => {
      const body = await (await get(`${base}/api/nearby?lat=17.385&lng=78.4867&category=fun`)).json();

      assert.equal(body.success, true);
      assert.equal(body.partial, true);
      assert.deepEqual(body.places.map((p) => p.name), ["Wonderla"]);
      assert.equal(body.places[0].kind, "Amusement park");
      assert.equal(body.attribution, "Places: Wikidata");

      // The map is tried once more in the background (still busy). Then
      // the next person nearby gets the list at once, without the map.
      await settle();
      const asked = mapAsked;
      const again = await (await get(`${base}/api/nearby?lat=17.39&lng=78.49&category=fun`)).json();
      assert.equal(again.cached, true);
      assert.equal(again.partial, true);
      assert.equal(mapAsked, asked);
    }
  );
});

// ------------------------------------------------------------
// A place's own website, for its page (Lokesh, 19 Oct 2026)
// ------------------------------------------------------------

test("place links: the official website, only if it opens", async () => {
  const claims = (sites) => new Response(JSON.stringify({ claims: { P856: sites.map((s, i) => ({
    rank: i === 0 ? "normal" : "preferred",
    mainsnak: { datavalue: { value: s } },
  })) } }), { status: 200 });

  await withNearby(
    async (url) => {
      if (url.includes("wbgetclaims") && url.includes("Q100")) return claims(["https://old-zoo.example/", "zoo.example"]);
      if (url.includes("wbgetclaims") && url.includes("Q200")) return claims(["https://gone.example/"]);
      if (url.includes("wbgetclaims")) return claims([]);
      if (url.includes("zoo.example") && !url.includes("old-zoo")) return new Response("ok", { status: 200 });
      return new Response("gone", { status: 404 });
    },
    async (base, get) => {
      const zoo = await (await get(`${base}/api/places/links?id=Q100`)).json();
      assert.equal(zoo.success, true);
      assert.equal(zoo.website, "https://zoo.example/", "the preferred one, and it opens");

      const gone = await (await get(`${base}/api/places/links?id=Q200`)).json();
      assert.equal(gone.website, null, "a site that's gone isn't shown");

      const none = await (await get(`${base}/api/places/links?id=Q300`)).json();
      assert.equal(none.website, null);

      const bad = await get(`${base}/api/places/links?id=Charminar`);
      assert.equal(bad.status, 400);
    }
  );
});

// ------------------------------------------------------------
// Town, and a map place's links by its id (day plans, 19 Oct 2026)
// ------------------------------------------------------------

test("nearby town: cinemas, malls, markets, gyms - each kind exactly", () => {
  const q = nearby._queryFor("town", 17.44, 78.38, 8000);

  assert.match(q, /nwr\["amenity"="cinema"\]\["name"\]/);
  assert.match(q, /nwr\["shop"="mall"\]/);
  assert.match(q, /nwr\["leisure"="fitness_centre"\]/);
  assert.doesNotMatch(q, /~/);

  const places = nearby._shape([
    { type: "node", id: 1, lat: 17.44, lon: 78.38, tags: { name: "Prasads", amenity: "cinema" } },
    { type: "way", id: 2, center: { lat: 17.45, lon: 78.39 }, tags: { name: "Inorbit Mall", shop: "mall" } },
    { type: "node", id: 3, lat: 17.43, lon: 78.37, tags: { name: "Iron Gym", leisure: "fitness_centre" } },
  ], 17.44, 78.38);
  const kind = (n) => places.find((p) => p.name === n).kind;

  assert.equal(kind("Prasads"), "Cinema");
  assert.equal(kind("Inorbit Mall"), "Mall");
  assert.equal(kind("Iron Gym"), "Gym");
});

// Stays: the nearest always in the list (Lokesh's notebook, 20 Dec 2026:
// hotels nearest you, "even 100 m")
// ------------------------------------------------------------

test("nearby stays: three rings, so the closest hotels are never left out", () => {
  const q = nearby._queryFor("stays", 17.4337, 78.5016, 8000);
  const rings = [...q.matchAll(/around:(\d+),17\.4337,78\.5016\);\);out center tags (\d+);/g)]
    .map((m) => [Number(m[1]), Number(m[2])]);

  // 600 m, 2 km and the whole radius, each with its own limit.
  assert.deepEqual(rings, [[600, 50], [2000, 60], [8000, 80]]);
  assert.match(q, /\["tourism"~"\^\(hotel\|guest_house\|hostel\|resort\|motel\)\$"\]\["name"\]/);

  // A smaller search never reaches past its own radius.
  const small = nearby._queryFor("stays", 17.4337, 78.5016, 1500);
  assert.match(small, /around:600,/);
  assert.match(small, /around:1500,[^;]*;\);out center tags 60;/);
  assert.doesNotMatch(small, /around:2000,/);
});

test("nearby stays: nearest first, famous or not; repeats from the rings dropped", () => {
  const lat = 17.4337;
  const lng = 78.5016;
  const famousFar = { type: "node", id: 1, lat: 17.47, lon: 78.53,
    tags: { name: "Grand Palace Hotel", tourism: "hotel", wikidata: "Q1" } };
  const lodge = { type: "node", id: 2, lat: 17.4345, lon: 78.5016, tags: { name: "Station Lodge", tourism: "guest_house" } };
  const inn = { type: "way", id: 3, center: { lat: 17.4400, lon: 78.5016 }, tags: { name: "City Inn", tourism: "hotel" } };

  // The same lodge comes back from the 600 m, 2 km and 8 km rings.
  const elements = [lodge, lodge, inn, famousFar, lodge, inn];
  const stays = nearby._shape(elements, lat, lng, 60, { nearestFirst: true });

  assert.deepEqual(stays.map((p) => p.name), ["Station Lodge", "City Inn", "Grand Palace Hotel"]);
  assert.ok(stays[0].distanceM < 100);

  // Other lists keep the famous place first.
  const usual = nearby._shape(elements, lat, lng);
  assert.equal(usual[0].name, "Grand Palace Hotel");
});

test("nearby stays: one place mapped twice under nearly one name is listed once", () => {
  const lat = 13.6276;
  const lng = 79.4192;
  const stays = nearby._shape([
    // Tirupati station, 20 Dec 2026: the same guest house, 49 m apart.
    { type: "node", id: 1, lat: 13.6305, lon: 79.4192, tags: { name: "Vishnu Nivasam(TTD)", tourism: "guest_house" } },
    { type: "way", id: 2, center: { lat: 13.6309, lon: 79.4194 }, tags: { name: "Vishnu Nivasam", tourism: "guest_house" } },
    // A chain's other hotel across town is another place.
    { type: "node", id: 3, lat: 13.6300, lon: 79.4192, tags: { name: "Hotel Mayura", tourism: "hotel" } },
    { type: "node", id: 4, lat: 13.6500, lon: 79.4192, tags: { name: "Hotel Mayura (Annexe)", tourism: "hotel" } },
  ], lat, lng, 60, { nearestFirst: true });

  assert.deepEqual(stays.map((p) => p.name), ["Hotel Mayura", "Vishnu Nivasam(TTD)", "Hotel Mayura (Annexe)"]);
});

test("ref links: a map place's own website (if it opens) and WhatsApp", async () => {
  await withNearby(
    async (url, opts) => {
      if (isOverpass(url)) {
        const query = decodeURIComponent(String(opts?.body || "")).replace(/^data=/, "");
        if (query.includes("node(123)")) {
          return new Response(JSON.stringify({ elements: [{ type: "node", id: 123,
            tags: { name: "Speed Track", website: "speedtrack.example", "contact:whatsapp": "+91 98765 43210" } }] }), { status: 200 });
        }
        return new Response(JSON.stringify({ elements: [{ type: "way", id: 9,
          tags: { name: "Gone Cafe", website: "https://gone.example/" } }] }), { status: 200 });
      }

      if (url.includes("speedtrack.example")) return new Response("ok", { status: 200 });
      return new Response("gone", { status: 404 });
    },
    async (base, get) => {
      const track = await (await get(`${base}/api/places/ref-links?ref=node/123`)).json();
      assert.equal(track.website, "https://speedtrack.example/");
      assert.equal(track.whatsapp, "919876543210");

      const cafe = await (await get(`${base}/api/places/ref-links?ref=way/9`)).json();
      assert.equal(cafe.website, null);

      const bad = await get(`${base}/api/places/ref-links?ref=https://evil.example`);
      assert.equal(bad.status, 400);
    }
  );
});

// ---------- a rider stuck on a ride: petrol pumps and repair shops ----------

test("nearby: petrol pumps and repair shops, named or not, each one kept", () => {
  assert.equal(nearby.DEFAULT_RADIUS.fuel, 15000);
  assert.equal(nearby.DEFAULT_RADIUS.repair, 15000);

  const at = (id, lat, lng, tags) => ({ type: "node", id, lat, lon: lng, tags });
  const places = nearby._shape(
    [
      at(1, 17.40, 78.50, { amenity: "fuel", brand: "Indian Oil" }),
      at(2, 17.43, 78.52, { amenity: "fuel", brand: "Indian Oil" }),
      at(3, 17.41, 78.49, { amenity: "fuel" }),
      at(4, 17.405, 78.505, { amenity: "fuel", name: "Petrol bunk" }),
      at(5, 17.402, 78.501, { shop: "motorcycle_repair" }),
      at(6, 17.404, 78.503, { shop: "tyres", name: "Sri Sai Puncture Shop" }),
      at(7, 17.406, 78.506, { craft: "mechanic" }),
      // Not on the road: a generic name still means nothing.
      at(8, 17.401, 78.501, { amenity: "restaurant", name: "Restaurant" }),
    ],
    17.40,
    78.50
  );

  const byName = places.map((p) => `${p.name} (${p.kind})`);
  assert.equal(byName.filter((n) => n === "Indian Oil (Petrol pump)").length, 2, "two pumps of one brand");
  assert.ok(byName.includes("Petrol pump (Petrol pump)"), "no name: what it is");
  assert.equal(byName.filter((n) => n.endsWith("(Petrol pump)")).length, 4);
  assert.ok(byName.includes("Bike repair (Bike repair)"));
  assert.ok(byName.includes("Sri Sai Puncture Shop (Tyres & puncture)"));
  assert.ok(byName.includes("Mechanic (Mechanic)"));
  assert.ok(!byName.some((n) => n.startsWith("Restaurant")));
  // Nearest first.
  assert.equal(places[0].distanceM, 0);
});

test("nearby: the map is asked for pumps and repair shops by their tags", () => {
  const fuel = nearby._queryFor("fuel", 17.4, 78.5, 15000);
  const repair = nearby._queryFor("repair", 17.4, 78.5, 15000);

  assert.match(fuel, /"amenity"="fuel"/);
  assert.doesNotMatch(fuel, /"amenity"="fuel"\]\["name"\]/, "unnamed pumps too");
  assert.match(repair, /motorcycle_repair/);
  assert.match(repair, /"craft"="mechanic"/);
});


test("rest stops for riders: only free places - rest areas, pumps, gurudwaras, free toilets, water", () => {
  assert.equal(nearby.DEFAULT_RADIUS.rest, 25000);

  const q = nearby._queryFor("rest", 17.2, 78.6, 25000);
  assert.match(q, /nwr\["highway"="rest_area"\]\(around:25000,17\.2,78\.6\)/);
  assert.match(q, /nwr\["amenity"="fuel"\]\(around:8000,17\.2,78\.6\)/);
  assert.match(q, /\["religion"="sikh"\]\["name"\]\(around:25000/);
  // Toilets only where the map says they're free.
  assert.match(q, /nwr\["amenity"="toilets"\]\["fee"="no"\]\(around:25000/);
  assert.match(q, /node\["amenity"="drinking_water"\]\(around:8000,17\.2,78\.6\)/);
  // Nothing paid is asked for (Lokesh, 13 Dec 2026: "Only free not with money").
  assert.doesNotMatch(q, /hostel|motel|guest_house|"hotel"|dhaba|"services"|shelter|social_facility/);
  // Exact tags only: a pattern on a tag's value is slow on the map server.
  assert.doesNotMatch(q, /\["(highway|tourism|amenity)"~/);
  assert.match(q, /out center tags 150;$/);

  const places = nearby._shape([
    { type: "way", id: 1, center: { lat: 17.21, lon: 78.61 }, tags: { highway: "rest_area", toilets: "yes" } },
    { type: "way", id: 2, center: { lat: 17.3, lon: 78.7 }, tags: { highway: "rest_area" } },
    { type: "node", id: 3, lat: 17.22, lon: 78.62, tags: { amenity: "fuel", brand: "Indian Oil" } },
    { type: "node", id: 4, lat: 17.23, lon: 78.63, tags: { name: "Gurudwara Sahib", amenity: "place_of_worship", religion: "sikh" } },
    { type: "node", id: 5, lat: 17.24, lon: 78.64, tags: { amenity: "toilets", fee: "no", drinking_water: "yes" } },
    { type: "node", id: 6, lat: 17.25, lon: 78.65, tags: { amenity: "drinking_water" } },
    { type: "node", id: 7, lat: 17.26, lon: 78.66, tags: { amenity: "toilets", fee: "yes" } },
  ], 17.2, 78.6);
  const by = Object.fromEntries(places.map((p) => [p.id, p]));

  // Unnamed on the map, still shown by what they are.
  assert.equal(places.filter((p) => p.name === "Highway rest area").length, 2);
  assert.equal(by["node/5"].name, "Free toilet");
  assert.equal(by["node/6"].name, "Drinking water");

  // What each has.
  assert.deepEqual(by["way/1"].offers, ["washroom"]);
  assert.equal(by["way/2"].offers, undefined);
  assert.deepEqual(by["node/3"].offers, ["washroom", "water"]);
  assert.deepEqual(by["node/4"].offers, ["beds_ask", "washroom", "water", "food"]);
  assert.deepEqual(by["node/5"].offers, ["washroom", "water"]);
  assert.deepEqual(by["node/6"].offers, ["water"]);

  // Free, and what for.
  assert.equal(by["node/3"].price.detail, "Free washroom and drinking water");
  assert.equal(by["node/4"].price.detail, "Free langar, water and washroom - often a bed, ask");
  assert.equal(by["node/5"].price.detail, "Free washroom");
  assert.equal(by["way/2"].price.detail, "Free to stop and rest");

  // A paid toilet is marked, and left out of the list.
  assert.equal(by["node/7"].paid, true);
  const free = nearby._freeRestStops(places);
  assert.ok(!free.some((p) => p.id === "node/7"));
  assert.equal(free.length, 6);
});

test("rest stops: free only, from any source, nearest first, a few pumps and taps", () => {
  const keep = (name, kind, more = {}) => nearby._freeRestStops([{ name, kind, distanceM: 100, ...more }]).length === 1;

  // Paid or unknown: never shown.
  assert.equal(keep("Zostel Hyderabad", "Hostel"), false);
  assert.equal(keep("Hotel Punjabi Dhaba", "Dhaba"), false);
  assert.equal(keep("R&B Rest House", "Rest house"), false);
  assert.equal(keep("Food Plaza", "Highway services"), false);
  assert.equal(keep("Sulabh Shauchalaya", "Toilet"), false);
  assert.equal(keep("Highway rest area", "Highway rest area", { price: { amount: 50, label: "₹50", detail: "₹50" } }), false);
  assert.equal(keep("Indian Oil", "Petrol pump", { paid: true }), false);

  // Free.
  assert.equal(keep("Indian Oil", "Petrol pump"), true);
  assert.equal(keep("Highway rest area", "Highway rest area"), true);
  assert.equal(keep("Free toilet", "Free toilet"), true);
  assert.equal(keep("Drinking water", "Drinking water"), true);

  // Free langar only at a real gurudwara, however it's spelled.
  assert.equal(keep("saibaba temple", "Gurudwara"), false);
  assert.equal(keep("Gurudwara Sahib", "Gurudwara"), true);
  assert.equal(keep("Grudwara", "Gurudwara"), true);
  assert.equal(keep("Gurdwara Singh Sabha", "Gurudwara"), true);
  assert.equal(keep("Sri Guru Nanak Darbar", "Gurudwara"), true);
  assert.equal(keep("Shri Ram Mandir", "Temple"), false);

  // A list kept from before (no offers, an old line) gets today's.
  const [old] = nearby._freeRestStops([
    { name: "HP", kind: "Petrol pump", distanceM: 10, price: { amount: 0, label: "Free", detail: "Free toilet and drinking water" } },
  ]);
  assert.deepEqual(old.offers, ["washroom", "water"]);
  assert.equal(old.price.detail, "Free washroom and drinking water");

  // Nearest first; the three nearest pumps and taps, five toilets.
  const at = (kind, n, d) => ({ name: `${kind} ${n}`, kind, distanceM: d });
  const kept = nearby._freeRestStops([
    at("Petrol pump", 1, 900), at("Petrol pump", 2, 300), at("Gurudwara", "Sahib", 5000),
    at("Petrol pump", 3, 100), at("Petrol pump", 4, 2000), at("Petrol pump", 5, 700),
    at("Drinking water", 1, 50), at("Drinking water", 2, 60), at("Drinking water", 3, 70), at("Drinking water", 4, 80),
  ]);
  assert.deepEqual(kept.map((p) => p.name), [
    "Drinking water 1", "Drinking water 2", "Drinking water 3",
    "Petrol pump 3", "Petrol pump 2", "Petrol pump 5", "Gurudwara Sahib",
  ]);

  // What each kind has, and what the map's tags add.
  assert.deepEqual(nearby._restOffersOf({}, "Gurudwara"), ["beds_ask", "washroom", "water", "food"]);
  assert.deepEqual(nearby._restOffersOf({ toilets: "yes", drinking_water: "yes" }, "Highway rest area"), ["washroom", "water"]);
  assert.deepEqual(nearby._restOffersOf({}, "Dhaba"), []);
});

test("rest stops: what a price on the map says, never guessed", () => {
  const price = (tags, kind = null) => nearby._restPriceOf(tags, kind);

  // From the map where it says.
  assert.deepEqual(price({ charge: "150 INR/night" }), { amount: 150, label: "₹150", detail: "₹150 a night" });
  assert.deepEqual(price({ charge: "Rs. 50 per hour" }), { amount: 50, label: "₹50", detail: "₹50 an hour" });
  assert.equal(price({ charge: "free" }).amount, 0);
  assert.equal(price({ fee: "no" }).label, "Free");
  // Another currency, or paid with no amount: not known.
  assert.equal(price({ charge: "10 USD" }), null);
  assert.equal(price({ fee: "yes", amenity: "fuel" }), null);

  // Free for everyone.
  assert.equal(price({ amenity: "fuel" }).detail, "Free washroom and drinking water");
  assert.equal(price({ highway: "rest_area" }).amount, 0);
  assert.equal(price({ amenity: "place_of_worship", religion: "sikh" }, "Gurudwara").amount, 0);

  // Anything else: not guessed.
  assert.equal(price({ tourism: "guest_house" }, "Rest house"), null);
  assert.equal(price({ amenity: "restaurant" }, "Dhaba"), null);
});
