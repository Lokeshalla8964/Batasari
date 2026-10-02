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

// Fare lookup needs a classCode, but "trains between stations"
// doesn't say which classes a given train carries - fall through
// these in order until one prices successfully. SL/3A cover
// conventional trains; CC (chair car) is needed for Vande Bharat and
// similar chair-car-only services, which otherwise price as
// "unavailable" on every conventional class and get silently dropped
// - confirmed against a real Vande Bharat train during testing.
const FARE_CLASS_FALLBACKS = ["SL", "3A", "CC"];

// Each result here costs up to len(FARE_CLASS_FALLBACKS) more /fare
// calls - deliberately small (was 3, is 2) for the same reason.
const MAX_TRAINS = 2;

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

async function fetchFare({ trainNumber, originCode, destCode, date, signal }) {
  for (const classCode of FARE_CLASS_FALLBACKS) {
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

      if (!Number.isFinite(breakdown.totalFare)) continue;

      return { classCode, totalFare: breakdown.totalFare, breakdown };
    } catch (err) {
      if (err instanceof RateLimitError) {
        // Retrying more classes would just hit the same limit again -
        // abort this train's lookup entirely and let it propagate, so
        // the whole search falls back to demo rather than silently
        // returning fewer/zero live results.
        throw err;
      }

      // This class isn't offered on this train (or the fare lookup
      // otherwise failed for a non-rate-limit reason) - try the next
      // class down the fallback list.
    }
  }

  return null;
}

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

async function searchTrains({ originCode, destCode, date, signal }) {
  const between = await railradarFetch(
    `/trains/between/${originCode}/${destCode}?date=${date}`,
    signal
  );

  const candidates = (between.trains || []).slice(0, MAX_TRAINS);

  const results = await Promise.all(
    candidates.map(async (entry) => {
      const fare = await fetchFare({
        trainNumber: entry.train.number,
        originCode,
        destCode,
        date,
        signal,
      });

      // No fare class on this train could be priced - don't show a
      // train with a fabricated or missing price.
      if (!fare) return null;

      const breakdownText = formatBreakdown(fare.breakdown);

      return {
        id: `railradar_${entry.train.number}_${date}`,
        provider: "Indian Railways",
        operatorName: `${entry.train.name} (${entry.train.number})`,
        transportType: "Train",
        vehicleType: fare.classCode,
        departure: formatTime(entry.from?.departure),
        arrival: formatTime(entry.to?.arrival),
        duration: formatDuration(entry.duration),
        price: fare.totalFare,
        isGovernment: true,
        isLive: true,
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
      };
    })
  );

  return results.filter(Boolean);
}

module.exports = { isEnabled, searchTrains };
