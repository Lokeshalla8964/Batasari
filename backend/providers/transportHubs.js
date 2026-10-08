// The railway station or airport for one end of a trip.
//
// locationCodes.js names one for each hand-picked place. The app's
// search offers about 4,000 places, though, and most of them have no
// station or airport of their own: for those, the nearest one to the
// place's position (sent by the app) is used instead. Either way, with
// a position the answer also says how far the station or airport is by
// road, so the app can say "Nearest station: Aluva · 45 km from Munnar".
//
// Positions of the stations and airports: transportHubs.json, built by
// tools/build-transport-hubs.js.

const HUBS = require("./transportHubs.json");

// The app's figure too (lib/data/place_coordinates.dart): roads run
// about a quarter longer than the straight line.
const ROAD_FACTOR = 1.25;

// Further than this by road, the "nearest" station or airport isn't a
// sensible way in, and the app says it couldn't check instead.
const MAX_ROAD_KM = { train: 150, flight: 250 };

function straightKm([lat1, lng1], [lat2, lng2]) {
  const rad = (d) => (d * Math.PI) / 180;
  const dLat = rad(lat2 - lat1);
  const dLng = rad(lng2 - lng1);
  const h =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(rad(lat1)) * Math.cos(rad(lat2)) * Math.sin(dLng / 2) ** 2;

  return 2 * 6371 * Math.asin(Math.sqrt(h));
}

function roadKm(a, b) {
  return Math.max(1, Math.round(straightKm(a, b) * ROAD_FACTOR));
}

/// A position from query strings, or null when either is missing or
/// not somewhere in or near India.
function point(lat, lng) {
  const a = Number(lat);
  const b = Number(lng);

  if (lat == null || lng == null || lat === "" || lng === "") return null;
  if (!Number.isFinite(a) || !Number.isFinite(b)) return null;
  if (a < 5 || a > 38 || b < 66 || b > 99) return null;

  return [a, b];
}

/// [type] is "train" or "flight"; [location] what resolveLocation found
/// for the place's name (or null); [pos] its position (or null).
///
/// Returns { code, name, km } - km by road from [pos], or null without
/// one - or null when there's no station or airport to use.
function hubFor(type, location, pos) {
  const table = type === "train" ? HUBS.stations : HUBS.airports;

  if (!table) return null;

  let code = null;

  if (location) {
    // A hand-picked place: its own choice stands, even "none" (Leh has
    // no railway).
    code = type === "train" ? location.stationCode : location.airportCode;
  } else if (pos) {
    let bestKm = Infinity;

    for (const [candidate, [, lat, lng]] of Object.entries(table)) {
      const km = straightKm(pos, [lat, lng]);

      if (km < bestKm) {
        bestKm = km;
        code = candidate;
      }
    }

    if (bestKm * ROAD_FACTOR > MAX_ROAD_KM[type]) code = null;
  }

  if (!code) return null;

  const hub = table[code];

  return {
    code,
    name: hub ? hub[0] : code,
    km: hub && pos ? roadKm(pos, [hub[1], hub[2]]) : null,
  };
}

/// For the X-Fare-From / X-Fare-To headers: "code=AWY&name=Aluva&km=45".
function hubHeader(hub) {
  const params = new URLSearchParams({ code: hub.code, name: hub.name });

  if (hub.km != null) params.set("km", String(hub.km));

  return params.toString();
}

module.exports = { hubFor, hubHeader, point, roadKm, MAX_ROAD_KM };
