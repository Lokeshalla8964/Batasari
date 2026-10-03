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
  assert.match(q, /hint:optimizer "None"/);
  assert.equal(famous._areaKey(13.0827, 80.2707), "famous:13.1:80.3");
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
