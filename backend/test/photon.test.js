// node --test
//
// Photon in Nearby (nearby.js): the quick list when the public map
// servers are slow, Temples, famous temples no free map has yet, and the
// place search for "Where to meet". The map servers, Photon and Wikidata
// are stood in by local fakes - no network.

const test = require("node:test");
const assert = require("node:assert/strict");
const http = require("node:http");
const express = require("express");

const nearby = require("../nearby.js");
const { ADDED_PLACES } = require("../added-places.js");

// Each test starts with Photon and the map servers counted as working.
test.beforeEach(() => {
  nearby._breakers.photon.reset();
  nearby._breakers.map.reset();
});

const PHOTON = "http://photon.test";

function feature(name, key, value, lng, lat, id, extra = {}) {
  return {
    type: "Feature",
    geometry: { type: "Point", coordinates: [lng, lat] },
    properties: { name, osm_key: key, osm_value: value, osm_id: id, osm_type: "N", ...extra },
  };
}

// Around Charminar.
const HERE = { lat: 17.3616, lng: 78.4747 };

const WORSHIP = [
  feature("Bhagyalaxmi Temple", "amenity", "place_of_worship", 78.4748, 17.3617, 1),
  feature("Mecca Masjid", "amenity", "place_of_worship", 78.4733, 17.3605, 2),
  feature("Bethany M.B Church", "amenity", "place_of_worship", 78.48, 17.37, 3),
  feature("Sri Ranganatha Swamy Devalayam", "amenity", "place_of_worship", 78.47, 17.35, 4),
  feature("Shri Digambar Jain Mandir", "amenity", "place_of_worship", 78.46, 17.38, 5),
  feature("Gurudwara Sahib Gowliguda", "amenity", "place_of_worship", 78.48, 17.38, 6),
  feature("Dargah Hazrat Sardar Baig", "amenity", "place_of_worship", 78.47, 17.36, 7),
  // A name that says only what it is.
  feature("Temple", "amenity", "place_of_worship", 78.47, 17.36, 8),
];

test("photon: temples are told apart by name; mosques, churches and dargahs are left out", () => {
  const places = nearby._shapePhoton(WORSHIP, HERE.lat, HERE.lng, { category: "temples" });

  assert.deepEqual(
    places.map((p) => [p.name, p.kind]),
    [
      ["Bhagyalaxmi Temple", "Temple"],
      ["Sri Ranganatha Swamy Devalayam", "Temple"],
      ["Gurudwara Sahib Gowliguda", "Gurudwara"],
      ["Shri Digambar Jain Mandir", "Jain temple"],
    ]
  );
  assert.equal(places[0].id, "node/1");
  assert.equal(places[0].notable, false);
});

test("photon: what a place of worship is, from its name", () => {
  assert.equal(nearby._worshipKind("Jama Masjid Gulbarga"), "Mosque");
  assert.equal(nearby._worshipKind("St Joseph's Cathedral"), "Church");
  assert.equal(nearby._worshipKind("Yadagiri Gutta"), "Temple");
  assert.equal(nearby._worshipKind("Mahabodhi Buddha Vihara"), "Buddhist site");
});

test("photon: food places get their kinds and map ids, nearest first", () => {
  const places = nearby._shapePhoton(
    [
      feature("Hotel Shadab", "amenity", "restaurant", 78.4769, 17.3635, 11),
      feature("Nimrah Cafe", "amenity", "cafe", 78.4748, 17.3618, 12, { osm_type: "W" }),
      feature("Cafe", "amenity", "cafe", 78.4747, 17.3616, 13),
    ],
    HERE.lat,
    HERE.lng
  );

  assert.deepEqual(
    places.map((p) => [p.name, p.kind, p.id]),
    [
      ["Nimrah Cafe", "Café", "way/12"],
      ["Hotel Shadab", "Restaurant", "node/11"],
    ]
  );
});

// ------------------------------------------------------------
// The map servers, or Photon when they're slow
// ------------------------------------------------------------

function fakeServer(handler) {
  return new Promise((resolve) => {
    const server = http.createServer(handler);
    server.listen(0, () => resolve(server));
  });
}

/// The map servers replaced by [handlers], Photon by [photon] (a function
/// of the URL), and photon.afterMs made short.
async function withSources(handlers, photonAnswer, fn) {
  const servers = await Promise.all(handlers.map(fakeServer));
  const savedServers = [...nearby._servers];
  const savedPhoton = { ...nearby._photon };
  const realFetch = global.fetch;
  const asked = { photon: 0 };

  nearby._servers.splice(
    0,
    nearby._servers.length,
    ...servers.map((s) => `http://127.0.0.1:${s.address().port}/api/interpreter`)
  );
  Object.assign(nearby._photon, { url: PHOTON, afterMs: 300 });

  global.fetch = (url, opts) => {
    if (!String(url).startsWith(PHOTON)) return realFetch(url, opts);

    asked.photon++;
    return Promise.resolve(photonAnswer(String(url)));
  };

  try {
    await fn(asked);
  } finally {
    global.fetch = realFetch;
    nearby._servers.splice(0, nearby._servers.length, ...savedServers);
    Object.assign(nearby._photon, savedPhoton);
    servers.forEach((s) => s.closeAllConnections?.() || s.close());
  }
}

