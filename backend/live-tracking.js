// ============================================================
// LIVE TRAINS AND BUSES
//   GET  /api/live/train/:number
//   GET  /api/live/train/:number?boardDate=2026-12-30&board=BZA
//   POST /api/live/pnr                       body { "pnr": "1234567890" }
//   GET  /api/live/buses?fromLat=&fromLng=&toLat=&toLng=
//   GET  /api/live/bus/:plate
//   GET  /api/live/flight/:number          (live-flights.js)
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
//   - one train's answer is kept for 3 minutes in this copy's memory,
//     for everyone who asks in that time;
//   - tracking and PNR checks together make at most a set number of
//     requests a day, shared by every server copy (server.js), and each
//     signed-in traveller has a few checks a day, more with Premium;
//   - when RailRadar says fewer than KEEP_FOR_LISTS requests are left
//     this month, live status stops asking for a while, so the train
//     list keeps working. The app then shows other ways to check.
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
//
// PNR - Lokesh, 27 Dec 2026: "yes" to tracking a train with a PNR, as
// the Rail Dosth app does. RailRadar's PNR status, GET /v1/pnr/{pnr}:
// "Every plan includes every endpoint" (railradar.in/pricing, 27 Dec).
// A PNR is a traveller's own booking, so:
//   - it comes in a POST body, never in an address that a log or a
//     cache would keep, and it is never logged;
//   - its answer is kept 5 minutes in this copy's memory under a hash
//     of the PNR, then forgotten. The fare is left out of it;
//   - one address may ask 10 in 10 minutes.
// A ticket's date is the day the train leaves the boarding station.
// Far down the line that is a day or two after the run began, and
// RailRadar names a run by the day it began: the boarding station's
// day of the run is read from a live answer or the train's timetable.

const crypto = require("node:crypto");
const { memoryLimiter, clientIp } = require("./rate-limit");
const flights = require("./live-flights.js");

const RAILRADAR = "https://api.railradar.in/v1";
const FEED = "https://maps.reclaim.city/apsrtc/rt";
const FILES = "https://raw.githubusercontent.com/reclaimchennai/apsrtc/main/data/gtfs";

const MINUTE = 60 * 1000;
const HOUR = 60 * MINUTE;

const DAY = 24 * HOUR;

const TRAIN_KEEP = { live: 3 * MINUTE, notRunning: 30 * MINUTE, unknown: 24 * HOUR };
const PNR_KEEP = { found: 5 * MINUTE, unknown: 10 * MINUTE };
const STOP_DAYS_KEEP = 7 * DAY;

/// Tracking and PNR checks have their own daily allowance (server.js),
/// so the month's 500 last: the train list's 3 a day and their 13 come
/// to 496 in a 31-day month. Under this many left anyway, they stop.
const KEEP_FOR_LISTS = 15;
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
const pnrLimited = memoryLimiter(10 * MINUTE, 10);
const busLimited = memoryLimiter(10 * MINUTE, 80);
const flightLimited = memoryLimiter(10 * MINUTE, 40);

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
const pnrAnswers = new Map();
const pnrAsking = new Map();

/// Which day of its run a train leaves each stop on:
/// number -> { until, days: { BZA: 1, SC: 2 } }.
const stopDays = new Map();

let pausedUntil = 0;

/// Asked before every RailRadar request. registerLiveTracking sets it to
/// the daily allowance shared by every server copy.
let budget = async () => true;

function keepIn(map, key, answer, keepMs) {
  if (keepMs > 0) {
    map.set(key, { until: clock() + keepMs, answer });
    if (map.size > 500) map.delete(map.keys().next().value);
  }
  return answer;
}

