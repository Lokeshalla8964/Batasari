// Adapter for SkyFare API (via RapidAPI, host skyfare-api.p.rapidapi.com)
// - chosen over flightapi.js after live testing confirmed real Indian
// domestic carrier coverage (IndiGo, Air India, Air India Express, Star
// Air all returned for a real Hyderabad->Tirupati search), which
// flightapi.js's coverage was never confirmed to have. It aggregates
// multiple upstream sources (seen: "trip" = Trip.com, "kiwi" =
// Kiwi.com) and returns them pre-sorted cheapest-first.
//
// Response shape below is taken from an actual live response, not
// docs - RapidAPI listing pages rarely publish a full example. Three
// quirks confirmed by that real response, all handled below:
//   1. The "trip" source puts the airline CODE (e.g. "6E") in
//      airline_names and leaves airline_codes empty; "kiwi" populates
//      both correctly - resolved via AIRLINE_NAMES below for the
//      handful of Indian carriers this app's routes actually see,
//      falling back to the raw code/name when it's a carrier we
//      haven't listed.
//   2. deep_link is an absolute URL for "trip" results but a
//      *relative* path (e.g. "/en/booking/...") for "kiwi" results -
//      needs kiwi.com's origin prepended to be a usable link.
//   3. Which upstream sources answer varies between identical calls,
//      and at least one ("jetcost") returned a domestic flight priced
//      at ~Rs.60 despite currency=INR - see MIN_PLAUSIBLE_PRICE.

const API_KEY = process.env.SKYFARE_API_KEY;
const HOST = "skyfare-api.p.rapidapi.com";

// IATA carrier codes for airlines actually seen on this app's real,
// tested routes (Hyderabad/Tirupati/Araku/Vijayawada) - not an
// exhaustive airline database. Unlisted codes just pass through
// as-is rather than showing "undefined".
const AIRLINE_NAMES = {
  "6E": "IndiGo",
  AI: "Air India",
  IX: "Air India Express",
  UK: "Vistara",
  SG: "SpiceJet",
  QP: "Akasa Air",
  S5: "Star Air",
  I5: "AirAsia India",
  G8: "Go First",
};

const isEnabled = Boolean(API_KEY);

if (!isEnabled) {
  console.warn(
    "[skyfare] SKYFARE_API_KEY not set - flight search will use demo data only."
  );
}

// Results arrive pre-sorted cheapest-first and a single route can
// return a couple dozen (several from each upstream source, some with
// very large deep-link tokens) - cap what's returned so the response
// stays small and the UI list stays scannable.
const MAX_RESULTS = 5;

// Which upstream sources this aggregator returns varies non-
// deterministically between identical calls (confirmed by testing -
// "jetcost" appeared on one call and was absent on the next). One
// "jetcost" entry priced a domestic flight at ~Rs.60 despite
// currency=INR being requested and every "trip"/"kiwi" result for the
// same route pricing correctly in the thousands - a real per-source
// data quality problem, not a one-off fluke worth chasing down
// further. This floor guards against that (and any future bad
// source) rather than trusting price blindly. Even the cheapest
// heavily-discounted short-hop Indian domestic fare rarely goes below
// this.
const MIN_PLAUSIBLE_PRICE = 500;

function formatDuration(minutes) {
  if (!Number.isFinite(minutes)) return "";

  const hours = Math.floor(minutes / 60);
  const mins = minutes % 60;

  return `${hours}h ${String(mins).padStart(2, "0")}m`;
}

// Handles both timestamp shapes seen in real responses: "trip" uses
// "YYYY-MM-DD HH:MM:SS" (space-separated), "kiwi" uses ISO with a
// "T" separator. Deliberately extracts HH:MM as literal string
// components rather than constructing a Date - the timestamps carry
// no timezone offset, so `new Date(...)` would parse them as this
// server's local time, silently shifting the displayed departure/
// arrival if the server ever runs in a timezone other than IST. Same
// approach railradar.js already uses for the same reason.
function formatTime(timestamp) {
  const match = /(\d{2}):(\d{2}):\d{2}$/.exec(timestamp || "");

  if (!match) return "";

  const hour24 = Number(match[1]);
  const minute = match[2];

  const period = hour24 >= 12 ? "PM" : "AM";
  const hour12 = hour24 % 12 === 0 ? 12 : hour24 % 12;

  return `${hour12}:${minute} ${period}`;
}

function resolveBookingUrl(deepLink) {
  if (!deepLink) return null;

  // "trip" results are already absolute; "kiwi" results are a bare
  // relative path.
  return deepLink.startsWith("http") ? deepLink : `https://www.kiwi.com${deepLink}`;
}

async function searchFlights({ originCode, destCode, date, signal }) {
  const url =
    `https://${HOST}/search_flights?origin=${originCode}&destination=${destCode}` +
    `&depart_date=${date}&adults=1&children=0&infants=0&direct_only=false&currency=INR`;

  const response = await fetch(url, {
    headers: {
      "x-rapidapi-host": HOST,
      "x-rapidapi-key": API_KEY,
    },
    signal,
  });

  const body = await response.json().catch(() => null);

  if (!response.ok || !body || body.status !== "ok") {
    throw new Error(`SkyFare request failed (${response.status})`);
  }

  const flights = body.data?.flights || [];

  return flights
    .filter((f) => Number.isFinite(f.price) && f.price >= MIN_PLAUSIBLE_PRICE)
    .slice(0, MAX_RESULTS)
    .map((f) => {
      const stops = f.stops || 0;
      const rawName = f.airline_names || f.airline_codes || "Airline";
      const airlineName = AIRLINE_NAMES[rawName] || AIRLINE_NAMES[f.airline_codes] || rawName;

      return {
        id: `skyfare_${f.source}_${f.flight_numbers || f.departure_at}_${date}`,
        provider: airlineName,
        operatorName: f.flight_numbers ? `${airlineName} ${f.flight_numbers}` : airlineName,
        transportType: "Flight",
        vehicleType: f.cabin_class || "Economy",
        departure: formatTime(f.departure_at),
        arrival: formatTime(f.arrival_at),
        duration: formatDuration(f.duration_minutes),
        price: f.price,
        isGovernment: false,
        isLive: true,
        boardingPoints: [],
        droppingPoints: [],
        providerBookingUrl: resolveBookingUrl(f.deep_link),
        routeNote:
          stops > 0
            ? `${stops} stop${stops > 1 ? "s" : ""}${f.stop_cities ? ` via ${f.stop_cities}` : ""}.`
            : "Nonstop.",
      };
    });
}

module.exports = { isEnabled, searchFlights };