const json = (body) => new Response(JSON.stringify(body), { status: 200 });

const FOOD = { features: [feature("Hotel Shadab", "amenity", "restaurant", 78.4769, 17.3635, 11)] };

const mapAnswer = (name) => (req, res) =>
  res.end(JSON.stringify({ elements: [{ type: "node", id: 1, lat: 17.362, lon: 78.475, tags: { name, amenity: "restaurant" } }] }));

test("photon: a silent map gives way to Photon after a moment", async () => {
  await withSources([() => {}, () => {}], () => json(FOOD), async (asked) => {
    const t = Date.now();
    const answer = await nearby._mapOrPhoton("food", HERE.lat, HERE.lng, 2000);
    const took = Date.now() - t;

    assert.equal(answer.from, "photon");
    assert.deepEqual(answer.places.map((p) => p.name), ["Hotel Shadab"]);
    assert.equal(asked.photon, 1);
    assert.ok(took >= 250 && took < 1500, `took ${took} ms`);
  });
});

test("photon: a map that answers quickly is used, and Photon never asked", async () => {
  await withSources([mapAnswer("Paradise Biryani"), () => {}], () => json(FOOD), async (asked) => {
    const answer = await nearby._mapOrPhoton("food", HERE.lat, HERE.lng, 2000);

    assert.equal(answer.from, "map");
    assert.deepEqual(answer.places.map((p) => p.name), ["Paradise Biryani"]);
    assert.equal(asked.photon, 0);
  });
});

test("photon: every map server failing asks Photon at once", async () => {
  const fail = (req, res) => {
    res.statusCode = 504;
    res.end();
  };

  await withSources([fail, fail], () => json(FOOD), async () => {
    const t = Date.now();
    const answer = await nearby._mapOrPhoton("food", HERE.lat, HERE.lng, 2000);

    assert.equal(answer.from, "photon");
    assert.ok(Date.now() - t < 250, "did not wait for the moment");
  });
});

test("photon: finding nothing waits for the map, which may know better", async () => {
  const slowMap = (req, res) => setTimeout(() => mapAnswer("Paradise Biryani")(req, res), 700);

  await withSources([slowMap], () => json({ features: [] }), async (asked) => {
    const answer = await nearby._mapOrPhoton("food", HERE.lat, HERE.lng, 2000);

    assert.equal(answer.from, "map");
    assert.equal(asked.photon, 1);
  });
});

test("photon: failing three times in a row, it and the map rest - not asked, no waiting", async () => {
  const fail = (req, res) => {
    res.statusCode = 504;
    res.end();
  };

  await withSources([fail], () => new Response("too many", { status: 429 }), async (asked) => {
    for (let i = 0; i < 3; i++) {
      await assert.rejects(nearby._mapOrPhoton("food", HERE.lat, HERE.lng, 2000));
    }

    assert.equal(asked.photon, 3);
    assert.equal(nearby._breakers.photon.resting, true);
    assert.equal(nearby._breakers.map.resting, true);

    const t = Date.now();
    await assert.rejects(nearby._mapOrPhoton("food", HERE.lat, HERE.lng, 2000), /not asked/);
    assert.ok(Date.now() - t < 100, "answered at once");
    assert.equal(asked.photon, 3, "Photon not asked again");
  });
});

test("photon: a query it can't handle doesn't count against it; an answer clears the count", async () => {
  const fail = (req, res) => {
    res.statusCode = 504;
    res.end();
  };
  let answers = [400, 400, 400, 503, 503, 200, 503, 503];

  await withSources(
    [fail],
    () => {
      const status = answers.shift();
      return status === 200 ? json(FOOD) : new Response("no", { status });
    },
    async () => {
      for (let i = 0; i < 8; i++) {
        await nearby._mapOrPhoton("food", HERE.lat, HERE.lng, 2000).catch(() => {});
        // The map's failures are not what's tested here.
        nearby._breakers.map.reset();
      }

      assert.equal(nearby._breakers.photon.resting, false);
    }
  );
});

test("photon: both failing is an error, not a hang", async () => {
  const fail = (req, res) => {
    res.statusCode = 504;
    res.end();
  };

  await withSources([fail], () => new Response("down", { status: 503 }), async () => {
    await assert.rejects(nearby._mapOrPhoton("food", HERE.lat, HERE.lng, 2000), /504/);
  });
});

