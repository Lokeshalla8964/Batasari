// ============================================================
// LIVE FLIGHTS
//   GET /api/live/flight/:number      6E2346, "6E 2346", AI 503, IGO2346
//   (the route is registered in live-tracking.js, with the daily checks)
// ============================================================
//
// Lokesh, 27 Dec 2026: "only use free ones per day limits only" - where a
// flight is right now, inside Batasari, from a free source that allows an
// app that earns money, with a few checks a day as trains have.
//
// WHERE THE PLANE IS - adsb.lol (api.adsb.lol), a community network of
// volunteers' receivers that hear the planes' own ADS-B radio. Its data is
// under ODbL 1.0, so it may be shown with credit (api.adsb.lol/docs, read
// 27 Dec 2026). Without a key it answers 500 requests a day for each
// address asking, in a fixed 24-hour window, then 429 with Retry-After.
// So:
//   - one flight's answer is kept a minute in this copy's memory, for
//     everyone who asks in that time;
//   - all flight checks together make at most a set number of adsb.lol
//     requests a day and a minute, shared by every server copy
//     (registerLiveTracking's flightBudget, server.js);
//   - a 429 pauses flight checks for as long as adsb.lol asks.
// Its receivers don't cover all of India (27 Dec 2026, 7:20 PM: 23 planes
// heard near Bengaluru, none near Delhi), and a plane is found by the name
// it gives on the radio: IndiGo's 6E 2346 calls itself IGO2346. Some
// flights use another name (Air India's AIC8QA), which can't be worked out
// from the ticket. A flight not heard is said to be not heard, with why it
// may not be, never guessed.
//
// WHERE IT FLIES - Virtual Radar Server's route list (github.com/
// vradarserver/standing-data, CC0 1.0: free for any use), as adsb.lol
// serves it from vrs-standing-data.adsb.lol, outside adsb.lol's request
// count. A route is shown only when the plane is on it: a radio name used
// for another flight that day leaves the route out. The list can be old,
// so the plane's own path for the day (adsb.lol's full trace, one more
// request a flight) is read for where it took off: a flight that took
// off somewhere else gets no route rather than a wrong one.
//
// WHEN IT LANDS - no free source allowed in a paid app has the airlines'
// timetables. The landing time shown is worked out from the distance left
// and the plane's speed, rounded, and always called an estimate.

const ADSBLOL = "https://api.adsb.lol";
const ROUTE_FILES = "https://vrs-standing-data.adsb.lol/routes";
const USER_AGENT = "BatasariBot/1.0 (+https://batasariapp.com)";

const MINUTE = 60 * 1000;
const HOUR = 60 * MINUTE;

const PLANE_KEEP_MS = MINUTE;
const ROUTE_KEEP = { found: 12 * HOUR, unknown: 6 * HOUR, failed: 5 * MINUTE };
const PAUSE_MS = { usual: 10 * MINUTE, most: 6 * HOUR };

/// A plane on the ground this close to an airport is at it.
const AT_AIRPORT_KM = 8;

/// The last stretch before landing: down from cruising height and slowed
/// for landing, about this long, whatever the speed at cruise.
const LAST_KM = 120;
const LAST_MINUTES = 18;

// Within this of an airport a plane may be on any side of it: turning to
// land, or after take-off. Further out, a plane on a leg is on that leg's
// side of both its airports.
const NEAR_KM = 50;

// A flight heard off its listed route: that list is another flight's
// today, and isn't trusted for this one again for this long.
const OFF_ROUTE_KEEP_MS = 6 * HOUR;
const OFF_ROUTE_MOST = 1000;

// Checked once by its trace, a flight on its route isn't checked again
// for this long.
const TRACE_OK_KEEP_MS = 3 * HOUR;

// A plane's path for the day (adsb.lol's full trace) marks where each of
// its flights began. Heard all the way since, with no gap this long, and
// first heard on the ground or low, this flight took off within
// TOOK_OFF_KM of there.
const TRACE_GAP_S = 20 * 60;
const TOOK_OFF_FT = 10000;
const TOOK_OFF_KM = 60;
// Near the end, where it came in from: its last quarter of an hour.
const TAIL_S = 15 * 60;

// Still climbing below CLIMB_FT, a plane took off within CLIMB_KM: a jet
// passes 20,000 ft within about 150 km of take-off. Coming down below
// DESCENT_FT, it lands within DESCENT_KM: about 100 km at most.
const CLIMB_FT = 20000;
const CLIMB_KM = 300;
const DESCENT_FT = 10000;
const DESCENT_KM = 150;

