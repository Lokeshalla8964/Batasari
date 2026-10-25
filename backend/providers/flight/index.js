// Flight provider is swappable - add a new adapter file with the same
// { isEnabled, searchFlights({ originCode, destCode, date, signal }) }
// shape and point FLIGHT_PROVIDER at it. No server.js changes needed.
//
// skyfare is the default: confirmed via live testing to return real
// Indian domestic carriers (IndiGo, Air India, Air India Express, Star
// Air) for a real route. flightapi was the original candidate but its
// Indian coverage was never confirmed - kept as a fallback adapter,
// not deleted, in case skyfare's free tier or coverage changes.
//
// Travelpayouts (25 Oct 2026) is asked as well once its token is set:
// it knows airlines the other misses, and each day's cheapest fare for
// the strip of days. The same flight from both is shown once, with
// every site that sells it.

const adapters = {
  skyfare: require("./skyfare"),
  flightapi: require("./flightapi"),
};

const travelpayouts = require("./travelpayouts");

const selected = adapters[process.env.FLIGHT_PROVIDER || "skyfare"] || adapters.skyfare;

// What one source knows and another may not: kept from whichever has it
// when the same flight comes from both.
const FILL_IN = ["flightNumber", "airlineCode", "stopCities", "durationMinutes", "arrivalMinutes"];

/// One list from several sources' answers: each flight once at its
/// cheapest fare, with every site that sells it, cheapest flight first.
/// The same flight is the same airline leaving at the same minute - one
/// source (Kiwi's, through SkyFare) often has no flight number.
function mergeFlights(lists) {
  const byFlight = new Map();

  for (const flight of lists.flat()) {
    const airline = String(flight.airline || flight.provider || flight.operatorName || "").toLowerCase();
    const key = `${airline}|${flight.departureMinutes ?? flight.departure}`;
    const found = byFlight.get(key);

    if (!found) {
      byFlight.set(key, { ...flight, sellers: [...(flight.sellers || [])] });
      continue;
    }

    for (const seller of flight.sellers || []) {
      const same = found.sellers.find((s) => s.name === seller.name);

      if (!same) found.sellers.push(seller);
      else if (seller.price < same.price) Object.assign(same, seller);
    }

    const known = Object.fromEntries(FILL_IN.map((f) => [f, found[f] ?? flight[f] ?? null]));

    if (flight.price < found.price) {
      Object.assign(found, { ...flight, sellers: found.sellers });
    }

    for (const f of FILL_IN) {
      if (found[f] == null) found[f] = known[f];
    }

    if (found.flightNumber && !found.operatorName.includes(found.flightNumber)) {
      found.operatorName = `${found.airline || found.provider} ${found.flightNumber}`;
    }
  }

  return [...byFlight.values()]
    .map((flight) => {
      const sellers = flight.sellers.sort((a, b) => a.price - b.price);

      return sellers.length
        ? { ...flight, sellers, seller: sellers[0].name, providerBookingUrl: sellers[0].url || flight.providerBookingUrl }
        : flight;
    })
    .sort((a, b) => a.price - b.price);
}

const sources = [selected, travelpayouts];

async function searchFlights(args) {
  const asked = sources.filter((s) => s.isEnabled);
  const answers = await Promise.allSettled(asked.map((s) => s.searchFlights(args)));
  const lists = answers.filter((a) => a.status === "fulfilled").map((a) => a.value);

  // Every source failing is a failure; one answering is an answer.
  if (!lists.length) {
    throw answers.find((a) => a.status === "rejected")?.reason || new Error("No flight source answered");
  }

  return mergeFlights(lists);
}

module.exports = {
  get isEnabled() {
    return sources.some((s) => s.isEnabled);
  },
  searchFlights,
  pricesByDay: travelpayouts.isEnabled ? travelpayouts.pricesByDay : null,
  _mergeFlights: mergeFlights,
};
