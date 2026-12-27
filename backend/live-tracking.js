// ============================================================
// LIVE TRAINS AND BUSES
//   GET /api/live/train/:number
//   GET /api/live/buses?fromLat=&fromLng=&toLat=&toLng=
//   GET /api/live/bus/:plate
// ============================================================
//
// Lokesh, 22 Dec 2026: "We just show them in our app ... they will show
// live like we use their api key and show them in our app" - where a
// train or a bus is right now, inside Batasari, from free sources.
//
// TRAINS - RailRadar's live running status, GET /v1/trains/{n}/live,
// with the key the train list already uses (RAILRADAR_API_KEY). Read on
// railradar.in on 22 Dec 2026: the free plan gives 500 requests a month
// and 30 a minute, counts every request whatever its answer, and is for
// "Non-commercial use". So:
//   - one train's answer is kept for 3 minutes, and Vercel's edge gives
//     the same answer to everyone who asks in that time;
//   - when RailRadar says fewer than KEEP_FOR_LISTS requests are left
//     this month, live status stops asking for a while, so the train
//     list keeps working. The app then shows other sites instead.
//
// BUSES - APSRTC's buses, from reclaim.city's open GTFS-Realtime feed
// (maps.reclaim.city/apsrtc/rt; ODbL 1.0, "Please credit reclaim.city"),
// the data findmybus.live shows. reclaim.city builds it from the public
// APSRTC Live Track app: unofficial, and Andhra Pradesh's APSRTC only.
// Each bus on the road comes with its position, a few minutes old, and
// the time it is expected at every stop still ahead. The feed is read
// at most every 30 seconds by each copy of this server; the stop,
// service and route names (github.com/reclaimchennai/apsrtc) once a day.
//
// Nothing is guessed: a train RailRadar has no live report for says so,
// a bus not seen for 20 minutes is left out, and a feed that has
// stopped says it has.

const { memoryLimiter, clientIp } = require("./rate-limit");

const RAILRADAR = "https://api.railradar.in/v1";
const FEED = "https://maps.reclaim.city/apsrtc/rt";
const FILES = "https://raw.githubusercontent.com/reclaimchennai/apsrtc/main/data/gtfs";

const MINUTE = 60 * 1000;
const HOUR = 60 * MINUTE;

const TRAIN_KEEP = { live: 3 * MINUTE, notRunning: 30 * MINUTE, unknown: 24 * HOUR };
const KEEP_FOR_LISTS = 60;
const PAUSE_MS = 6 * HOUR;

const FEED_KEEP_MS = 30 * 1000;
const FILES_KEEP_MS = 24 * HOUR;
const FEED_STOPPED_S = 15 * 60;
const BUS_LOST_S = 20 * 60;

/// How far from a city's middle its bus stops are looked for: Hyderabad's
/// run from LB Nagar to the airport. Less for two towns close together.
const NEAR_KM = 20;
const MAX_BUSES = 25;

/// Faster than this between two stops, straight line, and the data is wrong.
const MAX_KMH = 90;

const trainLimited = memoryLimiter(10 * MINUTE, 40);
const busLimited = memoryLimiter(10 * MINUTE, 80);

let clock = () => Date.now();

const numberOr = (value, otherwise = null) => {
  const n = Number(value);
  return value === null || value === undefined || value === "" || !Number.isFinite(n) ? otherwise : n;
};

// ============================================================
// TRAINS
// ============================================================

const trainAnswers = new Map();
const trainAsking = new Map();
let pausedUntil = 0;

function keepAnswer(number, answer, keepMs) {
  if (keepMs > 0) {
    trainAnswers.set(number, { until: clock() + keepMs, answer });
    if (trainAnswers.size > 500) trainAnswers.delete(trainAnswers.keys().next().value);
  }
  return answer;
}

function place(station) {
  return station?.code ? { code: station.code, name: station.name || station.code } : null;
}