/// The airlines a traveller in India flies, by the code on their ticket:
/// the code their planes give on the radio, and their name. Codes from
/// Virtual Radar Server's airline list (CC0), read 27 Dec 2026.
const AIRLINES = {
  "6E": ["IGO", "IndiGo"],
  AI: ["AIC", "Air India"],
  IX: ["AXB", "Air India Express"],
  QP: ["AKJ", "Akasa Air"],
  SG: ["SEJ", "SpiceJet"],
  "9I": ["LLR", "Alliance Air"],
  OG: ["SDG", "Star Air"],
  IC: ["GOA", "FLY91"],
  S9: ["FLG", "flybig"],
  I7: ["IOA", "IndiaOne Air"],
  EK: ["UAE", "Emirates"],
  QR: ["QTR", "Qatar Airways"],
  EY: ["ETD", "Etihad Airways"],
  FZ: ["FDB", "flydubai"],
  G9: ["ABY", "Air Arabia"],
  WY: ["OMA", "Oman Air"],
  GF: ["GFA", "Gulf Air"],
  SV: ["SVA", "Saudia"],
  KU: ["KAC", "Kuwait Airways"],
  J9: ["JZR", "Jazeera Airways"],
  SQ: ["SIA", "Singapore Airlines"],
  TR: ["TGW", "Scoot"],
  MH: ["MAS", "Malaysia Airlines"],
  AK: ["AXM", "AirAsia"],
  OD: ["MXD", "Batik Air Malaysia"],
  TG: ["THA", "Thai Airways"],
  FD: ["AIQ", "Thai AirAsia"],
  UL: ["ALK", "SriLankan Airlines"],
  BG: ["BBC", "Biman Bangladesh Airlines"],
  CX: ["CPA", "Cathay Pacific"],
  LH: ["DLH", "Lufthansa"],
  BA: ["BAW", "British Airways"],
  AF: ["AFR", "Air France"],
  KL: ["KLM", "KLM"],
  TK: ["THY", "Turkish Airlines"],
  ET: ["ETH", "Ethiopian Airlines"],
  AC: ["ACA", "Air Canada"],
  UA: ["UAL", "United Airlines"],
  AA: ["AAL", "American Airlines"],
  VS: ["VIR", "Virgin Atlantic"],
};
const BY_RADIO_CODE = Object.fromEntries(Object.entries(AIRLINES).map(([iata, [icao]]) => [icao, iata]));

/// The plane types most flown in India, by their ICAO type code.
const TYPES = {
  A319: "Airbus A319",
  A320: "Airbus A320",
  A20N: "Airbus A320neo",
  A321: "Airbus A321",
  A21N: "Airbus A321neo",
  A332: "Airbus A330-200",
  A333: "Airbus A330-300",
  A339: "Airbus A330-900",
  A359: "Airbus A350-900",
  A35K: "Airbus A350-1000",
  A388: "Airbus A380",
  B737: "Boeing 737-700",
  B738: "Boeing 737-800",
  B38M: "Boeing 737 MAX 8",
  B39M: "Boeing 737 MAX 9",
  B772: "Boeing 777-200",
  B77L: "Boeing 777-200LR",
  B77W: "Boeing 777-300ER",
  B788: "Boeing 787-8",
  B789: "Boeing 787-9",
  B78X: "Boeing 787-10",
  B744: "Boeing 747-400",
  B748: "Boeing 747-8",
  AT72: "ATR 72",
  AT75: "ATR 72-500",
  AT76: "ATR 72-600",
  DH8D: "Dash 8-400",
  E145: "Embraer 145",
  E175: "Embraer 175",
  E190: "Embraer 190",
  E195: "Embraer 195",
  CRJ9: "Bombardier CRJ900",
};