/// Days from one date ("2026-12-27") to another, and a date moved by days.
const daysBetween = (from, to) =>
  Math.round((Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / DAY);
const addDays = (date, days) =>
  new Date(Date.parse(`${date}T00:00:00Z`) + days * DAY).toISOString().slice(0, 10);

/// A real date ("2026-12-30") within 130 days of today, India time.
function isNearDate(date) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date || "")) return false;
  if (Number.isNaN(Date.parse(`${date}T00:00:00Z`)) || addDays(date, 0) !== date) return false;
  const today = new Date(clock() + 5.5 * HOUR).toISOString().slice(0, 10);
  return Math.abs(daysBetween(today, date)) <= 130;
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

const refused = (status, reason) => ({ refused: { status, body: { success: false, reason } } });

/// One RailRadar request. Every request counts against the month,
/// whatever its answer: none is made while paused or once today's
/// allowance is used, and few left this month pauses them.
async function railRadar(path) {
  const key = process.env.RAILRADAR_API_KEY;
  if (!key) return refused(503, "unavailable");
  if (clock() < pausedUntil) return refused(503, "busy");
  if (!(await budget())) return refused(503, "day-used");

  let response;
  try {
    response = await fetch(`${RAILRADAR}${path}`, {
      headers: { Authorization: `Bearer ${key}`, Accept: "application/json" },
      signal: AbortSignal.timeout(12000),
    });
  } catch (error) {
    console.warn("[live-train] RailRadar could not be reached:", error.message);
    return refused(502, "unavailable");
  }

  const monthLeft = numberOr(response.headers?.get?.("x-ratelimit-remaining-month"));
  const body = await response.json().catch(() => null);

  if (monthLeft !== null && monthLeft < KEEP_FOR_LISTS) {
    pausedUntil = clock() + PAUSE_MS;
    console.warn(`[live-train] ${monthLeft} RailRadar requests left this month: live status paused.`);
  }

  if (response.status === 429) {
    if (clock() >= pausedUntil) pausedUntil = clock() + MINUTE;
    return refused(503, "busy");
  }
  return { response, body };
}

/// Learns from a live answer which day of the run each stop is left on.
function learnStopDays(number, answer) {
  const days = {};
  for (const s of answer.stops) {
    const leaves = s.departs || s.arrives;
    const day = answer.run && leaves ? daysBetween(answer.run, leaves.slice(0, 10)) + 1 : s.day;
    if (day >= 1) days[s.code] = day;
  }
  if (Object.keys(days).length) stopDays.set(number, { until: clock() + STOP_DAYS_KEEP, days });
}

