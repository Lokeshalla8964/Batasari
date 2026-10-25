// Adapter for Travelpayouts' Aviasales Data API - free with a
// Travelpayouts partner account (Lokesh, 25 Oct 2026: every airline and
// the cheapest price for each day, as flight-search apps show them).
//
// GET /aviasales/v3/prices_for_dates is the one call used, two ways:
//   - departure_at=2026-11-06: the cheapest tickets for that day;
//   - departure_at=2026-11: the month, for each day's cheapest price.
// The prices are what Aviasales' own users found in the last 48 hours,
// kept by them for up to a week - real fares, not live ones, so the app
// says "found in the last 2 days" and the final price is on the
// seller's site.
//
// The partner marker goes on every booking link, so a booking made from
// it counts for Batasari. Without TRAVELPAYOUTS_TOKEN set nothing here
// runs, and flights come from the other source as before.

const TOKEN = process.env.TRAVELPAYOUTS_TOKEN;
const MARKER = process.env.TRAVELPAYOUTS_MARKER;
const BASE_URL = "https://api.travelpayouts.com";

const isEnabled = Boolean(TOKEN);

// As skyfare.js: a domestic fare below this is a bad answer, not a deal.
const MIN_PLAUSIBLE_PRICE = 500;

const { AIRLINE_NAMES } = require("./skyfare");

async function pricesForDates(params, signal) {
  const url = new URL("/aviasales/v3/prices_for_dates", BASE_URL);

  for (const [key, value] of Object.entries({
    one_way: "true",
    direct: "false",
    sorting: "price",
    unique: "false",
    currency: "inr",
    ...params,
  })) {
    url.searchParams.set(key, String(value));
  }

  const response = await fetch(url, { headers: { "X-Access-Token": TOKEN }, signal });
  const body = await response.json().catch(() => null);

  if (!response.ok || !body || body.success === false || !Array.isArray(body.data)) {
    throw new Error(`Travelpayouts request failed (${response.status})`);
  }

  return body.data;
}

/// "2026-11-06T06:00:00+05:30" read as written: the day, and minutes
/// after midnight there.
function localParts(iso) {
  const match = /^(\d{4}-\d{2}-\d{2})T(\d{2}):(\d{2})/.exec(iso || "");

  return match ? { day: match[1], minutes: Number(match[2]) * 60 + Number(match[3]) } : null;
}

function clock(minutes) {
  const m = ((minutes % 1440) + 1440) % 1440;
  const hour24 = Math.floor(m / 60);
  const period = hour24 >= 12 ? "PM" : "AM";
  const hour12 = hour24 % 12 === 0 ? 12 : hour24 % 12;

  return `${hour12}:${String(m % 60).padStart(2, "0")} ${period}`;
}

function formatDuration(minutes) {
  return Number.isFinite(minutes) ? `${Math.floor(minutes / 60)}h ${String(minutes % 60).padStart(2, "0")}m` : "";
}

/// The ticket's own page on Aviasales, with Batasari's marker.
function bookingLink(link) {
  if (!link || typeof link !== "string" || !link.startsWith("/")) return null;

  const url = new URL(link, "https://www.aviasales.com");

  if (MARKER) url.searchParams.set("marker", MARKER);

  return url.toString();
}

/// One day's tickets as the app's flights: each flight once at its
/// cheapest, cheapest first. Sold through Aviasales, which compares the
/// booking sites itself.
function shapeTickets(tickets, date) {
  const byFlight = new Map();

  for (const t of tickets || []) {
    const at = localParts(t.departure_at);

    if (!at || at.day !== date || !Number.isFinite(t.price) || t.price < MIN_PLAUSIBLE_PRICE) continue;

    const code = String(t.airline || "").toUpperCase();
    const number = t.flight_number ? `${code} ${t.flight_number}`.trim() : null;
    const key = `${number || code}|${at.minutes}`;
    const found = byFlight.get(key);

    if (!found || t.price < found.t.price) byFlight.set(key, { t, at, code, number });
  }

  return [...byFlight.values()]
    .sort((a, b) => a.t.price - b.t.price)
    .map(({ t, at, code, number }) => {
      const airline = AIRLINE_NAMES[code] || code || "Airline";
      const minutes = Number.isFinite(t.duration_to) ? t.duration_to : Number.isFinite(t.duration) ? t.duration : null;
      const arrives = minutes == null ? null : at.minutes + minutes;
      const stops = Number.isFinite(t.transfers) ? t.transfers : 0;
      const url = bookingLink(t.link);

      return {
        id: `tp_${number || code}_${t.departure_at}`.replace(/\s+/g, ""),
        provider: airline,
        operatorName: number ? `${airline} ${number}` : airline,
        transportType: "Flight",
        vehicleType: "Economy",
        departure: clock(at.minutes),
        arrival: arrives == null ? "" : clock(arrives),
        duration: formatDuration(minutes),
        price: t.price,
        isGovernment: false,
        isLive: true,
        boardingPoints: [],
        droppingPoints: [],
        providerBookingUrl: url,
        routeNote: stops > 0 ? `${stops} stop${stops > 1 ? "s" : ""}.` : "Nonstop.",
        airline,
        airlineCode: code || null,
        flightNumber: number,
        stops,
        stopCities: null,
        departureMinutes: at.minutes,
        arrivalMinutes: arrives == null ? null : arrives % 1440,
        durationMinutes: minutes,
        arrivalNextDay: arrives != null && arrives >= 1440,
        seller: "Aviasales",
        sellers: [{ name: "Aviasales", price: t.price, url }],
        // Found by people searching in the last 48 hours, not asked now.
        foundRecently: true,
      };
    });
}

async function searchFlights({ originCode, destCode, date, signal }) {
  const tickets = await pricesForDates(
    { origin: originCode, destination: destCode, departure_at: date, limit: 100 },
    signal
  );

  return shapeTickets(tickets, date);
}

/// Each day's cheapest fare in [month] ("2026-11"), for the strip of
/// days above the flights: [{ date: "2026-11-06", price: 3120 }].
function cheapestEachDay(tickets, month) {
  const days = new Map();

  for (const t of tickets || []) {
    const at = localParts(t.departure_at);

    if (!at || !at.day.startsWith(month) || !Number.isFinite(t.price) || t.price < MIN_PLAUSIBLE_PRICE) continue;
    if (!days.has(at.day) || t.price < days.get(at.day)) days.set(at.day, t.price);
  }

  return [...days.entries()]
    .sort(([a], [b]) => a.localeCompare(b))
    .map(([date, price]) => ({ date, price }));
}

async function pricesByDay({ originCode, destCode, month, signal }) {
  const tickets = await pricesForDates(
    { origin: originCode, destination: destCode, departure_at: month, limit: 1000 },
    signal
  );

  return cheapestEachDay(tickets, month);
}

module.exports = {
  isEnabled,
  searchFlights,
  pricesByDay,
  _shapeTickets: shapeTickets,
  _cheapestEachDay: cheapestEachDay,
};
