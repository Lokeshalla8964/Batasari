// node --test
//
// Official booking pages (official-booking.js): HMDA's parks get their
// "Book tickets" page wherever they show - Near you's lists, a day plan
// stop's links, a place's page - and only the real park does. The map
// servers, Photon and Wikidata are stood in by local fakes - no network.

const test = require("node:test");
const assert = require("node:assert/strict");
const express = require("express");

const { bookingFor, withBooking } = require("../official-booking.js");

const HMDA = { booking: "https://bpp.hmda.gov.in/book", bookingBy: "HMDA" };

test("HMDA's parks get its booking page, matched by name and by where they are", () => {
  assert.deepEqual(bookingFor({ name: "Lumbini Park", kind: "Park", lat: 17.4097, lng: 78.4728 }), HMDA);
  assert.deepEqual(bookingFor({ name: "NTR Gardens", kind: "Garden", lat: 17.4125, lng: 78.4688 }), HMDA);
  // Kothwalguda's Himayatsagar Eco Hill Park, as the map names it.
  assert.deepEqual(bookingFor({ name: "Eco Park Hyderabad", kind: "Park", lat: 17.3158, lng: 78.3735 }), HMDA);
  assert.deepEqual(bookingFor({ name: "Gandipet Lake park", kind: "Park", lat: 17.3819, lng: 78.3159 }), HMDA);
  // Boating at Lumbini Park is on the same page.
  assert.deepEqual(bookingFor({ name: "Lumbini Park boating", kind: "Boating", lat: 17.41, lng: 78.472 }), HMDA);
  // A day plan's stop: no kind, its name and spot are enough.
  assert.deepEqual(bookingFor({ name: "Sanjeevaiah Park", lat: "17.4320", lng: "78.4758" }), HMDA);
});

test("never the wrong place: another city's park, a station, a restaurant", () => {
  // "Lake View Park" in Bengaluru.
  assert.equal(bookingFor({ name: "Lake View Park", kind: "Park", lat: 12.97, lng: 77.59 }), null);
  // The metro station named after Sanjeevaiah Park, 400 m from it.
  assert.equal(bookingFor({ name: "Sanjeevaiah Park", kind: "Metro station", lat: 17.4357, lng: 78.4764 }), null);
  assert.equal(bookingFor({ name: "Lumbini Park Cafe", kind: "Café", lat: 17.4098, lng: 78.4729 }), null);
  // A different park nearby.
  assert.equal(bookingFor({ name: "Indira Park", kind: "Park", lat: 17.4148, lng: 78.4878 }), null);
  // Nothing to go on.
  assert.equal(bookingFor({ name: "Lumbini Park" }), null);
  assert.equal(bookingFor(null), null);
});

test("a list keeps every place, with the booking page added where there is one", () => {
  const places = withBooking([
    { id: "way/1", name: "Lumbini Park", kind: "Park", lat: 17.4097, lng: 78.4728 },
    { id: "way/2", name: "Indira Park", kind: "Park", lat: 17.4148, lng: 78.4878 },
  ]);

  assert.equal(places.length, 2);
  assert.equal(places[0].booking, HMDA.booking);
  assert.equal(places[0].bookingBy, "HMDA");
  assert.equal(places[1].booking, undefined);
});

// ------------------------------------------------------------
// The routes
// ------------------------------------------------------------

const json = (body) => new Response(JSON.stringify(body), { status: 200 });

function serve(app) {
  return new Promise((resolve) => {
    const server = app.listen(0, () => resolve(server));
  });
}

async function withRoutes(fakeFetch, fn) {
  const realFetch = global.fetch;
  const env = { url: process.env.SUPABASE_URL, key: process.env.SUPABASE_SERVICE_ROLE_KEY };
  delete process.env.SUPABASE_URL;
  delete process.env.SUPABASE_SERVICE_ROLE_KEY;

  delete require.cache[require.resolve("../nearby.js")];
  delete require.cache[require.resolve("../famous-places.js")];
  const fresh = require("../nearby.js");
  const { registerFamousPlaces } = require("../famous-places.js");

  // Website checks through the fake network too (nearby.js opens sites
  // itself; test/link-safety.test.js covers that).
  fresh._linkCheck.open = async (url) => {
    const response = await global.fetch(url.toString(), { redirect: "manual" });

    return { status: response.status, location: response.headers.get("location") };
  };

  Object.assign(fresh._photon, { url: "http://photon.test", afterMs: 300 });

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
    await fn(base, realFetch);
  } finally {
    global.fetch = realFetch;
    server.close();
    if (env.url) process.env.SUPABASE_URL = env.url;
    if (env.key) process.env.SUPABASE_SERVICE_ROLE_KEY = env.key;
  }
}

