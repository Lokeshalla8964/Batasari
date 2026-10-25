// Adapter for RailRadar (https://railradar.in) - the only genuinely
// self-serve Indian train data API found during research (free
// signup, no card, 1,000 requests/month free tier). Endpoint shapes
// below are taken verbatim from RailRadar's published docs examples
// (docs/trains-between-stations, docs/train-fare-calculator).
//
// A tighter constraint than the monthly quota, discovered only by
// testing against the live API (undocumented anywhere): RailRadar
// also rate-limits to 10 requests/MINUTE. A single search costs
// 1 ("between") + up to MAX_TRAINS x len(FARE_CLASS_FALLBACKS) fare
// calls - both are kept deliberately small so one search can't burn
// through the per-minute budget on its own.

const BASE_URL = "https://api.railradar.in/v1";
const API_KEY = process.env.RAILRADAR_API_KEY;

const isEnabled = Boolean(API_KEY);

if (!isEnabled) {
  console.warn(
    "[railradar] RAILRADAR_API_KEY not set - train search will use demo data only."
  );
}

// Every train between the two stations is listed (Lokesh, 25 Oct 2026:
// "if four trains are there, show the price of four of them"), up to
// this many - a busy pair of cities has a couple of dozen.
const MAX_TRAINS = 25;

// A fare lookup prices one class of one train. The list prices each
// train's main class for this many trains (RAILRADAR_LIST_FARES); the
// other classes are asked for when someone taps them (trainFares).
// None on RailRadar's free plan (Lokesh, 25 Oct 2026: no budget for the
// paid one) - its 100 lookups a month go on timetables and taps; 12 if
// the paid plan is ever taken.
const MAX_PRICED = Math.max(0, Math.min(25, Number(process.env.RAILRADAR_LIST_FARES) || 0));

// The classes each kind of train usually has, its main one first. The
// timetable doesn't say which classes a train really carries: a class
// it lacks answers "not found" when asked, and is dropped. Jan Shatabdi
// before Shatabdi; Vande Bharat chair cars as Shatabdi (confirmed
// against a real Vande Bharat during testing - it prices only as CC).
const CLASSES_BY_KIND = [
  [/jan ?shatabdi/i, ["2S", "CC"]],
  [/rajdhani/i, ["3A", "2A", "1A"]],
  [/duronto/i, ["3A", "SL", "2A", "1A"]],
  [/vande|shatabdi|tejas|double ?decker/i, ["CC", "EC"]],
  [/garib/i, ["3A", "CC"]],
  [/humsafar/i, ["3A", "3E"]],
  [/passenger|local|memu|demu|\bemu\b/i, ["2S"]],
];

const DEFAULT_CLASSES = ["SL", "3A", "2A", "1A"];

const CLASS_CODES = new Set(["1A", "2A", "3A", "3E", "CC", "EC", "EA", "FC", "SL", "2S"]);

function classesFor(train) {
  const kind = `${train?.type || ""} ${train?.name || ""}`;

  return (CLASSES_BY_KIND.find(([pattern]) => pattern.test(kind)) || [null, DEFAULT_CLASSES])[1];
}

/// "Not found": the train has no such class (or doesn't run that day).
class NotFoundError extends Error {}

// Thrown specifically for HTTP 429, so callers can tell "RailRadar is
// rate-limiting us right now" (infra failure - the whole search
// should abort and fall back to demo data) apart from "this train
// doesn't offer this class" (a normal, expected per-class miss that
// should just try the next class, not abort the search).
class RateLimitError extends Error {}

async function railradarFetch(path, signal) {
  const response = await fetch(`${BASE_URL}${path}`, {
    headers: { Authorization: `Bearer ${API_KEY}` },
    signal,
  });

  if (response.status === 429) {
    throw new RateLimitError(`RailRadar rate limit hit: ${path}`);
  }

  if (response.status === 404) {
    throw new NotFoundError(`RailRadar: not found: ${path}`);
  }

  const body = await response.json().catch(() => null);

  if (!response.ok || !body || body.success !== true) {
    throw new Error(`RailRadar request failed (${response.status}): ${path}`);
  }

  return body.data;
}

function formatDuration(minutes) {
  if (!Number.isFinite(minutes)) return "";

  const hours = Math.floor(minutes / 60);
  const mins = minutes % 60;

  return `${hours}h ${String(mins).padStart(2, "0")}m`;
}