/// RailRadar's live answer, cut down to what the app shows. Times stay
/// as RailRadar gives them (ISO, India time).
function trainAnswer(data) {
  const train = data.train || {};
  const here = data.currentLocation;

  const stops = (Array.isArray(data.route) ? data.route : [])
    .filter((s) => s && s.isHalt !== false && s.stationCode)
    .sort((a, b) => (a.sequence ?? 0) - (b.sequence ?? 0))
    .map((s) => ({
      code: s.stationCode,
      name: s.stationName || s.stationCode,
      day: numberOr(s.arrivalDay ?? s.departureDay),
      arrives: s.scheduledArrival || null,
      departs: s.scheduledDeparture || null,
      expectedArrival: s.actualArrival || null,
      expectedDeparture: s.actualDeparture || null,
      // Reported by a live source, not worked out ahead of time.
      reported: s.provenance === "observed",
      delayMinutes: numberOr(s.delayArrival ?? s.delayDeparture),
      state: s.status || null,
      platform: s.platform ? String(s.platform) : null,
      lat: numberOr(s.lat),
      lng: numberOr(s.lng),
    }));

  return {
    success: true,
    train: {
      number: String(data.trainNumber || train.number || ""),
      name: data.trainName || train.name || "",
      from: place(train.source),
      to: place(train.destination),
    },
    run: data.startDate || null,
    status: data.status || null,
    live: data.isLive === true,
    delayMinutes: numberOr(data.delayMinutes),
    updatedAt: data.lastUpdatedAt || null,
    now: here
      ? {
          code: here.stationCode || null,
          name: here.stationName || here.stationCode || null,
          state: here.status || null,
          lat: numberOr(here.coordinates?.lat),
          lng: numberOr(here.coordinates?.lng),
          speedKmh: numberOr(here.speedKmh),
          kmSince: numberOr(here.distanceFromLastStationKm),
        }
      : null,
    next: data.nextHalt?.stationCode
      ? { code: data.nextHalt.stationCode, name: data.nextHalt.stationName || data.nextHalt.stationCode }
      : null,
    stops,
    notices: (Array.isArray(data.exceptions) ? data.exceptions : [])
      .map((e) => String(e?.message || "").replace(/^\s*\[|\]\s*$/g, "").trim())
      .filter(Boolean),
    source: { name: "RailRadar", url: "https://railradar.in" },
    readAt: new Date(clock()).toISOString(),
  };
}

async function askRailRadar(number) {
  const key = process.env.RAILRADAR_API_KEY;
  if (!key) return { status: 503, body: { success: false, reason: "unavailable" } };
  if (clock() < pausedUntil) return { status: 503, body: { success: false, reason: "busy" } };

  let response;
  try {
    response = await fetch(`${RAILRADAR}/trains/${number}/live?haltsOnly=true&includeCoordinates=true`, {
      headers: { Authorization: `Bearer ${key}`, Accept: "application/json" },
      signal: AbortSignal.timeout(12000),
    });
  } catch (error) {
    console.warn("[live-train] RailRadar could not be reached:", error.message);
    return { status: 502, body: { success: false, reason: "unavailable" } };
  }

  const monthLeft = numberOr(response.headers?.get?.("x-ratelimit-remaining-month"));
  const body = await response.json().catch(() => null);

  if (monthLeft !== null && monthLeft < KEEP_FOR_LISTS) {
    pausedUntil = clock() + PAUSE_MS;
    console.warn(`[live-train] ${monthLeft} RailRadar requests left this month: live status paused.`);
  }

  if (response.status === 429) {
    if (clock() >= pausedUntil) pausedUntil = clock() + MINUTE;
    return { status: 503, body: { success: false, reason: "busy" } };
  }

  if (response.status === 404) {
    return keepAnswer(
      number,
      { status: 404, body: { success: false, reason: "unknown-train" } },
      TRAIN_KEEP.unknown,
    );
  }

  if (response.status === 422 && body?.error?.code === "TRAIN_NOT_RUNNING") {
    const runs = (body.error.details?.candidates || [])
      .filter((r) => r?.journeyDate)
      .map((r) => ({
        date: r.journeyDate,
        phase: r.phase || null,
        delayMinutes: numberOr(r.delayMinutes),
      }));
    return keepAnswer(
      number,
      { status: 200, body: { success: false, reason: "not-running", runs } },
      TRAIN_KEEP.notRunning,
    );
  }

  if (!response.ok || body?.success !== true || !body.data) {
    console.warn(`[live-train] RailRadar answered ${response.status} for ${number}`);
    return { status: 502, body: { success: false, reason: "unavailable" } };
  }

  return keepAnswer(number, { status: 200, body: trainAnswer(body.data) }, TRAIN_KEEP.live);
}

/// One train's live answer: the kept one, or RailRadar asked once
/// however many people ask at the same moment.
async function trainLive(number) {
  const kept = trainAnswers.get(number);
  if (kept && clock() < kept.until) return kept.answer;

  if (!trainAsking.has(number)) {
    trainAsking.set(
      number,
      askRailRadar(number).finally(() => trainAsking.delete(number)),
    );
  }
  return trainAsking.get(number);
}

// ============================================================
// BUSES
// ============================================================

let stops = null;
let trips = null;
let routes = null;
let filesReadAt = 0;
let filesLoading = null;

let feed = null;
let feedReadAt = 0;
let feedLoading = null;

