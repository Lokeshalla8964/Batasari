// Flight provider is swappable - add a new adapter file with the same
// { isEnabled, searchFlights({ originCode, destCode, date, signal }) }
// shape and point FLIGHT_PROVIDER at it. No server.js changes needed.
//
// skyfare is the default: confirmed via live testing to return real
// Indian domestic carriers (IndiGo, Air India, Air India Express, Star
// Air) for a real route. flightapi was the original candidate but its
// Indian coverage was never confirmed - kept as a fallback adapter,
// not deleted, in case skyfare's free tier or coverage changes.

const adapters = {
  skyfare: require("./skyfare"),
  flightapi: require("./flightapi"),
};

const selected = process.env.FLIGHT_PROVIDER || "skyfare";

module.exports = adapters[selected] || adapters.skyfare;