/// The city a traveller knows each Indian airport by, where the route
/// list's town isn't it: the airport's village (Gannavaram, Mopa), a
/// state (Kadapa's "Andhra Pradesh"), an old name or a misspelling
/// ("Naqpur"). Read against its list of India's 139 airports, 27 Dec 2026.
const CITY_BY_CODE = {
  DEL: "Delhi",
  BLR: "Bengaluru",
  COK: "Kochi",
  CCJ: "Kozhikode",
  TRV: "Thiruvananthapuram",
  IXE: "Mangaluru",
  MYQ: "Mysuru",
  IXG: "Belagavi",
  HBX: "Hubballi",
  GBI: "Kalaburagi",
  BEP: "Ballari",
  IXX: "Bidar",
  VGA: "Vijayawada",
  CDP: "Kadapa",
  KJB: "Kurnool",
  CNN: "Kannur",
  TRZ: "Tiruchirappalli",
  TCR: "Thoothukudi",
  WGC: "Warangal",
  NAG: "Nagpur",
  GOX: "Goa",
  GOI: "Goa",
  IXB: "Bagdogra",
  RDP: "Durgapur",
  IXD: "Prayagraj",
  JGB: "Jagdalpur",
  PAB: "Bilaspur",
  JSA: "Jaisalmer",
  DHM: "Dharamshala",
  KUU: "Kullu",
  HGI: "Itanagar",
  DXN: "Noida",
  IXI: "North Lakhimpur",
  HWR: "Ludhiana",
  KNU: "Kanpur",
  IXK: "Keshod",
  TEZ: "Tezpur",
  AIP: "Jalandhar",
  NNS: "Pithoragarh",
  SDW: "Sindhudurg",
};

const CREDIT = {
  text: "Live from adsb.lol's volunteers, routes from Virtual Radar Server",
  url: "https://adsb.lol",
  licence: "ODbL 1.0",
};

let clock = () => Date.now();

/// Asked before every adsb.lol request. registerLiveTracking sets it to
/// the allowance shared by every server copy.
let budget = async () => true;
let pausedUntil = 0;

const answers = new Map();
const asking = new Map();
const routes = new Map();
// Callsign -> until when its listed route isn't trusted.
const offRoute = new Map();
// Callsign -> until when its path for the day isn't read again: for where
// it took off, and near the end for where it came in from.
const startRead = new Map();
const endRead = new Map();

const numberOr = (value, otherwise = null) => {
  const n = Number(value);
  return value === null || value === undefined || value === "" || !Number.isFinite(n) ? otherwise : n;
};

const round = (n, places) => Math.round(n * 10 ** places) / 10 ** places;

function keepIn(map, key, value, keepMs) {
  map.set(key, { until: clock() + keepMs, value });
  if (map.size > 500) map.delete(map.keys().next().value);
  return value;
}

function kept(map, key) {
  const k = map.get(key);
  return k && clock() < k.until ? k : null;
}

const refused = (status, reason) => ({ status, body: { success: false, reason } });

// ------------------------------------------------------------
// THE FLIGHT ASKED FOR
// ------------------------------------------------------------

/// "6e 2346", "6E-2346", "IGO2346" -> { airline, iata, number, callsign },
/// the same for each spelling; null for an airline not in AIRLINES or a
/// number that can't be a flight's. A number with letters in it is a
/// radio name, not a ticket's: it is shown as it is.
function parseFlight(text) {
  const t = String(text || "").toUpperCase().replace(/[\s-]/g, "");
  let iata = null;
  let rest = null;

  const ticket = /^([A-Z0-9]{2})(\d{1,4}[A-Z]?)$/.exec(t);
  const radio = /^([A-Z]{3})(\d[A-Z0-9]{0,3})$/.exec(t);
  if (ticket && AIRLINES[ticket[1]]) [, iata, rest] = ticket;
  else if (radio && BY_RADIO_CODE[radio[1]]) [iata, rest] = [BY_RADIO_CODE[radio[1]], radio[2]];
  else return null;

  // Flight 0123 calls itself IGO123.
  const digits = /^\d+/.exec(rest)[0];
  if (Number(digits) === 0) return null;
  const n = String(Number(digits)) + rest.slice(digits.length);

  const [icao, airline] = AIRLINES[iata];
  const callsign = `${icao}${n}`;
  return {
    airline,
    iata,
    number: /^\d+[A-Z]?$/.test(n) && n.length <= 5 ? `${iata} ${n}` : callsign,
    callsign,
  };
}

/// True when [text] looks like a flight number at all, before the airline
/// is known: what a traveller may type.
const looksLikeFlight = (text) => /^[A-Z0-9]{2,3}[\s-]?\d[A-Z0-9]{0,3}$/i.test(String(text || "").trim());

// ------------------------------------------------------------
// MAPS
// ------------------------------------------------------------