// ------------------------------------------------------------
// Temples: every temple, the famous ones first
// ------------------------------------------------------------

const place = (name, lat, lng, extra = {}) => ({
  id: `node/${name.length}`,
  name,
  kind: "Temple",
  lat,
  lng,
  distanceM: nearby.metresBetween(HERE.lat, HERE.lng, lat, lng),
  notable: false,
  wikidata: null,
  ...extra,
});

test("temples: Wikidata's famous ones are marked or added, and lead the list", () => {
  const fromMap = [
    place("Hanuman Temple", 17.3618, 78.4749),
    place("Sri Venkateswara Swamy Temple", 17.37, 78.48),
  ];

  const fromWikidata = [
    // The same temple, by a shorter name, 300 m off.
    place("Venkateswara Temple", 17.3725, 78.4805, { id: "wikidata/Q1", notable: true, image: "temple.jpg" }),
    place("Birla Mandir", 17.4062, 78.469, { id: "wikidata/Q2", notable: true }),
  ];

  const merged = nearby._mergeTemples(fromMap, fromWikidata, []);

  assert.deepEqual(
    merged.map((p) => [p.name, p.notable]),
    [
      ["Sri Venkateswara Swamy Temple", true],
      ["Birla Mandir", true],
      ["Hanuman Temple", false],
    ]
  );
  assert.equal(merged[0].image, "temple.jpg");
});

function serve(app) {
  return new Promise((resolve) => {
    const server = app.listen(0, () => resolve(server));
  });
}

/// The nearby routes on a local server; [fakeFetch] answers the map
/// servers, Photon and Wikidata.
async function withRoutes(fakeFetch, fn) {
  const realFetch = global.fetch;
  const env = { url: process.env.SUPABASE_URL, key: process.env.SUPABASE_SERVICE_ROLE_KEY };
  delete process.env.SUPABASE_URL;
  delete process.env.SUPABASE_SERVICE_ROLE_KEY;

  delete require.cache[require.resolve("../nearby.js")];
  delete require.cache[require.resolve("../famous-places.js")];
  const fresh = require("../nearby.js");
  const { registerFamousPlaces } = require("../famous-places.js");

  Object.assign(fresh._photon, { url: PHOTON, afterMs: 300 });

  // Lookups carried on in the background go through the fakes too, and
  // finish before the fakes are taken away: [settle] waits for them.
  const pending = [];
  fresh._background.run = (promise) => {
    pending.push(promise);
    return promise;
  };
  Object.assign(fresh._timing, { backgroundByMs: 3000 });
  const settle = () => Promise.all(pending);

  // Website checks through the fake network too (nearby.js opens sites
  // itself; test/link-safety.test.js covers that).
  fresh._linkCheck.open = async (url) => {
    const response = await global.fetch(url.toString(), { redirect: "manual" });

    return { status: response.status, location: response.headers.get("location") };
  };

  const app = express();
  fresh.registerNearby(app);
  registerFamousPlaces(app);
  const server = await serve(app);
  const base = `http://127.0.0.1:${server.address().port}`;

  global.fetch = (url, opts) =>
    String(url).startsWith(base)
      ? realFetch(url, opts)
      : String(url).includes("prop=pageimages")
        ? json({ query: { pages: [] } })
        : fakeFetch(String(url), opts);

  try {
    await fn(base, realFetch, settle, fresh);
  } finally {
    await settle();
    global.fetch = realFetch;
    server.close();
    if (env.url) process.env.SUPABASE_URL = env.url;
    if (env.key) process.env.SUPABASE_SERVICE_ROLE_KEY = env.key;
  }
}

const W = "http://www.wikidata.org/entity/";
const BIRLA_MANDIR = {
  item: { value: W + "Q2" },
  itemLabel: { value: "Birla Mandir" },
  coord: { value: "Point(78.469 17.4062)" },
  links: { value: "20" },
  article: { value: "https://en.wikipedia.org/wiki/Birla_Mandir,_Hyderabad" },
  class: { value: W + "Q842402" },
};

const wd = (id, label, lng, lat, cls) => ({
  item: { value: W + id },
  itemLabel: { value: label },
  coord: { value: `Point(${lng} ${lat})` },
  links: { value: "5" },
  class: { value: W + cls },
});