/// Rows of a GTFS text file, one object each. Quoted fields allowed.
function csvRows(text) {
  const lines = text.replace(/^\uFEFF/, "").split(/\r?\n/);
  const cells = (line) => {
    if (!line.includes('"')) return line.split(",");
    const out = [];
    let cell = "";
    let quoted = false;
    for (let i = 0; i < line.length; i++) {
      const c = line[i];
      if (quoted) {
        if (c === '"' && line[i + 1] === '"') {
          cell += '"';
          i++;
        } else if (c === '"') quoted = false;
        else cell += c;
      } else if (c === '"') quoted = true;
      else if (c === ",") {
        out.push(cell);
        cell = "";
      } else cell += c;
    }
    out.push(cell);
    return out;
  };

  const header = cells(lines[0] || "").map((h) => h.trim());
  const rows = [];
  for (const line of lines.slice(1)) {
    if (!line) continue;
    const values = cells(line);
    const row = {};
    header.forEach((name, i) => (row[name] = (values[i] ?? "").trim()));
    rows.push(row);
  }
  return rows;
}

/// "Green Saptagiri(2+2 Ac Ev)" -> "Green Saptagiri (2+2 AC EV)"; the
/// feed's "Other" says nothing, so it isn't shown.
function busKind(raw) {
  const kind = String(raw || "").trim();
  if (!kind || /^(other|parking)$/i.test(kind)) return null;
  return kind
    .replace(/(\S)\(/g, "$1 (")
    .replace(/\bAc\b/g, "AC")
    .replace(/\bEv\b/g, "EV");
}

async function getText(url) {
  const response = await fetch(url, { signal: AbortSignal.timeout(20000) });
  if (!response.ok) throw new Error(`${response.status} from ${url}`);
  return response.text();
}

async function loadFiles() {
  if (stops && clock() - filesReadAt < FILES_KEEP_MS) return;

  filesLoading ??= (async () => {
    const [stopText, tripText, routeText] = await Promise.all([
      getText(`${FILES}/stops.txt`),
      getText(`${FILES}/trips.txt`),
      getText(`${FILES}/routes.txt`),
    ]);

    const stopMap = new Map();
    for (const s of csvRows(stopText)) {
      const lat = numberOr(s.stop_lat);
      const lng = numberOr(s.stop_lon);
      if (s.stop_id && lat !== null && lng !== null) stopMap.set(s.stop_id, { name: s.stop_name, lat, lng });
    }
    const tripMap = new Map();
    for (const t of csvRows(tripText)) {
      if (t.trip_id) tripMap.set(t.trip_id, { service: t.trip_short_name || null, to: t.trip_headsign || null, kind: busKind(t.trip_type) });
    }
    const routeMap = new Map();
    for (const r of csvRows(routeText)) if (r.route_id) routeMap.set(r.route_id, r.route_long_name || null);

    if (!stopMap.size) throw new Error("no stops in stops.txt");
    stops = stopMap;
    trips = tripMap;
    routes = routeMap;
    filesReadAt = clock();
  })().finally(() => {
    filesLoading = null;
  });

  try {
    await filesLoading;
  } catch (error) {
    // Yesterday's names are still right; without any there's no answer.
    if (!stops) throw error;
    console.warn("[live-bus] stop names not refreshed:", error.message);
    filesReadAt = clock() - FILES_KEEP_MS + HOUR;
  }
}

async function getJson(url) {
  const response = await fetch(url, { signal: AbortSignal.timeout(20000) });
  if (!response.ok) throw new Error(`${response.status} from ${url}`);
  return response.json();
}

async function loadFeed() {
  if (feed && clock() - feedReadAt < FEED_KEEP_MS) return feed;

  feedLoading ??= (async () => {
    const [positions, updates] = await Promise.all([
      getJson(`${FEED}/vehicle_positions.json`),
      getJson(`${FEED}/trip_updates.json`),
    ]);

    const ahead = new Map();
    for (const e of updates.entity || []) {
      const update = e?.tripUpdate;
      const id = update?.vehicle?.id || String(e?.id || "").replace(/^tu-/, "");
      if (id) ahead.set(id, update.stopTimeUpdate || []);
    }

    const buses = [];
    for (const e of positions.entity || []) {
      const v = e?.vehicle;
      const lat = numberOr(v?.position?.latitude);
      const lng = numberOr(v?.position?.longitude);
      const seenAt = numberOr(v?.timestamp);
      if (lat === null || lng === null || !seenAt) continue;
      const id = v.vehicle?.id || e.id;
      const speed = numberOr(v.position.speed);
      buses.push({
        id,
        plate: v.vehicle?.licensePlate || v.vehicle?.label || null,
        tripId: v.trip?.tripId || null,
        routeId: v.trip?.routeId || null,
        lat,
        lng,
        heading: numberOr(v.position.bearing),
        speedKmh: speed === null ? null : Math.round(speed * 3.6),
        seenAt,
        stopId: v.stopId ? String(v.stopId) : null,
        state: v.currentStatus || null,
        ahead: ahead.get(id) || [],
      });
    }

    feed = { at: numberOr(positions.header?.timestamp, 0), buses };
    feedReadAt = clock();
    return feed;
  })().finally(() => {
    feedLoading = null;
  });

  try {
    return await feedLoading;
  } catch (error) {
    if (!feed) throw error;
    console.warn("[live-bus] feed not refreshed:", error.message);
    return feed;
  }
}

function km(a, b) {
  const rad = Math.PI / 180;
  const dLat = (b.lat - a.lat) * rad;
  const dLng = (b.lng - a.lng) * rad;
  const h =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(a.lat * rad) * Math.cos(b.lat * rad) * Math.sin(dLng / 2) ** 2;
  return 12742 * Math.asin(Math.min(1, Math.sqrt(h)));
}

const isoFrom = (epochSeconds) => {
  const s = numberOr(epochSeconds);
  return s ? new Date(s * 1000).toISOString() : null;
};

/// The stops this bus has still to reach, with when it is expected at
/// each. A stop missing from the names file is left out.
function stopsAhead(bus) {
  return bus.ahead
    .map((u) => {
      const stop = stops.get(String(u.stopId));
      return stop
        ? { name: stop.name, lat: stop.lat, lng: stop.lng, at: isoFrom(u.arrival?.time ?? u.departure?.time) }
        : null;
    })
    .filter(Boolean);
}

/// A bus as the app gets it.
function busAnswer(bus, ahead, extra = {}) {
  const trip = trips.get(bus.tripId) || {};
  const late = numberOr(bus.ahead[0]?.arrival?.delay ?? bus.ahead[0]?.departure?.delay);

  return {
    id: bus.id,
    plate: bus.plate,
    service: trip.service || null,
    kind: trip.kind || null,
    route: routes.get(bus.routeId) || null,
    goingTo: trip.to || ahead[ahead.length - 1]?.name || null,
    lat: bus.lat,
    lng: bus.lng,
    heading: bus.heading,
    speedKmh: bus.speedKmh,
    seenAt: isoFrom(bus.seenAt),
    // The stop it is at, or the next one it is on its way to.
    stop: stops.get(bus.stopId)?.name || null,
    atStop: bus.state === "STOPPED_AT",
    delayMinutes: late === null ? null : Math.round(late / 60),
    stops: ahead,
    ...extra,
  };
}

const CREDIT = {
  text: "Live APSRTC buses: reclaim.city, from the APSRTC Live Track app",
  url: "https://maps.reclaim.city/apsrtc/",
  licence: "ODbL 1.0",
};

const feedStopped = (f) => !f.at || clock() / 1000 - f.at > FEED_STOPPED_S;
const lost = (f, bus) => f.at - bus.seenAt > BUS_LOST_S;

/// The buses still to come through [from] on their way to [to], soonest
/// first: each has a stop ahead near [from], then one near [to].
async function busesBetween(from, to) {
  await loadFiles();
  const f = await loadFeed();
  const reach = Math.min(NEAR_KM, Math.max(3, km(from, to) / 3));
  const near = (p) => {
    for (const s of stops.values()) if (km(p, s) <= reach) return true;
    return false;
  };

  const base = {
    success: true,
    network: "APSRTC",
    // APSRTC has stops at both ends: with no bus listed, "none on the
    // road now", rather than a place APSRTC doesn't go.
    served: near(from) && near(to),
    feedAt: isoFrom(f.at),
    stopped: feedStopped(f),
    credit: CREDIT,
  };
  if (base.stopped) return { ...base, buses: [] };

  const found = [];
  for (const bus of f.buses) {
    if (lost(f, bus)) continue;

    const ahead = stopsAhead(bus);
    let board = -1;
    let boardKm = Infinity;
    ahead.forEach((s, i) => {
      const d = km(from, s);
      if (d <= reach && d < boardKm) [board, boardKm] = [i, d];
    });
    if (board < 0) continue;

    let drop = -1;
    let dropKm = Infinity;
    for (let i = board + 1; i < ahead.length; i++) {
      const d = km(to, ahead[i]);
      if (d <= reach && d < dropKm) [drop, dropKm] = [i, d];
    }
    if (drop < 0) continue;

    // A stop with a wrong place in the open data can make a city bus look
    // like an intercity one: no bus covers the distance faster than this.
    const hours = (Date.parse(ahead[drop].at) - Date.parse(ahead[board].at)) / 3.6e6;
    if (!(hours > 0) || km(ahead[board], ahead[drop]) / hours > MAX_KMH) continue;

    found.push(
      busAnswer(bus, ahead.slice(0, drop + 1), { board: ahead[board], drop: ahead[drop] }),
    );
  }

  found.sort((a, b) => String(a.board.at || "~").localeCompare(String(b.board.at || "~")));
  return { ...base, buses: found.slice(0, MAX_BUSES) };
}

/// "ap 39 z 0654" -> "AP39Z0654".
const plateOf = (text) => String(text || "").toUpperCase().replace(/[^A-Z0-9]/g, "");

async function busByPlate(plate) {
  await loadFiles();
  const f = await loadFeed();
  const bus = f.buses.find((b) => plateOf(b.plate) === plate && !lost(f, b));

  if (feedStopped(f)) return { status: 503, body: { success: false, reason: "stopped", credit: CREDIT } };
  if (!bus) return { status: 404, body: { success: false, reason: "not-on-road", credit: CREDIT } };
  return { status: 200, body: { success: true, feedAt: isoFrom(f.at), bus: busAnswer(bus, stopsAhead(bus)), credit: CREDIT } };
}

// ============================================================
// ROUTES
// ============================================================

/// One answer for everyone for [seconds] at Vercel's edge.
const shared = (res, seconds) =>
  res.set("Cache-Control", `public, max-age=0, s-maxage=${seconds}, stale-while-revalidate=${seconds}`);

const tooMany = (res) => {
  res.set("Cache-Control", "no-store");
  return res.status(429).json({ success: false, reason: "too-many" });
};

function registerLiveTracking(app) {
  app.get("/api/live/train/:number", async (req, res) => {
    const number = String(req.params.number || "").trim();

    if (!/^\d{5}$/.test(number)) {
      return res.status(400).json({ success: false, reason: "bad-number" });
    }
    if (trainLimited(clientIp(req))) return tooMany(res);

    const { status, body } = await trainLive(number);
    if (body.success) shared(res, 180);
    else if (body.reason === "not-running" || body.reason === "unknown-train") shared(res, 1800);
    else res.set("Cache-Control", "no-store");
    return res.status(status).json(body);
  });

  app.get("/api/live/buses", async (req, res) => {
    const at = (lat, lng) => {
      const p = { lat: numberOr(lat), lng: numberOr(lng) };
      return p.lat === null || p.lng === null || Math.abs(p.lat) > 90 || Math.abs(p.lng) > 180 ? null : p;
    };
    const from = at(req.query.fromLat, req.query.fromLng);
    const to = at(req.query.toLat, req.query.toLng);

    if (!from || !to) return res.status(400).json({ success: false, reason: "bad-places" });
    if (busLimited(clientIp(req))) return tooMany(res);

    try {
      const body = await busesBetween(from, to);
      shared(res, 30);
      return res.json(body);
    } catch (error) {
      console.warn("[live-bus] no answer:", error.message);
      res.set("Cache-Control", "no-store");
      return res.status(502).json({ success: false, reason: "unavailable", credit: CREDIT });
    }
  });

  app.get("/api/live/bus/:plate", async (req, res) => {
    const plate = plateOf(req.params.plate);

    if (!/^[A-Z]{2}\d{1,2}[A-Z]{0,3}\d{1,4}$/.test(plate)) {
      return res.status(400).json({ success: false, reason: "bad-plate" });
    }
    if (busLimited(clientIp(req))) return tooMany(res);

    try {
      const { status, body } = await busByPlate(plate);
      shared(res, 30);
      return res.status(status).json(body);
    } catch (error) {
      console.warn("[live-bus] no answer:", error.message);
      res.set("Cache-Control", "no-store");
      return res.status(502).json({ success: false, reason: "unavailable", credit: CREDIT });
    }
  });
}

/// Tests only: forget everything read, and set the clock.
function resetForTests(time) {
  trainAnswers.clear();
  trainAsking.clear();
  pausedUntil = 0;
  stops = trips = routes = null;
  filesReadAt = 0;
  filesLoading = null;
  feed = null;
  feedReadAt = 0;
  feedLoading = null;
  clock = typeof time === "function" ? time : () => Date.now();
}

module.exports = {
  registerLiveTracking,
  resetForTests,
  RAILRADAR,
  FEED,
  FILES,
  _trainAnswer: trainAnswer,
  _csvRows: csvRows,
  _busKind: busKind,
};