async function askTrain(number, date) {
  const kept = `${number}@${date || ""}`;
  const asked = await railRadar(
    `/trains/${number}/live?haltsOnly=true&includeCoordinates=true${date ? `&date=${date}` : ""}`,
  );
  if (asked.refused) return asked.refused;
  const { response, body } = asked;

  if (response.status === 404) {
    return keepIn(
      trainAnswers,
      kept,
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
    return keepIn(
      trainAnswers,
      kept,
      { status: 200, body: { success: false, reason: "not-running", runs } },
      TRAIN_KEEP.notRunning,
    );
  }

  // A run that began more than 30 days ago: RailRadar keeps no more.
  if (response.status === 403 && body?.error?.code === "HISTORICAL_NOT_INCLUDED") {
    return keepIn(trainAnswers, kept, { status: 200, body: { success: false, reason: "past" } }, TRAIN_KEEP.unknown);
  }

  if (!response.ok || body?.success !== true || !body.data) {
    console.warn(`[live-train] RailRadar answered ${response.status} for ${number}`);
    return { status: 502, body: { success: false, reason: "unavailable" } };
  }

  const answer = trainAnswer(body.data);
  learnStopDays(number, answer);
  return keepIn(trainAnswers, kept, { status: 200, body: answer }, TRAIN_KEEP.live);
}

/// One train's live answer, for its current run or for the run that
/// began on [date]: the kept one, or RailRadar asked once however many
/// people ask at the same moment.
async function trainLive(number, date = null) {
  const key = `${number}@${date || ""}`;
  const kept = trainAnswers.get(key);
  if (kept && clock() < kept.until) return kept.answer;

  if (!trainAsking.has(key)) {
    trainAsking.set(
      key,
      askTrain(number, date).finally(() => trainAsking.delete(key)),
    );
  }
  return trainAsking.get(key);
}

/// The day of its run [number] leaves [board] on, from its timetable
/// when no live answer has said. Kept a week.
async function timetableDay(number, board) {
  const kept = stopDays.get(number);
  if (kept && clock() < kept.until) return kept.days[board];

  const asked = await railRadar(`/trains/${number}?haltsOnly=true`);
  if (asked.refused || !asked.response.ok || asked.body?.success !== true) return undefined;

  const days = {};
  for (const s of asked.body.data?.route || []) {
    const day = numberOr(s?.departureDay ?? s?.arrivalDay);
    if (s?.station?.code && day >= 1) days[s.station.code] = day;
  }
  stopDays.set(number, { until: clock() + STOP_DAYS_KEEP, days });
  return days[board];
}

/// The live answer for a ticket that says [boardDate] at [board]. A
/// ticket's date is the day the train leaves [board]; RailRadar names a
/// run by the day it left its first station, which is a day or two
/// earlier for a station far down the line.
async function travellerRun(number, boardDate, board) {
  const known = () => {
    const kept = stopDays.get(number);
    return kept && clock() < kept.until ? kept.days[board] : undefined;
  };

  let day = known();
  if (day === undefined) {
    const first = await trainLive(number, boardDate);
    if (first.body.success) day = known();
    else if (first.body.reason === "not-running") day = await timetableDay(number, board);
    else return first;

    if (!day || day === 1) return first;
  }
  return trainLive(number, addDays(boardDate, 1 - day));
}

// ============================================================
// PNR
// ============================================================

/// Answers are kept under this, never under the PNR itself.
const pnrKey = (pnr) => crypto.createHash("sha256").update(`batasari-pnr:${pnr}`).digest("hex");

/// RailRadar's PNR answer, cut down to what the app shows: not the
/// PNR, and not the fare.
function pnrAnswer(data) {
  const train = data.train || {};
  const journey = data.journey || {};
  const chart = data.charting || {};
  const at = (s) =>
    s?.code ? { code: s.code, name: s.name || s.code, lat: numberOr(s.lat), lng: numberOr(s.lng) } : null;

  return {
    success: true,
    train: {
      number: String(train.number || ""),
      name: train.name || "",
      from: at(train.source),
      to: at(train.destination),
    },
    boarding: at(train.boardingPoint) || at(train.source),
    upto: at(train.reservationUpto) || at(train.destination),
    journey: { date: journey.date || null, class: journey.class || null, quota: journey.quota || null },
    chart: { prepared: chart.isPrepared === true, status: chart.status || null },
    passengers: (Array.isArray(data.passengers) ? data.passengers : []).map((p, i) => ({
      number: numberOr(p?.passengerNumber, i + 1),
      booked: p?.bookingStatus || null,
      now: p?.currentStatus || null,
      coach: p?.coach || null,
      berth: numberOr(p?.berthNumber),
      berthType: p?.berthCode || null,
      confirmed: p?.isConfirmed === true,
      rac: p?.isRAC === true,
      waiting: p?.isWaitlisted === true,
      cancelled: p?.isCancelled === true,
    })),
    source: { name: "RailRadar", url: "https://railradar.in" },
    readAt: new Date(clock()).toISOString(),
  };
}

async function askPnr(pnr, kept) {
  const asked = await railRadar(`/pnr/${pnr}`);
  if (asked.refused) return asked.refused;
  const { response, body } = asked;

  // Never booked, or flushed some time after the journey.
  if ([400, 404, 422].includes(response.status)) {
    return keepIn(pnrAnswers, kept, { status: 404, body: { success: false, reason: "unknown-pnr" } }, PNR_KEEP.unknown);
  }
  if (!response.ok || body?.success !== true || !body.data) {
    console.warn(`[live-pnr] RailRadar answered ${response.status}`); // never the PNR
    return { status: 502, body: { success: false, reason: "unavailable" } };
  }
  return keepIn(pnrAnswers, kept, { status: 200, body: pnrAnswer(body.data) }, PNR_KEEP.found);
}

/// One PNR's status: kept 5 minutes under a hash of it, or asked once.
async function pnrStatus(pnr) {
  const kept = pnrKey(pnr);
  const known = pnrAnswers.get(kept);
  if (known && clock() < known.until) return known.answer;

  if (!pnrAsking.has(kept)) {
    pnrAsking.set(
      kept,
      askPnr(pnr, kept).finally(() => pnrAsking.delete(kept)),
    );
  }
  return pnrAsking.get(kept);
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

// Each signed-in traveller has a few train and PNR checks a day, more
// with Premium (Lokesh, 27 Dec 2026). A check is used only by an answer
// they got: a train's live status or a PNR's status, kept or new. Not
// by a failure, a train not running or a PNR not found.
//
// A try that finds nothing may still have cost a RailRadar request, so
// every try is counted as well, the moment it starts and once for every
// server copy: a traveller has their checks and [limits.misses] more
// tries a day. And each traveller's checks run one at a time on each
// copy. Otherwise one person typing wrong numbers, or sending many at
// once, could spend the day's allowance for everyone (security review,
// 27 Dec 2026).

/// Who is asking, how many of today's checks they have used, and their
/// tries: set by registerLiveTracking from the database. Without them
/// (the tests of other things) anyone may check, without a limit.
const ANYONE = {
  whoIs: async () => ({ userId: "anyone", tier: "free" }),
  used: async () => 0,
  use: async () => {},
  /// Counts one try; true while it is within [limit] today.
  attempt: async () => true,
};
let people = ANYONE;
const NO_LIMITS = { free: Infinity, premium: Infinity, misses: Infinity };

/// Each kind of check has its own a day: "train" for trains and PNRs,
/// "flight" for flights (Lokesh, 27 Dec 2026: "only use free ones per
/// day limits only").
let limits = { train: NO_LIMITS, flight: NO_LIMITS };

const limitsOf = (kind) => limits[kind] || NO_LIMITS;
const limitFor = (who, kind) => (who.tier === "premium" ? limitsOf(kind).premium : limitsOf(kind).free);
const triesFor = (who, kind) => limitFor(who, kind) + (limitsOf(kind).misses ?? Infinity);
const finiteOr = (n) => (Number.isFinite(n) ? n : null);

const checksAnswer = (who, left, kind) => ({
  left: finiteOr(left),
  limit: finiteOr(limitFor(who, kind)),
  premium: who.tier === "premium",
  premiumLimit: finiteOr(limitsOf(kind).premium),
});

/// Travellers with a check of each kind under way on this copy.
const checking = new Set();

/// [ask], for a signed-in traveller with a check of [kind] and a try left
/// today, one at a time.
async function forTraveller(req, res, ask, kind = "train") {
  const who = await people.whoIs(req);
  if (!who?.userId) return res.status(401).json({ success: false, reason: "sign-in" });
  const mine = `${kind}:${who.userId}`;
  if (checking.has(mine)) return tooMany(res);

  checking.add(mine);
  try {
    const left = Math.max(0, limitFor(who, kind) - (await people.used(who, kind)));
    if (left <= 0) {
      return res.status(429).json({ success: false, reason: "no-checks-left", checks: checksAnswer(who, 0, kind) });
    }
    if (!(await people.attempt(who, triesFor(who, kind), kind))) {
      return res.status(429).json({ success: false, reason: "too-many-misses", checks: checksAnswer(who, left, kind) });
    }

    const { status, body } = await ask();
    if (!body.success) return res.status(status).json(body);
    await people.use(who, kind);
    return res.status(status).json({ ...body, checks: checksAnswer(who, left - 1, kind) });
  } finally {
    checking.delete(mine);
  }
}

function registerLiveTracking(app, options = {}) {
  if (typeof options.budget === "function") budget = options.budget;
  if (typeof options.flightBudget === "function") flights.setFlightBudget(options.flightBudget);
  if (options.people) people = { ...ANYONE, ...options.people };
  if (options.limits) limits.train = { misses: Infinity, ...options.limits };
  if (options.flightLimits) limits.flight = { misses: Infinity, ...options.flightLimits };

  // How many checks the signed-in traveller has left today: train and PNR
  // checks, and flight checks.
  app.get("/api/live/checks", async (req, res) => {
    res.set("Cache-Control", "private, no-store");
    const who = await people.whoIs(req);
    if (!who?.userId) return res.json({ success: true, signedIn: false });

    const leftOf = async (kind) => Math.max(0, limitFor(who, kind) - (await people.used(who, kind)));
    return res.json({
      success: true,
      signedIn: true,
      checks: checksAnswer(who, await leftOf("train"), "train"),
      flightChecks: checksAnswer(who, await leftOf("flight"), "flight"),
    });
  });

  // Each answer is one traveller's: never kept at the edge for others.
  app.get("/api/live/train/:number", async (req, res) => {
    res.set("Cache-Control", "private, no-store");
    const number = String(req.params.number || "").trim();

    if (!/^\d{5}$/.test(number)) {
      return res.status(400).json({ success: false, reason: "bad-number" });
    }

    // A traveller's own journey: the date on the ticket and where they get on.
    const boardDate = req.query.boardDate ? String(req.query.boardDate) : null;
    const board = req.query.board ? String(req.query.board).trim().toUpperCase() : null;
    if ((boardDate || board) && !(isNearDate(boardDate) && /^[A-Z]{1,6}$/.test(board || ""))) {
      return res.status(400).json({ success: false, reason: "bad-journey" });
    }
    if (trainLimited(clientIp(req))) return tooMany(res);

    return forTraveller(req, res, () =>
      boardDate ? travellerRun(number, boardDate, board) : trainLive(number),
    );
  });

  // The PNR comes in the body: never in an address a log would keep.
  app.post("/api/live/pnr", async (req, res) => {
    res.set("Cache-Control", "private, no-store");
    const pnr = String(req.body?.pnr ?? "").replace(/[\s-]/g, "");

    if (!/^\d{10}$/.test(pnr)) {
      return res.status(400).json({ success: false, reason: "bad-pnr" });
    }
    if (pnrLimited(clientIp(req))) return tooMany(res);

    return forTraveller(req, res, () => pnrStatus(pnr));
  });

  // Where a flight is now. Public radio data, but each answer carries one
  // traveller's checks: never kept at the edge for others.
  app.get("/api/live/flight/:number", async (req, res) => {
    res.set("Cache-Control", "private, no-store");
    const text = String(req.params.number || "").trim().slice(0, 12);
    const flight = flights.parseFlight(text);

    if (!flight) {
      const reason = flights.looksLikeFlight(text) ? "unknown-airline" : "bad-number";
      return res.status(400).json({ success: false, reason });
    }
    if (flightLimited(clientIp(req))) return tooMany(res);

    return forTraveller(req, res, () => flights.flightLive(flight), "flight");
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
  pnrAnswers.clear();
  pnrAsking.clear();
  stopDays.clear();
  checking.clear();
  budget = async () => true;
  people = ANYONE;
  limits = { train: NO_LIMITS, flight: NO_LIMITS };
  flights.resetForTests(time);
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
  _pnrAnswer: pnrAnswer,
  _isNearDate: isNearDate,
  _csvRows: csvRows,
  _busKind: busKind,
};