test("Wikidata temples: mosques, churches and dargahs left out, a Jain temple called one", async () => {
  const famous = require("../famous-places.js");
  const realFetch = global.fetch;
  let query = "";

  global.fetch = async (url, opts) => {
    query = decodeURIComponent(String(opts.body)).replace(/\+/g, " ");

    return json({
      results: {
        bindings: [
          wd("Q2", "Birla Mandir", 78.469, 17.4062, "Q842402"),
          wd("Q2", "Birla Mandir", 78.469, 17.4062, "Q24398318"),
          // A religious building that is also a mosque.
          wd("Q3", "Charminar", 78.4747, 17.3616, "Q24398318"),
          wd("Q3", "Charminar", 78.4747, 17.3616, "Q32815"),
          wd("Q4", "Peddamma temple", 78.4089, 17.4313, "Q24398318"),
          wd("Q5", "Digambar Jain Temple", 78.47, 17.38, "Q2613100"),
          wd("Q5", "Digambar Jain Temple", 78.47, 17.38, "Q44539"),
        ],
      },
    });
  };

  try {
    const temples = await famous.wikidataTemples(HERE.lat, HERE.lng, 15);

    assert.deepEqual(
      temples.map((p) => [p.name, p.kind]).sort(),
      [
        ["Birla Mandir", "Temple"],
        ["Digambar Jain Temple", "Jain temple"],
        ["Peddamma temple", "Place of worship"],
      ]
    );
    assert.ok(temples.every((p) => p.notable && p.id.startsWith("wikidata/")));
    assert.match(query, /wd:Q32815/);
  } finally {
    global.fetch = realFetch;
  }
});

test("temples route: the map too busy, Photon's temples come back, the famous one first", async () => {
  await withRoutes(
    async (url) => {
      if (/interpreter/.test(url)) return new Response("busy", { status: 504 });
      if (url.startsWith(PHOTON)) return json({ features: WORSHIP });
      return json({ results: { bindings: [BIRLA_MANDIR] } });
    },
    async (base, get) => {
      const body = await (await get(`${base}/api/nearby?lat=17.3616&lng=78.4747&category=temples`)).json();

      assert.equal(body.success, true);
      assert.equal(body.lite, true);
      assert.equal(body.places[0].name, "Birla Mandir");
      assert.ok(body.places.some((p) => p.name === "Bhagyalaxmi Temple"));
      assert.ok(!body.places.some((p) => /Masjid|Church|Dargah/.test(p.name)));
      assert.match(body.attribution, /Wikidata and © OpenStreetMap/);
    }
  );
});

// ------------------------------------------------------------
// No waiting on a busy map (Lokesh, 27 Oct 2026: tabs "stuck" for 16
// seconds, showing only after a refresh)
// ------------------------------------------------------------

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

const cafe = (name) => ({
  elements: [{ type: "node", id: 9, lat: 17.362, lon: 78.475, tags: { name, amenity: "cafe" } }],
});

test("nearby route: an old list answers at once, and the background lookup replaces it", async () => {
  let mapAsked = 0;

  await withRoutes(
    async (url) => {
      if (/interpreter/.test(url)) {
        mapAsked++;
        await wait(800);
        return json(cafe("Nimrah Cafe"));
      }

      return json({ features: [] });
    },
    async (base, get, settle, fresh) => {
      // A list for here, eight days old.
      fresh._cache.set(fresh.cacheKey("food", HERE.lat, HERE.lng, 2000), {
        at: Date.now() - 8 * 24 * 60 * 60 * 1000,
        body: {
          category: "food",
          radius: 2000,
          places: [{ id: "node/1", name: "Old Tiffins", kind: "Restaurant", lat: 17.3617, lng: 78.4748, distanceM: 15 }],
          attribution: "© OpenStreetMap contributors",
        },
      });

      const t = Date.now();
      const old = await (await get(`${base}/api/nearby?lat=${HERE.lat}&lng=${HERE.lng}&category=food`)).json();

      assert.ok(Date.now() - t < 500, "did not wait for the map");
      assert.equal(old.stale, true);
      assert.deepEqual(old.places.map((p) => p.name), ["Old Tiffins"]);

      await settle();
      const now = await (await get(`${base}/api/nearby?lat=${HERE.lat}&lng=${HERE.lng}&category=food`)).json();

      assert.equal(now.cached, true);
      assert.equal(now.stale, undefined);
      assert.equal(now.partial, undefined);
      assert.deepEqual(now.places.map((p) => p.name), ["Nimrah Cafe"]);
      assert.ok(mapAsked >= 1);
    }
  );
});

test("nearby route: a busy map doesn't hold up a new area; the full list follows in the background", async () => {
  await withRoutes(
    async (url) => {
      if (/interpreter/.test(url)) {
        await wait(1500);
        return json(cafe("Paradise Biryani"));
      }

      // Photon finds nothing here.
      return json({ features: [] });
    },
    async (base, get, settle, fresh) => {
      fresh._timing.firstAnswerMs = 600;

      const t = Date.now();
      const first = await (await get(`${base}/api/nearby?lat=${HERE.lat}&lng=${HERE.lng}&category=food`)).json();
      const took = Date.now() - t;

      // The map gets a second at least, not the 1.5 it needs.
      assert.ok(took >= 900 && took < 1400, `took ${took} ms`);
      assert.equal(first.success, true);
      assert.equal(first.partial, true);
      assert.deepEqual(first.places, []);

      await settle();
      const then = await (await get(`${base}/api/nearby?lat=${HERE.lat}&lng=${HERE.lng}&category=food`)).json();

      assert.equal(then.cached, true);
      assert.equal(then.partial, undefined);
      assert.deepEqual(then.places.map((p) => p.name), ["Paradise Biryani"]);
    }
  );
});