const W = "http://www.wikidata.org/entity/";
const row = (id, label, lng, lat, cls) => ({
  item: { value: W + id },
  itemLabel: { value: label },
  coord: { value: `Point(${lng} ${lat})` },
  links: { value: "12" },
  article: { value: `https://en.wikipedia.org/wiki/${encodeURIComponent(label)}` },
  class: { value: W + cls },
});

test("Near you: Lumbini Park in Sights has its booking page, and Lake Front Park is added with it", async () => {
  await withRoutes(
    async (url) => {
      if (/interpreter/.test(url)) return new Response("busy", { status: 504 });
      // Wikidata's sights around Hussain Sagar.
      return json({
        results: {
          bindings: [
            row("Q1", "Lumbini Park", 78.4728, 17.4097, "Q22698"),
            row("Q2", "Hussain Sagar", 78.4739, 17.4222, "Q23397"),
          ],
        },
      });
    },
    async (base, get) => {
      const body = await (await get(`${base}/api/nearby?lat=17.415&lng=78.47&category=sights`)).json();
      const byName = Object.fromEntries(body.places.map((p) => [p.name, p]));

      assert.equal(byName["Lumbini Park"].booking, HMDA.booking);
      assert.equal(byName["Lake Front Park"].booking, HMDA.booking);
      assert.equal(byName["Lake Front Park"].kind, "Park");
      assert.equal(byName["Hussain Sagar"].booking, undefined);

      // A park joins Sights, not Temples.
      const temples = await (await get(`${base}/api/nearby?lat=17.415&lng=78.47&category=temples`)).json();
      assert.ok(!temples.places.some((p) => p.name === "Lake Front Park"));
    }
  );
});

test("a day plan's stop: its booking page comes with its links, by map id or Wikidata id", async () => {
  await withRoutes(
    async (url) => {
      // The map place's own tags (ref-links).
      if (/interpreter/.test(url)) {
        return json({ elements: [{ type: "way", id: 7, tags: { name: "Lumbini Park", "contact:whatsapp": "+91 90000 00000" } }] });
      }
      // Wikidata's official website (links): none listed.
      return json({ claims: {} });
    },
    async (base, get) => {
      const where = "name=Lumbini%20Park&lat=17.4097&lng=78.4728";

      const ref = await (await get(`${base}/api/places/ref-links?ref=way/7&${where}`)).json();
      assert.equal(ref.booking, HMDA.booking);
      assert.equal(ref.whatsapp, "919000000000");

      const wiki = await (await get(`${base}/api/places/links?id=Q1&${where}`)).json();
      assert.equal(wiki.booking, HMDA.booking);
      assert.equal(wiki.website, null);

      // No id at all: only the booking page to look for.
      const named = await (await get(`${base}/api/places/links?${where}`)).json();
      assert.equal(named.success, true);
      assert.equal(named.booking, HMDA.booking);

      // Somewhere else: no booking page, whatever the name.
      const elsewhere = await (await get(`${base}/api/places/links?name=Lumbini%20Park&lat=12.97&lng=77.59`)).json();
      assert.equal(elsewhere.booking, undefined);

      // Old apps send no name: as before.
      const old = await (await get(`${base}/api/places/ref-links?ref=way/7`)).json();
      assert.equal(old.booking, undefined);
      assert.equal((await get(`${base}/api/places/links`)).status, 400);
    }
  );
});

test("Where to meet: Lake Front Park is found by name", async () => {
  await withRoutes(
    async () => json({ features: [] }),
    async (base, get) => {
      const body = await (await get(`${base}/api/places/search?q=lake%20front&lat=17.4&lng=78.5`)).json();

      assert.deepEqual(body.places.map((p) => [p.name, p.kind, p.area]), [["Lake Front Park", "Park", "Hyderabad"]]);
    }
  );
});
