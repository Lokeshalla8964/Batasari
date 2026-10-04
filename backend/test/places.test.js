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
    "https://commons.wikimedia.org/wiki/Special:FilePath/Elephanta.jpg?width=640"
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
  assert.equal(famous._areaKey(13.0827, 80.2707), "famous:13.1:80.3:120");

  // A state-sized search keeps only better-known places.
  assert.match(famous._sparqlFor(26.9, 73.8, 250), /FILTER\(\?links >= 10\)/);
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

async function withRoute(fakeFetch, fn) {
  const realFetch = global.fetch;
  const env = { url: process.env.SUPABASE_URL, key: process.env.SUPABASE_SERVICE_ROLE_KEY };
  delete process.env.SUPABASE_URL;
  delete process.env.SUPABASE_SERVICE_ROLE_KEY;

  // Fresh module state (memory cache, limiter) for each route test.
  delete require.cache[require.resolve("../famous-places.js")];
  const { registerFamousPlaces } = require("../famous-places.js");

  const app = express();
  registerFamousPlaces(app);
  const server = await serve(app);
  const base = `http://127.0.0.1:${server.address().port}`;

  global.fetch = (url, opts) =>
    String(url).startsWith(base) ? realFetch(url, opts) : fakeFetch(url, opts);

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

const suggestRow = (id, name, desc, lng, lat, area) => ({
  item: { value: W + id },
  itemLabel: { value: name },
  itemDescription: { value: desc },
  coord: { value: `Point(${lng} ${lat})` },
  ...(area ? { area: { value: String(area) } } : {}),
});

const RAJ = [
  suggestRow("Q1437", "Rajasthan", "state of India", 73.84, 26.57, 342239e6),
  // Two area values: one place, two rows.
  suggestRow("Q1437", "Rajasthan", "state of India", 73.84, 26.57, 342240e6),
  suggestRow("Q200016", "Rajkot", "city in Gujarat, India", 70.78, 22.3, 170e6),
  suggestRow("Q7285", "Rajkot Junction railway station", "railway station in Gujarat", 70.8, 22.31),
  suggestRow("Q1", "Q1", null, 70.8, 22.31),
  suggestRow("Q9", "Rajgir", "city in Bihar, India", 85.42, 25.03),
];

test("suggestions: places in India to pick from, in search order, without stations", () => {
  const places = famous._shapeSuggestions(RAJ);

  assert.deepEqual(places.map((p) => p.name), ["Rajasthan", "Rajkot", "Rajgir"]);
  assert.equal(places[0].radiusKm, 250);
  assert.equal(places[1].description, "city in Gujarat, India");
  assert.equal(places[2].radiusKm, 50);

  const q = famous._suggestSparql(famous._cleanSearch("raj"));
  assert.match(q, /mwapi:search 'raj'/);
  assert.match(q, /mwapi:limit "50"/);
  assert.match(famous._placeSparql("Q1437"), /VALUES \?item \{ wd:Q1437 \}/);
});

test("route: suggestions are cached at the edge and limited to real input", async () => {
  let calls = 0;

  await withRoute(
    async () => {
      calls++;
      return new Response(JSON.stringify({ results: { bindings: RAJ } }), { status: 200 });
    },
    async (base, get) => {
      const res = await get(`${base}/api/places/suggest?q=raj`);
      const body = await res.json();

      assert.equal(res.status, 200);
      assert.deepEqual(body.places.map((p) => p.id), ["Q1437", "Q200016", "Q9"]);
      assert.match(res.headers.get("cache-control"), /s-maxage=86400/);

      await get(`${base}/api/places/suggest?q=RAJ`);
      assert.equal(calls, 1);

      assert.equal((await get(`${base}/api/places/suggest?q=r`)).status, 400);
      assert.equal((await get(`${base}/api/places/suggest`)).status, 400);
    }
  );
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

test("nearby: a slow server gets company after 7 seconds, first answer wins", async () => {
  await withServers(
    [() => {}, answer("from second")],
    async () => {
      const t = Date.now();
      const elements = await nearby._overpass("[out:json];");
      const took = Date.now() - t;

      assert.equal(elements[0].tags.name, "from second");
      assert.ok(took >= 6900 && took < 9000, `took ${took} ms`);
    }
  );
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
