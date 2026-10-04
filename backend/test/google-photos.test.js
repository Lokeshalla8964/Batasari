// node --test test/google-photos.test.js
//
// Photos from Google Maps (google-photos.js), with Google's servers
// stood in by a local fake - no network, no key.

const test = require("node:test");
const assert = require("node:assert/strict");
const express = require("express");

function serve(app) {
  return new Promise((resolve) => {
    const server = app.listen(0, () => resolve(server));
  });
}

async function withPhotos(key, fakeFetch, fn) {
  const realFetch = global.fetch;
  const env = {
    key: process.env.GOOGLE_PLACES_API_KEY,
    url: process.env.SUPABASE_URL,
    service: process.env.SUPABASE_SERVICE_ROLE_KEY,
  };

  if (key) process.env.GOOGLE_PLACES_API_KEY = key;
  else delete process.env.GOOGLE_PLACES_API_KEY;
  delete process.env.SUPABASE_URL;
  delete process.env.SUPABASE_SERVICE_ROLE_KEY;

  delete require.cache[require.resolve("../google-photos.js")];
  const { registerGooglePhotos } = require("../google-photos.js");

  const app = express();
  registerGooglePhotos(app);
  const server = await serve(app);
  const base = `http://127.0.0.1:${server.address().port}`;

  global.fetch = (url, opts) =>
    String(url).startsWith(base) ? realFetch(url, opts) : fakeFetch(String(url), opts);

  try {
    await fn(base, realFetch);
  } finally {
    global.fetch = realFetch;
    server.close();

    for (const [name, value] of [
      ["GOOGLE_PLACES_API_KEY", env.key],
      ["SUPABASE_URL", env.url],
      ["SUPABASE_SERVICE_ROLE_KEY", env.service],
    ]) {
      if (value === undefined) delete process.env[name];
      else process.env[name] = value;
    }
  }
}

const json = (body, status = 200) => new Response(JSON.stringify(body), { status });

test("without a key: says it is not set up, and asks Google nothing", async () => {
  await withPhotos(
    null,
    async () => assert.fail("must not call Google"),
    async (base, get) => {
      const res = await get(`${base}/api/places/photo?name=Pochera%20Falls&lat=19.13&lng=78.41`);
      const body = await res.json();

      assert.equal(res.status, 404);
      assert.equal(body.configured, false);
    }
  );
});

test("with a key: the place's ID (kept), its first photo, and who took it", async () => {
  const asked = [];

  await withPhotos(
    "test-key",
    async (url, opts) => {
      assert.equal(opts.headers["X-Goog-Api-Key"], "test-key");

      if (url.endsWith("/places:searchText")) {
        asked.push("search");
        // IDs only: the free kind of search.
        assert.equal(opts.headers["X-Goog-FieldMask"], "places.id");

        const body = JSON.parse(opts.body);
        assert.equal(body.textQuery, "Pochera Falls");
        assert.ok(body.locationRestriction.rectangle.low.latitude < 19.13);

        return json({ places: [{ id: "ChIJabc" }] });
      }

      if (url.endsWith("/places/ChIJabc")) {
        asked.push("details");
        assert.equal(opts.headers["X-Goog-FieldMask"], "photos");

        return json({
          photos: [{
            name: "places/ChIJabc/photos/P1",
            authorAttributions: [{ displayName: "Ravi K", uri: "https://maps.google.com/maps/contrib/1" }],
          }],
        });
      }

      if (url.includes("/places/ChIJabc/photos/P1/media")) {
        asked.push("photo");
        assert.match(url, /skipHttpRedirect=true/);

        return json({ photoUri: "https://lh3.googleusercontent.com/p/xyz=w640" });
      }

      assert.fail(`unexpected ${url}`);
    },
    async (base, get) => {
      const first = await (await get(`${base}/api/places/photo?name=Pochera%20Falls&lat=19.13&lng=78.41`)).json();

      assert.equal(first.success, true);
      assert.equal(first.image, "https://lh3.googleusercontent.com/p/xyz=w640");
      assert.equal(first.author, "Ravi K");
      assert.equal(first.source, "Google Maps");

      // Again: the ID is kept, but the photo is asked for fresh -
      // Google does not allow keeping a photo's name.
      await get(`${base}/api/places/photo?name=Pochera%20Falls&lat=19.13&lng=78.41`);
      assert.deepEqual(asked, ["search", "details", "photo", "details", "photo"]);
    }
  );
});

test("with a key: a place Google doesn't know is a plain 404, and bad input a 400", async () => {
  await withPhotos(
    "test-key",
    async (url) => {
      if (url.endsWith("/places:searchText")) return json({});
      assert.fail(`unexpected ${url}`);
    },
    async (base, get) => {
      assert.equal((await get(`${base}/api/places/photo?name=Nowhere%20Lake&lat=19&lng=78`)).status, 404);
      assert.equal((await get(`${base}/api/places/photo?name=X&lat=19&lng=78`)).status, 400);
      assert.equal((await get(`${base}/api/places/photo?name=Big%20Ben&lat=51.5&lng=-0.12`)).status, 400);
    }
  );
});
