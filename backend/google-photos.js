// ============================================================
// PLACE PHOTOS FROM GOOGLE MAPS - ONLY WHEN SET UP
// ============================================================
//
// GET /api/places/photo?name=Pochera%20Falls&lat=19.13&lng=78.41
//
// A photo of a place Wikimedia has none of - a small waterfall, a
// village temple, a lake only locals know - from Google Maps, where
// travellers have posted photos of almost everywhere. Only when
// GOOGLE_PLACES_API_KEY is set in Vercel; without it every request
// answers "not set up" and costs nothing.
//
// COST (India pricing, October 2026)
// ----------------------------------
// Three calls per photo: Text Search asking only for the place's ID
// (free, no limit), Place Details asking only for its photos (35,000 a
// month free), and the photo itself (7,000 a month free, then $2.10
// per 1,000). The ID found for a name is kept - Google allows that - so
// the search is not repeated. A daily cap per server instance is a
// backstop; set a daily quota in Google Cloud as well.
//
// GOOGLE'S RULES
// --------------
// A photo's name may not be stored (it expires), so each photo is asked
// for fresh. The answer carries the photographer's name and link: the
// app shows them, with "Google Maps", wherever the photo is shown.

const { makeStore, readStore, writeStore } = require("./nearby.js");
const { overSharedLimit, clientIp } = require("./rate-limit.js");

const PLACES_API = "https://places.googleapis.com/v1";

const DAILY_CAP = Number(process.env.GOOGLE_PHOTOS_DAILY_CAP) || 300;
const PER_MINUTE_PER_IP = 30;
const TIMEOUT_MS = 8000;

// Searched within about 5 km of the place's position, so "Lake View"
// finds the one in this town and not another state's.
const AREA_DEG = 0.05;

const INDIA = { minLat: 6, maxLat: 37.6, minLng: 68, maxLng: 97.5 };

/// Letters, digits, spaces and . , ' - only, at most 80 characters.
function cleanName(name) {
  return String(name || "")
    .normalize("NFC")
    .replace(/[^\p{L}\p{M}\p{N} .,'-]/gu, " ")
    .replace(/\s+/g, " ")
    .trim()
    .slice(0, 80);
}

async function google(url, key, { method = "GET", fieldMask, body } = {}) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), TIMEOUT_MS);

  try {
    const response = await fetch(url, {
      method,
      headers: {
        "X-Goog-Api-Key": key,
        ...(fieldMask ? { "X-Goog-FieldMask": fieldMask } : {}),
        ...(body ? { "Content-Type": "application/json" } : {}),
      },
      body: body ? JSON.stringify(body) : undefined,
      signal: controller.signal,
    });

    if (!response.ok) throw new Error(`Google Places ${response.status}`);

    return await response.json();
  } finally {
    clearTimeout(timer);
  }
}

/// Google's ID for the place called [name] near [lat], [lng], or "" when
/// it knows none. IDs only: the free kind of search.
async function findPlaceId(key, name, lat, lng) {
  const json = await google(`${PLACES_API}/places:searchText`, key, {
    method: "POST",
    fieldMask: "places.id",
    body: {
      textQuery: name,
      regionCode: "IN",
      pageSize: 1,
      locationRestriction: {
        rectangle: {
          low: { latitude: lat - AREA_DEG, longitude: lng - AREA_DEG },
          high: { latitude: lat + AREA_DEG, longitude: lng + AREA_DEG },
        },
      },
    },
  });

  return json.places?.[0]?.id || "";
}

function registerGooglePhotos(app) {
  const db = makeStore();
  const ids = new Map();
  const perIp = new Map();

  let day = new Date().toISOString().slice(0, 10);
  let usedToday = 0;

  app.get("/api/places/photo", async (req, res) => {
    const key = process.env.GOOGLE_PLACES_API_KEY;

    if (!key) {
      return res.status(404).json({
        success: false,
        configured: false,
        message: "Photos from Google Maps are not set up.",
      });
    }

    const name = cleanName(req.query.name);
    const lat = Number(req.query.lat);
    const lng = Number(req.query.lng);

    if (name.length < 2 || !Number.isFinite(lat) || !Number.isFinite(lng) ||
        lat < INDIA.minLat || lat > INDIA.maxLat || lng < INDIA.minLng || lng > INDIA.maxLng) {
      return res.status(400).json({ success: false, message: "A place name and a position in India are needed." });
    }

    const ip = clientIp(req);
    const minute = Math.floor(Date.now() / 60000);
    const mine = perIp.get(ip);
    const count = mine && mine.minute === minute ? mine.count + 1 : 1;

    perIp.set(ip, { minute, count });
    if (perIp.size > 5000) perIp.clear();

    // This copy's count first (free), then the count across every copy.
    if (count > PER_MINUTE_PER_IP ||
        (await overSharedLimit(db, `places-photo:ip:${ip}`, PER_MINUTE_PER_IP, 60))) {
      return res.status(429).json({ success: false, message: "Too many photos at once. Try again in a minute." });
    }

    const today = new Date().toISOString().slice(0, 10);

    if (today !== day) {
      day = today;
      usedToday = 0;
    }

    // The daily cap holds across every copy of the server, not per copy.
    if (usedToday >= DAILY_CAP ||
        (await overSharedLimit(db, "places-photo:all", DAILY_CAP, 24 * 60 * 60))) {
      return res.status(503).json({ success: false, message: "No more photos today." });
    }

    const idKey = `gplace:${name.toLowerCase()}:${lat.toFixed(2)}:${lng.toFixed(2)}`;

    try {
      let placeId = ids.get(idKey);

      if (placeId === undefined) {
        const stored = await readStore(db, idKey);
        if (stored) placeId = stored.body?.id ?? "";
      }

      if (placeId === undefined) {
        placeId = await findPlaceId(key, name, lat, lng);
        writeStore(db, idKey, { id: placeId });
      }

      ids.set(idKey, placeId);
      if (ids.size > 20000) ids.clear();

      if (!placeId) {
        return res.status(404).json({ success: false, message: "Google Maps has no photo of this place." });
      }

      const details = await google(`${PLACES_API}/places/${encodeURIComponent(placeId)}`, key, {
        fieldMask: "photos",
      });
      const photo = details.photos?.[0];

      if (!photo?.name) {
        return res.status(404).json({ success: false, message: "Google Maps has no photo of this place." });
      }

      const media = await google(
        `${PLACES_API}/${photo.name}/media?maxWidthPx=640&skipHttpRedirect=true`,
        key
      );

      if (!media.photoUri) throw new Error("no photoUri");

      usedToday++;

      const author = photo.authorAttributions?.[0] || {};

      // The browser may keep it a while; no shared cache may.
      res.set("Cache-Control", "private, max-age=3600");

      return res.json({
        success: true,
        image: media.photoUri,
        author: author.displayName || null,
        authorUrl: author.uri || null,
        source: "Google Maps",
      });
    } catch (error) {
      console.error("[photo] Google lookup failed:", error.message);

      return res.status(502).json({ success: false, message: "Couldn't get a photo right now." });
    }
  });
}

module.exports = { registerGooglePhotos, _cleanName: cleanName };
