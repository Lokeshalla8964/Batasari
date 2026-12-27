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

// The sites SkyFare asks (27 Dec 2026). Left to itself it asks 16 sites,
// and one of them (Pelikan) took 20 s on its own, so a search took 23 s,
// past this server's 12 s wait: searches failed unseen, while RapidAPI
// counted every one as a success. Most of the 16 also price in their own
// money (EUR, USD, CAD, DKK, GBP) whatever currency is asked. These three
// price Indian flights in rupees, live: Hyderabad -> Delhi took 6.8 s
// and found 17 flights. Cleartrip was blocked that day but answers in
// under a second either way. SKYFARE_PROVIDERS changes the list.
const PROVIDERS = (process.env.SKYFARE_PROVIDERS || "kiwi,happyfares,cleartrip").replace(/[^a-z0-9,_-]/gi, "");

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
  // Seen from Travelpayouts on HYD -> BLR, 25 Oct 2026; and the other
  // small Indian carriers.
  "9I": "Alliance Air",
  IC: "Fly91",
  S9: "Flybig",
  I7: "IndiaOne Air",
};

const isEnabled = Boolean(API_KEY);

if (!isEnabled) {
  console.warn(
    "[skyfare] SKYFARE_API_KEY not set - flights come from Travelpayouts only."
  );
}

// Results arrive pre-sorted cheapest-first, a couple of dozen for a
// busy route - the same flight often several times, once per site that
// sells it. Each flight is shown once with its sites listed (Lokesh, 25
// Oct 2026: "show every flight" - it used to be the cheapest 5). The cap
// only keeps a freak answer from making the response huge.
const MAX_RESULTS = 40;

// The sites the aggregator found each fare on, as people know them.
const SELLER_NAMES = {
  trip: "Trip.com",
  kiwi: "Kiwi.com",
  jetcost: "Jetcost",
  happyfares: "HappyFares",
  cleartrip: "Cleartrip",
};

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
// Some sites add the airport's offset ("...T05:05:00+05:30"): the time
// as written is still the airport's own, so it is read the same way.
const CLOCK = /(\d{2}):(\d{2}):\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?$/;

function formatTime(timestamp) {
  const match = CLOCK.exec(timestamp || "");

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

/// Minutes after midnight of a "YYYY-MM-DD HH:MM:SS" or ISO timestamp,
/// read as written (see formatTime) - for sorting by time.
function minutesOfDay(timestamp) {
  const match = CLOCK.exec(timestamp || "");

  return match ? Number(match[1]) * 60 + Number(match[2]) : null;
}

function dayOf(timestamp) {
  return /^(\d{4}-\d{2}-\d{2})/.exec(timestamp || "")?.[1] || null;
}

function sellerName(source) {
  const key = String(source || "").toLowerCase();

  return SELLER_NAMES[key] || (key ? key[0].toUpperCase() + key.slice(1) : "A booking site");
}

/// The aggregator's answer as the app's flights: plausible prices only,
/// each flight once - its cheapest fare, with every site that sells it
/// (cheapest first) - cheapest flight first.
function shapeFlights(flights, date) {
  const byFlight = new Map();

  for (const f of flights || []) {
    // Rupees asked, but a site can answer in its own money without
    // converting (27 Dec 2026: 637.99 DKK for an IndiGo flight that
    // costs Rs.9,049) - shown as rupees, that is a false fare.
    if (f.currency && String(f.currency).toUpperCase() !== "INR") continue;
    if (!Number.isFinite(f.price) || f.price < MIN_PLAUSIBLE_PRICE) continue;

    const rawName = f.airline_names || f.airline_codes || "Airline";
    const airline = AIRLINE_NAMES[rawName] || AIRLINE_NAMES[f.airline_codes] || rawName;
    const number = String(f.flight_numbers || "").replace(/\s+/g, " ").trim();
    const key = `${number ? number.replace(/\s+/g, "").toUpperCase() : airline}|${minutesOfDay(f.departure_at)}`;
    const seller = { name: sellerName(f.source), price: f.price, url: resolveBookingUrl(f.deep_link) };
    const found = byFlight.get(key);

    if (!found) {
      byFlight.set(key, { f, airline, number, sellers: [seller] });
      continue;
    }

    if (f.price < found.f.price) {
      found.f = f;
    }

    const same = found.sellers.find((s) => s.name === seller.name);

    if (!same) {
      found.sellers.push(seller);
    } else if (seller.price < same.price) {
      Object.assign(same, seller);
    }
  }

  return [...byFlight.values()]
    .sort((a, b) => a.f.price - b.f.price)
    .slice(0, MAX_RESULTS)
    .map(({ f, airline, number, sellers }) => {
      const stops = f.stops || 0;
      const code = /^[A-Z0-9]{2}/.exec(number.toUpperCase())?.[0] || f.airline_codes || null;
      const ranked = sellers.sort((a, b) => a.price - b.price);
      const departureDay = dayOf(f.departure_at);
      const arrivalDay = dayOf(f.arrival_at);

      return {
        id: `skyfare_${number || airline}_${f.departure_at}_${date}`.replace(/\s+/g, ""),
        provider: airline,
        operatorName: number ? `${airline} ${number}` : airline,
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
        providerBookingUrl: ranked[0].url,
        routeNote:
          stops > 0
            ? `${stops} stop${stops > 1 ? "s" : ""}${f.stop_cities ? ` via ${f.stop_cities}` : ""}.`
            : "Nonstop.",

        // For the compare screen (25 Oct 2026). Older apps ignore these.
        airline,
        airlineCode: code,
        flightNumber: number || null,
        stops,
        stopCities: f.stop_cities || null,
        departureMinutes: minutesOfDay(f.departure_at),
        arrivalMinutes: minutesOfDay(f.arrival_at),
        durationMinutes: Number.isFinite(f.duration_minutes) ? f.duration_minutes : null,
        arrivalNextDay: Boolean(departureDay && arrivalDay && arrivalDay > departureDay),
        seller: ranked[0].name,
        sellers: ranked,
      };
    });
}

async function searchFlights({ originCode, destCode, date, signal }) {
  const url =
    `https://${HOST}/search_flights?origin=${originCode}&destination=${destCode}` +
    `&depart_date=${date}&adults=1&children=0&infants=0&direct_only=false&currency=INR` +
    (PROVIDERS ? `&providers=${PROVIDERS}` : "");

  const response = await fetch(url, {
    headers: {
      "x-rapidapi-host": HOST,
      "x-rapidapi-key": API_KEY,
    },
    signal,
  });

  const body = await response.json().catch(() => null);

  if (!response.ok || !body || body.status !== "ok") {
    // RapidAPI says why in body.message ("You are not subscribed to this
    // API.", "You have exceeded the MONTHLY quota..."): kept, cut short,
    // so the logs show it (it failed unseen from 22 Nov 2026). Never the key.
    const said = [body?.status && body.status !== "ok" ? `status ${body.status}` : null,
      typeof body?.message === "string" ? body.message.slice(0, 160) : null].filter(Boolean).join(": ");

    throw new Error(`SkyFare request failed (${response.status})${said ? `: ${said}` : ""}`);
  }

  return shapeFlights(body.data?.flights, date);
}

module.exports = { isEnabled, searchFlights, _shapeFlights: shapeFlights, AIRLINE_NAMES };