// RailRadar returns "HH:MM" 24h time; the rest of the app's transport
// data is written as "6:05 PM" - match that convention so the UI
// doesn't need to know which source a result came from.
function formatTime(hhmm) {
  if (!hhmm || !hhmm.includes(":")) return "";

  const [hourStr, minStr] = hhmm.split(":");
  const hour24 = Number(hourStr);

  if (!Number.isFinite(hour24)) return "";

  const period = hour24 >= 12 ? "PM" : "AM";
  const hour12 = hour24 % 12 === 0 ? 12 : hour24 % 12;

  return `${hour12}:${minStr} ${period}`;
}

/// One class's fare on one train: { totalFare, breakdown }, or null
/// when the train has no such class. Throws when RailRadar can't be
/// asked (its limit, our budget, or it's down).
async function fetchClassFare({ trainNumber, originCode, destCode, date, classCode, signal, canCall }) {
  if (!(await canCall())) throw new RateLimitError("RailRadar budget spent for now");

  try {
    const fare = await railradarFetch(
      `/trains/${trainNumber}/fare?journeyDate=${date}&source=${originCode}` +
        `&destination=${destCode}&classCode=${classCode}&quotaCode=GN`,
      signal
    );

    // totalFare lives inside breakdown, not at the top level -
    // confirmed against the live API (every real fare response was
    // being silently discarded here before this was fixed, so every
    // train appeared unpriceable even when RailRadar had real data).
    const breakdown = fare.breakdown || {};

    return Number.isFinite(breakdown.totalFare) && breakdown.totalFare > 0
      ? { totalFare: breakdown.totalFare, breakdown }
      : null;
  } catch (err) {
    if (err instanceof NotFoundError) return null;
    throw err;
  }
}

/// A train's main class priced: the first of [classes] it has (two
/// tries at most). { classCode, totalFare, breakdown, missing: [...] }
/// or null.
async function fetchMainFare({ trainNumber, classes, ...rest }) {
  const missing = [];

  for (const classCode of classes.slice(0, 2)) {
    const fare = await fetchClassFare({ trainNumber, classCode, ...rest });

    if (fare) return { classCode, ...fare, missing };

    missing.push(classCode);
  }

  return { classCode: null, missing };
}

const always = async () => true;

// Excludes totalFare - it's already the headline price shown
// separately, repeating it in the line-item breakdown is redundant.
// RailRadar's own field names ("reservationCharge") read like code in
// the app; these are what a ticket calls them.
const FARE_PART_LABELS = {
  baseFare: "base",
  reservationCharge: "reservation",
  superfastCharge: "superfast",
  goodsServiceTax: "GST",
  cateringCharge: "catering",
  tatkalFare: "tatkal",
  dynamicFare: "dynamic fare",
  fuelAmount: "fuel",
  otherCharge: "other",
};

function fareLabel(key) {
  return (
    FARE_PART_LABELS[key] ||
    key.replace(/([a-z])([A-Z])/g, "$1 $2").toLowerCase()
  );
}

function formatBreakdown(breakdown) {
  const parts = Object.entries(breakdown)
    .filter(([key, value]) => key !== "totalFare" && Number.isFinite(value) && value > 0)
    .map(([key, value]) => `${fareLabel(key)} \u20b9${value.toLocaleString("en-IN")}`);

  return parts.join(" + ");
}

function minutesOf(hhmm) {
  const match = /^(\d{1,2}):(\d{2})/.exec(hhmm || "");

  return match ? Number(match[1]) * 60 + Number(match[2]) : null;
}