const RAD = Math.PI / 180;

/// Kilometres between two places along the earth.
function km(a, b) {
  const dLat = (b.lat - a.lat) * RAD;
  const dLng = (b.lng - a.lng) * RAD;
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(a.lat * RAD) * Math.cos(b.lat * RAD) * Math.sin(dLng / 2) ** 2;
  return 2 * 6371 * Math.asin(Math.min(1, Math.sqrt(h)));
}

/// The compass direction from [a] to [b], 0-360.
function bearing(a, b) {
  const y = Math.sin((b.lng - a.lng) * RAD) * Math.cos(b.lat * RAD);
  const x =
    Math.cos(a.lat * RAD) * Math.sin(b.lat * RAD) -
    Math.sin(a.lat * RAD) * Math.cos(b.lat * RAD) * Math.cos((b.lng - a.lng) * RAD);
  return (Math.atan2(y, x) / RAD + 360) % 360;
}

const turnBetween = (a, b) => {
  const d = Math.abs(a - b) % 360;
  return d > 180 ? 360 - d : d;
};

// ------------------------------------------------------------
// ADSB.LOL AND THE ROUTE LIST
// ------------------------------------------------------------

/// One adsb.lol request: none while paused or once the allowance is used.
/// [good] says whether its answer is the kind asked for: planes heard, by
/// default.
async function adsbLol(path, good = (body) => Array.isArray(body?.ac)) {
  if (clock() < pausedUntil) return { refused: refused(503, "busy") };
  if (!(await budget())) return { refused: refused(503, "day-used") };

  let response;
  try {
    response = await fetch(`${ADSBLOL}${path}`, {
      headers: { Accept: "application/json", "User-Agent": USER_AGENT },
      signal: AbortSignal.timeout(10000),
    });
  } catch (error) {
    console.warn("[live-flight] adsb.lol could not be reached:", error.message);
    return { refused: refused(502, "unavailable") };
  }

  if (response.status === 429) {
    const wait = numberOr(response.headers?.get?.("retry-after"));
    pausedUntil = clock() + Math.min(PAUSE_MS.most, wait > 0 ? wait * 1000 : PAUSE_MS.usual);
    console.warn(`[live-flight] adsb.lol's limit reached: flight checks paused ${Math.round((pausedUntil - clock()) / MINUTE)} min.`);
    return { refused: refused(503, "busy") };
  }

  const body = await response.json().catch(() => null);
  if (!response.ok || !good(body)) {
    console.warn(`[live-flight] adsb.lol answered ${response.status}`);
    return { refused: refused(502, "unavailable") };
  }
  return { body };
}

function airportOf(a) {
  const lat = numberOr(a?.lat);
  const lng = numberOr(a?.lon);
  if (lat === null || lng === null || (!a?.iata && !a?.icao)) return null;
  const code = String(a.iata || a.icao);
  return {
    code,
    city: CITY_BY_CODE[code] || String(a.location || a.name || code).trim(),
    lat: round(lat, 4),
    lng: round(lng, 4),
  };
}

/// The airports the flight called [callsign] flies through, in order:
/// kept 12 hours, a route the list doesn't have 6 hours. Null when unknown.
async function routeOf(callsign) {
  const k = kept(routes, callsign);
  if (k) return k.value;

  let route = null;
  let keepMs = ROUTE_KEEP.unknown;
  try {
    const response = await fetch(`${ROUTE_FILES}/${callsign.slice(0, 2)}/${callsign}.json`, {
      headers: { Accept: "application/json", "User-Agent": USER_AGENT },
      signal: AbortSignal.timeout(6000),
    });
    if (response.ok) {
      const body = await response.json().catch(() => null);
      const airports = (Array.isArray(body?._airports) ? body._airports : []).map(airportOf).filter(Boolean);
      if (String(body?.callsign || "").toUpperCase() === callsign && airports.length >= 2) {
        route = airports;
        keepMs = ROUTE_KEEP.found;
      }
    } else if (response.status !== 404) {
      keepMs = ROUTE_KEEP.failed;
    }
  } catch (error) {
    console.warn("[live-flight] route list could not be read:", error.message);
    keepMs = ROUTE_KEEP.failed;
  }
  return keepIn(routes, callsign, route, keepMs);
}

// ------------------------------------------------------------
// THE ANSWER
// ------------------------------------------------------------