test("nearby route: a full list is not swapped for one cut short", async () => {
  await withRoutes(
    async (url) => {
      if (/interpreter/.test(url)) return new Response("busy", { status: 504 });

      return json(FOOD);
    },
    async (base, get, settle, fresh) => {
      const key = fresh.cacheKey("food", HERE.lat, HERE.lng, 2000);

      fresh._cache.set(key, {
        at: Date.now() - 8 * 24 * 60 * 60 * 1000,
        body: {
          category: "food",
          radius: 2000,
          places: [{ id: "node/1", name: "Old Tiffins", kind: "Restaurant", lat: 17.3617, lng: 78.4748, distanceM: 15 }],
          attribution: "© OpenStreetMap contributors",
        },
      });

      await get(`${base}/api/nearby?lat=${HERE.lat}&lng=${HERE.lng}&category=food`);
      await settle();

      // Photon's list came back (the map too busy): the old full one
      // stays, now counted as fresh.
      const kept = fresh._cache.get(key);

      assert.deepEqual(kept.body.places.map((p) => p.name), ["Old Tiffins"]);
      assert.ok(Date.now() - kept.at < 5000);
    }
  );
});

test("famous temples no free map has lead Temples and Sights, when within reach", async () => {
  ADDED_PLACES.push({ name: "Test Hill Temple", kind: "Temple", town: "Test Town", lat: 17.37, lng: 78.48 });

  try {
    await withRoutes(
      async (url) => {
        if (/interpreter/.test(url)) return new Response("busy", { status: 504 });
        if (url.startsWith(PHOTON)) return json({ features: WORSHIP });
        return json({ results: { bindings: [BIRLA_MANDIR] } });
      },
      async (base, get) => {
        for (const category of ["temples", "sights"]) {
          const body = await (await get(`${base}/api/nearby?lat=17.3616&lng=78.4747&category=${category}`)).json();

          assert.equal(body.places[0].name, "Test Hill Temple", category);
          assert.equal(body.places[0].notable, true);
        }

        // 30 km away is out of the temples' 15 km.
        const far = await (await get(`${base}/api/nearby?lat=17.63&lng=78.48&category=temples`)).json();
        assert.ok(!far.places.some((p) => p.name === "Test Hill Temple"));
      }
    );
  } finally {
    ADDED_PLACES.pop();
  }
});

// ------------------------------------------------------------
// Where to meet: places in the city by name
// ------------------------------------------------------------

const CHARMINAR_SEARCH = {
  features: [
    feature("Charminar", "historic", "monument", 78.4747, 17.3616, 21, { city: "Hyderabad", district: "Ghansi Bazaar" }),
    // Someone's house: after the places people meet at.
    feature("Charmi's Ganesh Nilayam", "building", "yes", 78.39, 17.48, 27, { city: "Hyderabad" }),
    // A station still being built.
    feature("Charminar (u/c)", "railway", "station", 78.475, 17.364, 28, { city: "Hyderabad" }),
    feature("Charminar Road", "highway", "primary", 78.47, 17.36, 22, { city: "Hyderabad" }),
    feature("Charminar Bus Stop", "highway", "bus_stop", 78.475, 17.362, 23, { city: "Hyderabad" }),
    feature("Charminar Metro Station", "railway", "station", 78.48, 17.36, 24, { city: "Hyderabad" }),
    feature("Charminar Colony", "place", "neighbourhood", 78.5, 17.4, 25, { city: "Hyderabad" }),
    // Far away: another state.
    feature("Charminar Hotel", "amenity", "restaurant", 77.59, 12.97, 26, { city: "Bengaluru" }),
  ],
};