/// Every train between the stations, on any day (each with the days it
/// runs), each with its classes: the main one priced live for [date] for
/// the first MAX_PRICED trains, the rest with fare null ("tap for the
/// fare" in the app). A train whose fare
/// has none priced still comes back - [price] 0 - and server.js leaves
/// it out for older apps, which can't show one.
///
/// [canCall] is the shared budget, asked before every RailRadar call.
/// Its limit, or ours, part-way through just leaves the remaining
/// trains unpriced; only the timetable itself failing fails the search.
async function searchTrains({ originCode, destCode, date, signal, canCall = always }) {
  if (!(await canCall())) throw new RateLimitError("RailRadar budget spent for now");

  // Every day's trains, not one date's: a route's timetable is kept a
  // week (server.js), and each day's trains picked by the days they run.
  const between = await railradarFetch(`/trains/between/${originCode}/${destCode}`, signal);

  const entries = (between.trains || []).slice(0, MAX_TRAINS);
  let limited = false;

  const priceOf = async (entry, classes) => {
    if (limited) return null;

    try {
      return await fetchMainFare({
        trainNumber: entry.train.number,
        classes,
        originCode,
        destCode,
        date,
        signal,
        canCall,
      });
    } catch (err) {
      // RailRadar's limit or our budget: the rest stay unpriced.
      if (err instanceof RateLimitError) limited = true;
      return null;
    }
  };

  // A few at a time, so a search never bursts through the per-minute
  // allowance on its own.
  const fares = new Array(entries.length).fill(null);

  for (let i = 0; i < Math.min(entries.length, MAX_PRICED); i += 4) {
    const batch = entries.slice(i, Math.min(i + 4, MAX_PRICED));
    const answers = await Promise.all(batch.map((entry) => priceOf(entry, classesFor(entry.train))));

    answers.forEach((answer, k) => {
      fares[i + k] = answer;
    });
  }

  return entries.map((entry, i) => {
    const fare = fares[i];
    const missing = new Set(fare?.missing || []);
    const classes = classesFor(entry.train)
      .filter((code) => !missing.has(code))
      .map((code) => ({
        code,
        fare: fare?.classCode === code ? fare.totalFare : null,
        live: fare?.classCode === code,
      }));
    const priced = classes.find((c) => c.fare != null);
    const breakdownText = fare?.breakdown ? formatBreakdown(fare.breakdown) : "";

    return {
      id: `railradar_${entry.train.number}_${date}`,
      provider: "Indian Railways",
      operatorName: `${entry.train.name} (${entry.train.number})`,
      transportType: "Train",
      vehicleType: priced?.code || classes[0]?.code || "",
      departure: formatTime(entry.from?.departure),
      arrival: formatTime(entry.to?.arrival),
      duration: formatDuration(entry.duration),
      price: priced?.fare || 0,
      isGovernment: true,
      isLive: Boolean(priced),
      boardingPoints: between.from?.name
        ? [
            {
              id: `${originCode}_dep`,
              name: between.from.name,
              time: formatTime(entry.from?.departure),
            },
          ]
        : [],
      droppingPoints: between.to?.name
        ? [
            {
              id: `${destCode}_arr`,
              name: between.to.name,
              time: formatTime(entry.to?.arrival),
            },
          ]
        : [],
      providerBookingUrl: null,
      routeNote: breakdownText ? `Fare: ${breakdownText}.` : null,

      // For the compare screen (25 Oct 2026). Older apps ignore these.
      trainNumber: String(entry.train.number),
      trainType: entry.train.type || null,
      runDays: Array.isArray(entry.train.runDays) ? entry.train.runDays : [],
      distanceKm: Number.isFinite(entry.distance) ? entry.distance : null,
      durationMinutes: Number.isFinite(entry.duration) ? entry.duration : null,
      departureMinutes: minutesOf(entry.from?.departure),
      arrivalNextDay: Number.isFinite(entry.to?.day) && Number.isFinite(entry.from?.day) && entry.to.day > entry.from.day,
      fromCode: originCode,
      toCode: destCode,
      classes,
    };
  });
}

/// One train's [classes] priced, for the classes someone tapped:
/// [{ code, fare, live: true }] for each it has, { code, missing: true }
/// for each it doesn't, { code, fare: null } when RailRadar can't be
/// asked right now.
async function trainFares({ trainNumber, originCode, destCode, date, classes, signal, canCall = always }) {
  const out = [];
  let limited = false;

  for (const code of classes) {
    if (!CLASS_CODES.has(code)) continue;

    if (limited) {
      out.push({ code, fare: null });
      continue;
    }

    try {
      const fare = await fetchClassFare({ trainNumber, originCode, destCode, date, classCode: code, signal, canCall });

      out.push(fare ? { code, fare: fare.totalFare, live: true } : { code, missing: true });
    } catch (err) {
      if (err instanceof RateLimitError) limited = true;
      out.push({ code, fare: null });
    }
  }

  return out;
}

module.exports = {
  isEnabled,
  searchTrains,
  trainFares,
  CLASS_CODES,
  LIST_FARES: MAX_PRICED,
  RateLimitError,
  _classesFor: classesFor,
};