/// The plane heard most recently under the name asked for, as adsb.lol
/// gave it. Null when none was heard.
function heardOf(body) {
  return (
    body.ac
      .filter((a) => Number.isFinite(a?.lat) && Number.isFinite(a?.lon))
      .sort((a, b) => numberOr(a.seen_pos, 1e9) - numberOr(b.seen_pos, 1e9))[0] || null
  );
}

/// The plane heard most recently under the name asked for, cut down to
/// what a traveller reads. Null when none was heard.
function planeOf(body) {
  const nowMs = numberOr(body.now, clock());
  const a = heardOf(body);
  if (!a) return null;

  const onGround = a.alt_baro === "ground";
  const rate = numberOr(a.baro_rate, numberOr(a.geom_rate));
  const heading = numberOr(a.track, numberOr(a.true_heading));
  return {
    lat: round(a.lat, 4),
    lng: round(a.lon, 4),
    onGround,
    altitudeFt: onGround ? 0 : numberOr(a.alt_baro, numberOr(a.alt_geom)),
    speedKmh: Number.isFinite(a.gs) ? Math.round(a.gs * 1.852) : null,
    headingDeg: heading === null ? null : Math.round(heading) % 360,
    vertical: onGround || rate === null ? null : rate > 300 ? "climbing" : rate < -300 ? "descending" : "level",
    type: TYPES[a.t] || null,
    heardAt: new Date(nowMs - numberOr(a.seen_pos, 0) * 1000).toISOString(),
  };
}

/// Which part of [route] the plane is on, or null when it isn't on the
/// route at all: then the route list's route is another flight's.
function legOf(route, plane) {
  if (plane.onGround) {
    let at = -1;
    let nearest = Infinity;
    route.forEach((airport, i) => {
      const d = km(plane, airport);
      if (d < nearest) [at, nearest] = [i, d];
    });
    if (nearest > AT_AIRPORT_KM) return null;
    const last = route.length - 1;
    if (at === 0) return { from: route[0], to: route[1], phase: "not-taken-off" };
    if (at === last) return { from: route[last - 1], to: route[last], phase: "landed" };
    return { from: route[0], to: route[last], at: route[at], phase: "stopover" };
  }

  // In the air: the leg it is least out of its way on.
  let leg = -1;
  let detour = Infinity;
  for (let i = 0; i + 1 < route.length; i++) {
    const d = km(route[i], plane) + km(plane, route[i + 1]) - km(route[i], route[i + 1]);
    if (d < detour) [leg, detour] = [i, d];
  }
  const from = route[leg];
  const to = route[leg + 1];
  if (detour > Math.max(150, 0.3 * km(from, to))) return null;

  // Near the end the detour test can't tell where it came from: the side
  // can (27 Dec 2026: AXB2404's list said Bengaluru to Hyderabad, but the
  // plane came in from the east; 62 km out it was 94 degrees round from
  // the way to Bengaluru, past Hyderabad's far side).
  if (km(plane, to) > NEAR_KM && turnBetween(bearing(to, from), bearing(to, plane)) > 90) return null;
  if (km(plane, from) > NEAR_KM && turnBetween(bearing(from, to), bearing(from, plane)) > 90) return null;

  // Cruising, far from landing: it must be heading that way.
  const left = km(plane, to);
  const cruising = plane.altitudeFt !== null && plane.altitudeFt > 15000;
  if (cruising && left > 150 && plane.headingDeg !== null && turnBetween(plane.headingDeg, bearing(plane, to)) > 90) {
    return null;
  }

  // Low and still climbing, it took off near here; low and coming down,
  // it lands near here (27 Dec 2026: IGO5127's list said Bhubaneswar to
  // Mumbai, but the plane was climbing through 12,675 ft beside
  // Vijayawada, 688 km from Bhubaneswar). Climbing again near where it
  // lands, it may have gone round to land again.
  const height = plane.altitudeFt;
  if (plane.vertical === "climbing" && height !== null && height < CLIMB_FT && km(plane, from) > CLIMB_KM && left > 2 * NEAR_KM) {
    return null;
  }
  if (plane.vertical === "descending" && height !== null && height < DESCENT_FT && left > DESCENT_KM) return null;

  const low = plane.altitudeFt !== null && plane.altitudeFt < 8000;
  return { from, to, phase: left < 40 && low ? "landing" : "in-air" };
}