test("search route: places in the city by name, no roads, kept at the edge", async () => {
  const asked = [];

  await withRoutes(
    async (url) => {
      asked.push(url);
      return json(CHARMINAR_SEARCH);
    },
    async (base, get) => {
      const response = await get(`${base}/api/places/search?q=charm&lat=17.4&lng=78.5`);
      const body = await response.json();

      assert.equal(body.success, true);
      assert.deepEqual(
        body.places.map((p) => [p.name, p.kind, p.area]),
        [
          ["Charminar", "Monument", "Ghansi Bazaar, Hyderabad"],
          ["Charminar Metro Station", "Metro station", "Hyderabad"],
          ["Charminar Colony", "Area", "Hyderabad"],
          ["Charmi's Ganesh Nilayam", "Building", "Hyderabad"],
        ]
      );
      assert.match(response.headers.get("cache-control"), /s-maxage=86400/);

      // Photon was asked near the city, kept within about 50 km of it.
      const photonUrl = new URL(asked[0]);
      assert.equal(photonUrl.searchParams.get("q"), "charm");
      assert.equal(photonUrl.searchParams.get("bbox"), "78.050,16.950,78.950,17.850");

      // The same search again comes from memory.
      await get(`${base}/api/places/search?q=Charm&lat=17.4&lng=78.5`);
      assert.equal(asked.length, 1);
    }
  );
});

test("search route: a famous temple no free map has is found by name, first", async () => {
  ADDED_PLACES.push({ name: "Test Hill Temple", kind: "Temple", town: "Test Town", lat: 17.37, lng: 78.48 });

  try {
    await withRoutes(
      async () => json({ features: [feature("Test Hill Colony", "place", "neighbourhood", 78.49, 17.38, 31, { city: "Hyderabad" })] }),
      async (base, get) => {
        const body = await (await get(`${base}/api/places/search?q=test hill&lat=17.4&lng=78.5`)).json();

        assert.deepEqual(
          body.places.map((p) => [p.name, p.kind, p.area]),
          [
            ["Test Hill Temple", "Temple", "Test Town"],
            ["Test Hill Colony", "Area", "Hyderabad"],
          ]
        );

        // Typed in another city, far away: not offered.
        const far = await (await get(`${base}/api/places/search?q=test hill&lat=12.9&lng=77.6`)).json();
        assert.ok(!far.places.some((p) => p.name === "Test Hill Temple"));
      }
    );
  } finally {
    ADDED_PLACES.pop();
  }
});

// Home's search across India (Lokesh, 21 Dec 2026: "It should work like
// chrome showing places"): what Photon gives for "swarnagiri".
const SWARNAGIRI_INDIA = {
  features: [
    feature("Swarnagiri Colony", "place", "suburb", 78.78, 17.45, 51, { city: "Ghatkesar", state: "Telangana", countrycode: "IN" }),
    feature("Swarnagiri Apartments", "landuse", "residential", 74.79, 13.35, 52, { city: "Manipal", state: "Karnataka", countrycode: "IN" }),
    feature("Swarnagiri Maha Viharaya", "amenity", "place_of_worship", 80.77, 6.97, 53, { city: "Nuwara Eliya", state: "Central Province", countrycode: "LK" }),
    feature("Shri Swarnagiri Jain Temple", "amenity", "place_of_worship", 72.62, 25.35, 54, { city: "Jalore", state: "Rajasthan", countrycode: "IN" }),
    // Everyday places: a restaurant near the traveller, another far away.
    feature("Swarnagiri Tiffins", "amenity", "restaurant", 78.5, 17.42, 55, { city: "Hyderabad", state: "Telangana", countrycode: "IN" }),
    feature("Swarnagiri Hotel", "amenity", "restaurant", 77.59, 12.97, 56, { city: "Bengaluru", state: "Karnataka", countrycode: "IN" }),
    // Never: a road and an anganwadi.
    feature("Swarnagiri Road", "highway", "residential", 78.79, 17.46, 57, { city: "Ghatkesar", state: "Telangana", countrycode: "IN" }),
    feature("Swarnagiri-1", "amenity", "childcare", 78.8, 17.47, 58, { city: "Ghatkesar", state: "Telangana", countrycode: "IN" }),
    // Mapped twice: a point and an outline.
    feature("Shri Swarnagiri Jain Temple", "amenity", "place_of_worship", 72.621, 25.351, 59, { city: "Jalore", state: "Rajasthan", countrycode: "IN" }),
  ],
};

test("India search: any place in India by name, Batasari's own first, no roads or shops far away", async () => {
  const asked = [];

  await withRoutes(
    async (url) => {
      asked.push(url);
      return json(SWARNAGIRI_INDIA);
    },
    async (base, get) => {
      const response = await get(`${base}/api/places/search?q=swarnagiri&scope=india&lat=17.43&lng=78.47`);
      const body = await response.json();

      assert.equal(body.success, true);
      assert.deepEqual(
        body.places.map((p) => [p.name, p.kind, p.area, p.state]),
        [
          // On no free map: Batasari's own pin, from his Google Maps link.
          ["Swarnagiri Temple", "Temple", "Bhongir", "Telangana"],
          ["Swarnagiri Colony", "Area", "Ghatkesar", "Telangana"],
          ["Shri Swarnagiri Jain Temple", "Jain temple", "Jalore", "Rajasthan"],
          ["Swarnagiri Tiffins", "Restaurant", "Hyderabad", "Telangana"],
        ]
      );
      assert.equal(body.places[0].lat, 17.49381);
      assert.match(response.headers.get("cache-control"), /s-maxage=86400/);

      // Photon was asked across India, nearer the rough position first.
      const photonUrl = new URL(asked[0]);
      assert.equal(photonUrl.searchParams.get("q"), "swarnagiri");
      assert.equal(photonUrl.searchParams.get("bbox"), "68,6,98,37.5");
      assert.equal(photonUrl.searchParams.get("lat"), "17.4");
      assert.equal(photonUrl.searchParams.get("lon"), "78.5");

      // The same search from the same rough place comes from memory.
      await get(`${base}/api/places/search?q=Swarnagiri&scope=india&lat=17.41&lng=78.49`);
      assert.equal(asked.length, 1);
    }
  );
});

test("India search: with no position (or one abroad), no everyday places, and Photon isn't told one", async () => {
  const asked = [];

  await withRoutes(
    async (url) => {
      asked.push(url);
      return json(SWARNAGIRI_INDIA);
    },
    async (base, get) => {
      for (const where of ["", "&lat=51.5&lng=-0.12"]) {
        const body = await (await get(`${base}/api/places/search?q=swarnagiri&scope=india${where}`)).json();

        assert.deepEqual(body.places.map((p) => p.name), [
          "Swarnagiri Temple", "Swarnagiri Colony", "Shri Swarnagiri Jain Temple",
        ]);
      }

      for (const url of asked) {
        assert.equal(new URL(url).searchParams.get("lat"), null);
      }

      assert.equal(asked.length, 1);
    }
  );
});

// "istakamsherwari": Lokesh's spelling of the temple near Srisailam
// (21 Dec 2026). The map finds nothing by it, and the temple by the
// start of the word.
const ISTAKAMESWARI = {
  features: [
    feature("Istakameswari Temple Road (Jeep Access)", "highway", "track", 78.9558, 16.0676, 61, { county: "Dornala Mandal", state: "Andhra Pradesh", countrycode: "IN" }),
    feature("Sri Istakameswari Devi Temple", "amenity", "place_of_worship", 78.975, 16.0887, 62, { district: "Nekkanti", county: "Dornala Mandal", state: "Andhra Pradesh", countrycode: "IN" }),
    feature("Istana", "landuse", "residential", 75.98, 11.15, 63, { city: "Kondotty", state: "Kerala", countrycode: "IN" }),
  ],
};

test("India search: nothing by that spelling - the places spelt closest, and it says so", async () => {
  const asked = [];
  await withRoutes(
    async (url) => {
      const q = new URL(url).searchParams.get("q");
      asked.push(q);
      return json(q === "istakamsh" ? ISTAKAMESWARI : { features: [] });
    },
    async (base, get) => {
      const body = await (await get(`${base}/api/places/search?q=istakamsherwari&scope=india`)).json();
      assert.equal(body.didYouMean, true);
      assert.deepEqual(
        body.places.map((p) => [p.name, p.kind, p.state]),
        [["Sri Istakameswari Devi Temple", "Temple", "Andhra Pradesh"]]
      );
      assert.deepEqual(asked, ["istakamsherwari", "istakamsh"]);

      // Kept: asked again, the map is not.
      const again = await (await get(`${base}/api/places/search?q=istakamsherwari&scope=india`)).json();
      assert.equal(again.didYouMean, true);
      assert.equal(asked.length, 2);

      // Found as typed: no retry, and no "did you mean".
      const asTyped = await (await get(`${base}/api/places/search?q=istakamsh&scope=india`)).json();
      assert.equal(asTyped.didYouMean, undefined);
      assert.equal(asTyped.places[0].name, "Sri Istakameswari Devi Temple");
      assert.equal(asked.length, 3);

      // Nothing close at all: nothing offered.
      const none = await (await get(`${base}/api/places/search?q=zzqxwvbnmk&scope=india`)).json();
      assert.deepEqual(none.places, []);
      assert.equal(none.didYouMean, undefined);
    }
  );
});

test("spelling: one name spelt different ways is close; another name is not", () => {
  const close = (a, b) => nearby._spelledClose(a, b);
  assert.ok(close("istakamsherwari", "Sri Istakameswari Devi Temple"));
  assert.ok(close("ishta kameswari", "Sri Istakameswari Devi Temple"));
  assert.ok(close("Ishtakameshwari temple", "Sri Istakameswari Devi Temple"));
  assert.ok(close("srisailem", "Srisailam"));
  assert.ok(close("kolanpak", "Kolanupaka"));
  assert.ok(!close("istakamsherwari", "Istana"));
  assert.ok(!close("istakamsherwari", "Istak"));
  assert.ok(!close("srisailem", "Sri Venkateswara Temple"));
  assert.deepEqual(nearby._spellingRetries("istakamsherwari"), ["istakamsh"]);
  assert.deepEqual(nearby._spellingRetries("ishta kameswari"), ["ishtakameswari", "kames"]);
  assert.deepEqual(nearby._spellingRetries("goa"), []);
});