/// About when the plane lands at [to], from the distance left and its
/// speed: the last LAST_KM take about LAST_MINUTES. Still climbing after
/// take-off, it is slower now than it will be.
function landingAt(plane, to) {
  if (plane.onGround || !(plane.speedKmh >= 150)) return null;
  const left = km(plane, to);
  const climbing = plane.vertical === "climbing" && plane.altitudeFt !== null && plane.altitudeFt < 25000;
  const cruiseKmh = climbing ? Math.max(plane.speedKmh, 780) : plane.speedKmh;
  const minutes =
    left > LAST_KM ? ((left - LAST_KM) / cruiseKmh) * 60 + LAST_MINUTES : Math.max(2, (left / LAST_KM) * LAST_MINUTES);

  const from = Date.parse(plane.heardAt);
  const step = minutes > 20 ? 5 * MINUTE : MINUTE;
  const at = Math.round((from + minutes * MINUTE) / step) * step;
  return {
    at: new Date(at).toISOString(),
    inMinutes: Math.max(1, Math.round((at - clock()) / MINUTE)),
    estimate: true,
  };
}

/// Heard off its listed route today: the list isn't trusted for it, even
/// when it is near enough to an airport to be on any side of it.
function offRouteNow(callsign) {
  const until = offRoute.get(callsign);
  if (until === undefined) return false;
  if (until > clock()) return true;
  offRoute.delete(callsign);
  return false;
}

function rememberOffRoute(callsign) {
  if (offRoute.size >= OFF_ROUTE_MOST) {
    for (const [cs, until] of offRoute) if (until <= clock()) offRoute.delete(cs);
    if (offRoute.size >= OFF_ROUTE_MOST) offRoute.clear();
  }
  offRoute.set(callsign, clock() + OFF_ROUTE_KEEP_MS);
}

const isPoint = (p) => Array.isArray(p) && Number.isFinite(p[0]) && Number.isFinite(p[1]) && Number.isFinite(p[2]);
const pointAt = (p) => ({ lat: p[1], lng: p[2] });

/// Where this flight took off, told by its plane's path for the day
/// ([trace], readsb's points: seconds, lat, lon, altitude or "ground",
/// speed, track, flags): readsb marks the point each new flight begins
/// (flag 2). "here" when the path since was heard all the way and began
/// on the ground or low near [leg.from]; "elsewhere" when it began low
/// somewhere else; "unknown" when the path can't tell.
function tookOff(trace, leg) {
  let start = trace.length - 1;
  while (start >= 0 && !(trace[start][6] & 2)) start--;
  if (start < 0) return "unknown";

  const first = trace[start];
  for (let i = start + 1; i < trace.length; i++) {
    // Unheard a while, it may have landed and taken off again; on the
    // ground away from where this flight began, it did.
    if (trace[i][0] - trace[i - 1][0] > TRACE_GAP_S) return "unknown";
    if (trace[i][3] === "ground" && km(pointAt(trace[i]), pointAt(first)) > TOOK_OFF_KM) return "unknown";
  }
  const low = first[3] === "ground" || (Number.isFinite(first[3]) && first[3] < TOOK_OFF_FT);
  // First heard high, it took off out of hearing; beside the airport it
  // lands at, it may have gone round to land again.
  if (!low || km(pointAt(first), leg.to) <= TOOK_OFF_KM) return "unknown";
  return km(pointAt(first), leg.from) <= TOOK_OFF_KM ? "here" : "elsewhere";
}

/// Near the airport it lands at, a plane may be on any side of it,
/// turning to land: its last quarter of an hour says where it came in
/// from. True when from the far side of the airport, so not from where
/// the list says (27 Dec 2026: AXB2404, listed from Bengaluru, came in
/// from the east).
function cameInFarSide(trace, leg) {
  const last = trace[trace.length - 1][0];
  return trace.some((p) => {
    if (last - p[0] > TAIL_S) return false;
    const at = pointAt(p);
    return km(at, leg.to) > NEAR_KM && turnBetween(bearing(leg.to, leg.from), bearing(leg.to, at)) > 90;
  });
}

function readUntil(map, callsign) {
  if (map.size >= OFF_ROUTE_MOST) {
    for (const [cs, until] of map) if (until <= clock()) map.delete(cs);
    if (map.size >= OFF_ROUTE_MOST) map.clear();
  }
  map.set(callsign, clock() + TRACE_OK_KEEP_MS);
}