test("search route: too short, or not around a city in India, is refused without a lookup", async () => {
  let asked = 0;

  await withRoutes(
    async () => {
      asked++;
      return json(CHARMINAR_SEARCH);
    },
    async (base, get) => {
      assert.equal((await get(`${base}/api/places/search?q=c&lat=17.4&lng=78.5`)).status, 400);
      assert.equal((await get(`${base}/api/places/search?q=charm&lat=51.5&lng=-0.12`)).status, 400);
      assert.equal((await get(`${base}/api/places/search?q=charm`)).status, 400);
      assert.equal(asked, 0);
    }
  );
});

test("search route: Photon down is a clear 502", async () => {
  await withRoutes(
    async () => new Response("down", { status: 503 }),
    async (base, get) => {
      const response = await get(`${base}/api/places/search?q=charm&lat=17.4&lng=78.5`);

      assert.equal(response.status, 502);
      assert.match((await response.json()).message, /unavailable/);
    }
  );
});

// ------------------------------------------------------------
// Fun when the map is too busy: Photon's places, go-karting by name
// ------------------------------------------------------------

const FUN_NEAREST = {
  features: [
    feature("Wonderla amusement park", "tourism", "theme_park", 78.629, 17.2195, 41),
    feature("Nehru Zoological Park", "tourism", "zoo", 78.451, 17.3507, 42),
  ],
};

const KARTING = {
  features: [
    feature("Pitstop - Go Karting", "leisure", "sports_centre", 78.39, 17.45, 43),
    // Not go-karting, whatever the search matched.
    feature("Karthik Nagar", "place", "suburb", 78.4, 17.44, 44),
    feature("Karthikeya Stores", "shop", "convenience", 78.41, 17.44, 45),
    feature("Go Kart Road", "highway", "residential", 78.42, 17.44, 46),
  ],
};

test("photon fun: the nearest of Fun's kinds, and go-karting found by name - only by name", async () => {
  await withSources([], (url) => {
    if (url.includes("/reverse")) return json(FUN_NEAREST);
    if (/q=(karting|go\+kart|go%20kart)/.test(url)) return json(KARTING);
    return json({ features: [] });
  }, async () => {
    const places = await nearby._photonFun(17.44, 78.38, 40000);

    assert.deepEqual(
      places.map((p) => [p.name, p.kind]),
      [
        ["Pitstop - Go Karting", "Go-karting"],
        ["Nehru Zoological Park", "Zoo"],
        ["Wonderla amusement park", "Amusement park"],
      ]
    );
  });
});

test("Fun route: the map down, Photon's go-karting comes with Wikidata's big parks, kept six hours", async () => {
  await withRoutes(
    async (url) => {
      if (/interpreter/.test(url)) return new Response("busy", { status: 504 });
      if (url.startsWith(PHOTON)) {
        if (url.includes("/reverse")) return json(FUN_NEAREST);
        return json(/q=(karting|go\+kart|go%20kart)/.test(url) ? KARTING : { features: [] });
      }
      // Wikidata's big Fun places: none here.
      return json({ results: { bindings: [] } });
    },
    async (base, get) => {
      const body = await (await get(`${base}/api/nearby?lat=17.44&lng=78.38&category=fun`)).json();

      assert.equal(body.success, true);
      assert.equal(body.partial, true);
      assert.ok(body.places.some((p) => p.name === "Pitstop - Go Karting" && p.kind === "Go-karting"));
      assert.ok(!body.places.some((p) => /Karthik/.test(p.name)));
      assert.match(body.attribution, /OpenStreetMap/);
    }
  );
});

test("photon fun: a boat ride mapped as a jetty is Boating; a commuter ferry is not", async () => {
  const BOATS = {
    features: [
      feature("Boats to Budha Statue", "amenity", "ferry_terminal", 78.4737, 17.4153, 47),
      feature("Over head water tank", "amenity", "ferry_terminal", 78.48, 17.42, 48),
    ],
  };

  await withSources([], (url) => json(/q=boat/.test(url) ? BOATS : { features: [] }), async () => {
    const places = await nearby._photonFun(17.39, 78.49, 40000);

    assert.deepEqual(places.map((p) => [p.name, p.kind]), [["Boats to Budha Statue", "Boating"]]);
  });

  // The map query asks for them too.
  assert.match(nearby._queryFor("fun", 17.39, 78.49, 40000), /ferry_terminal"\]\["name"~"boat",i\]/);
});