/// True when the plane's path for the day says it isn't on [leg]: it took
/// off somewhere else, or near the end came in from the far side. Asked of
/// adsb.lol once a flight for where it took off, and once near the end.
/// A path that can't be read, or can't tell, leaves the route standing.
async function pathSaysOtherwise(hex, leg, callsign, { flying, nearTheEnd }) {
  const start = flying && !(startRead.get(callsign) > clock());
  const end = nearTheEnd && !(endRead.get(callsign) > clock());
  if ((!start && !end) || !/^[0-9a-f]{6}$/i.test(String(hex || ""))) return false;

  const asked = await adsbLol(`/1/trace/full/${String(hex).toLowerCase()}`, (body) => Array.isArray(body?.trace));
  const trace = asked.refused ? [] : asked.body.trace.filter(isPoint);
  if (!trace.length) return false;

  const began = start ? tookOff(trace, leg) : null;
  if (began === "elsewhere") return true;
  if (end && cameInFarSide(trace, leg)) return true;

  if (start) readUntil(startRead, callsign);
  // Took off where the list says and heard all the way since: on its route.
  if (end || began === "here") readUntil(endRead, callsign);
  return false;
}

function flightAnswer(flight, plane, route, leg) {
  const phase = leg ? leg.phase : plane.onGround ? "on-ground" : "in-air";
  const flying = phase === "in-air" || phase === "landing";
  return {
    success: true,
    flight,
    route: leg ? { from: leg.from, to: leg.to, stops: route } : null,
    at: leg?.at || null,
    phase,
    plane,
    distanceLeftKm: leg && flying ? Math.round(km(plane, leg.to)) : null,
    lands: leg && flying ? landingAt(plane, leg.to) : null,
    credit: CREDIT,
    readAt: new Date(clock()).toISOString(),
  };
}

async function askFlight(flight) {
  const asked = await adsbLol(`/v2/callsign/${flight.callsign}`);
  if (asked.refused) return asked.refused;

  const plane = planeOf(asked.body);
  if (!plane) {
    return keepIn(answers, flight.callsign, { status: 200, body: { success: false, reason: "not-seen", flight } }, PLANE_KEEP_MS);
  }
  const listed = await routeOf(flight.callsign);
  let route = listed && !offRouteNow(flight.callsign) ? listed : null;
  let leg = route ? legOf(route, plane) : null;
  if (route && !leg && !plane.onGround) rememberOffRoute(flight.callsign);

  const flying = Boolean(leg) && (leg.phase === "in-air" || leg.phase === "landing");
  const nearTheEnd = Boolean(leg) && (leg.phase === "landed" || (flying && km(plane, leg.to) <= NEAR_KM));
  if (
    (flying || nearTheEnd) &&
    (await pathSaysOtherwise(heardOf(asked.body)?.hex, leg, flight.callsign, { flying, nearTheEnd }))
  ) {
    rememberOffRoute(flight.callsign);
    route = null;
    leg = null;
  }
  return keepIn(answers, flight.callsign, { status: 200, body: flightAnswer(flight, plane, route, leg) }, PLANE_KEEP_MS);
}

/// Where [flight] (from parseFlight) is now: the kept answer, or adsb.lol
/// asked once however many people ask at the same moment.
async function flightLive(flight) {
  const k = kept(answers, flight.callsign);
  if (k) return k.value;

  if (!asking.has(flight.callsign)) {
    asking.set(
      flight.callsign,
      askFlight(flight).finally(() => asking.delete(flight.callsign)),
    );
  }
  return asking.get(flight.callsign);
}

/// registerLiveTracking: the allowance asked before each adsb.lol request.
function setFlightBudget(ask) {
  budget = typeof ask === "function" ? ask : async () => true;
}

/// Tests only: forget everything read, and set the clock.
function resetForTests(time) {
  answers.clear();
  asking.clear();
  routes.clear();
  offRoute.clear();
  startRead.clear();
  endRead.clear();
  budget = async () => true;
  pausedUntil = 0;
  clock = typeof time === "function" ? time : () => Date.now();
}

module.exports = {
  flightLive,
  parseFlight,
  looksLikeFlight,
  setFlightBudget,
  resetForTests,
  ADSBLOL,
  ROUTE_FILES,
  AIRLINES,
  CREDIT,
  _legOf: legOf,
  _tookOff: tookOff,
  _landingAt: landingAt,
  _km: km,
};
