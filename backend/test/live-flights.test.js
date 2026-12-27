// node --test test/
//
// /api/live/flight/:number: adsb.lol's open flight data and Virtual Radar
// Server's route list, both stubbed out with answers they gave on
// 27 Dec 2026.

const test = require("node:test");
const assert = require("node:assert/strict");

const live = require("../live-tracking.js");
const flights = require("../live-flights.js");

function routes(options) {
  const r = {};
  live.registerLiveTracking(
    {
      get: (path, handler) => (r[path] = handler),
      post: (path, handler) => (r[`POST ${path}`] = handler),
    },
    options,
  );
  return r;
}

async function call(handler, req) {
  const out = { status: 200, headers: {} };
  const res = {
    set(name, value) {
      out.headers[name] = value;
      return this;
    },
    status(code) {
      out.status = code;
      return this;
    },
    json(body) {
      out.body = body;
      return this;
    },
  };
  await handler({ headers: {}, params: {}, query: {}, socket: { remoteAddress: `t${Math.random()}` }, ...req }, res);
  return out;
}

const answer = (status, body, headers = {}) => ({
  ok: status >= 200 && status < 300,
  status,
  headers: { get: (name) => headers[name.toLowerCase()] ?? null },
  json: async () => body,
});

// adsb.lol's clock when it answered: 27 Dec 2026, 7:32 PM India time.
const NOW = 1798380140500;

/// fetch answered by [reply] for every address, with adsb.lol's clock.
function stub(t, reply) {
  const realFetch = global.fetch;
  const asked = [];
  global.fetch = async (url) => {
    asked.push(String(url));
    return reply(String(url));
  };
  t.after(() => {
    global.fetch = realFetch;
    live.resetForTests();
  });
  live.resetForTests(() => NOW);
  return asked;
}

/// IndiGo's 6E 2346 as adsb.lol heard it: cruising south over Anantapur.
const plane = (extra = {}) => ({
  hex: "801421",
  flight: "IGO2346 ",
  t: "A21N",
  alt_baro: 33000,
  gs: 401.2,
  track: 178.14,
  baro_rate: 0,
  lat: 14.007289,
  lon: 77.668329,
  seen_pos: 0.44,
  ...extra,
});
const heard = (...ac) => ({ now: NOW, ac });

const DEL = { name: "Indira Gandhi International Airport", icao: "VIDP", iata: "DEL", location: "New Delhi", lat: 28.5665, lon: 77.103104 };
const CJB = { name: "Coimbatore International Airport", icao: "VOCB", iata: "CJB", location: "Coimbatore", lat: 11.03, lon: 77.043404 };
const ROUTE_2346 = { callsign: "IGO2346", airline_code: "IGO", _airport_codes_iata: "DEL-CJB", _airports: [DEL, CJB] };

const flightOf = (r, number, who) =>
  call(r["/api/live/flight/:number"], { params: { number }, headers: who ? { who } : {} });

test("flight numbers as travellers type them: one radio name each", () => {
  const indigo = { airline: "IndiGo", iata: "6E", number: "6E 2346", callsign: "IGO2346" };
  assert.deepEqual(flights.parseFlight("6e 2346"), indigo);
  assert.deepEqual(flights.parseFlight("6E-2346"), indigo);
  assert.deepEqual(flights.parseFlight("IGO2346"), indigo, "the radio name, the same flight");
  assert.deepEqual(flights.parseFlight("AI 0503"), { airline: "Air India", iata: "AI", number: "AI 503", callsign: "AIC503" });
  assert.equal(flights.parseFlight("AIC8QA").number, "AIC8QA", "a radio name with letters isn't a ticket's number");
  assert.equal(flights.parseFlight("9I 501").callsign, "LLR501");
  assert.equal(flights.parseFlight("OG 115").airline, "Star Air");
  assert.equal(flights.parseFlight("XX 123"), null, "an airline not known");
  assert.equal(flights.parseFlight("6E 0"), null);
  assert.equal(flights.parseFlight("hello"), null);
});

test("a flight in the air: where it is, its route, and about when it lands", async (t) => {
  const asked = stub(t, (url) =>
    url.includes("vrs-standing-data") ? answer(200, ROUTE_2346) : answer(200, heard(plane())),
  );
  const r = routes();

  const out = await flightOf(r, "6E 2346");
  assert.equal(out.status, 200);
  assert.equal(out.headers["Cache-Control"], "private, no-store");
  const b = out.body;
  assert.equal(b.success, true);
  assert.deepEqual(b.flight, { airline: "IndiGo", iata: "6E", number: "6E 2346", callsign: "IGO2346" });
  assert.equal(b.phase, "in-air");
  assert.equal(b.route.from.code, "DEL");
  assert.equal(b.route.from.city, "Delhi", "the city travellers say, not the route list's");
  assert.equal(b.route.to.code, "CJB");
  assert.equal(b.plane.altitudeFt, 33000);
  assert.equal(b.plane.speedKmh, 743);
  assert.equal(b.plane.headingDeg, 178);
  assert.equal(b.plane.vertical, "level");
  assert.equal(b.plane.type, "Airbus A321neo");
  assert.equal(b.plane.heardAt, new Date(NOW - 440).toISOString());
  assert.ok(b.distanceLeftKm > 330 && b.distanceLeftKm < 345, `${b.distanceLeftKm} km left`);

  // 338 km at 743 km/h, the last 120 km in 18 minutes: 36 minutes,
  // rounded to five.
  assert.equal(b.lands.estimate, true);
  assert.ok(b.lands.inMinutes >= 33 && b.lands.inMinutes <= 40, `${b.lands.inMinutes} min`);
  assert.equal(new Date(b.lands.at).getUTCMinutes() % 5, 0);
  assert.equal(b.credit.licence, "ODbL 1.0");

  assert.match(asked[0], /^https:\/\/api\.adsb\.lol\/v2\/callsign\/IGO2346$/);
  assert.match(asked[1], /^https:\/\/vrs-standing-data\.adsb\.lol\/routes\/IG\/IGO2346\.json$/);

  // Kept a minute, for everyone, whichever way the number is typed.
  await flightOf(r, "IGO2346");
  assert.equal(asked.length, 2);
});

test("a plane heard under a name another flight uses: no route rather than a wrong one", async (t) => {
  // Heading north-east over the Bay of Bengal: not on its way from Delhi
  // to Coimbatore.
  stub(t, (url) =>
    url.includes("vrs-standing-data")
      ? answer(200, ROUTE_2346)
      : answer(200, heard(plane({ lat: 15.5, lon: 85.2, track: 40 }))),
  );
  const b = (await flightOf(routes(), "6E2346")).body;
  assert.equal(b.success, true);
  assert.equal(b.route, null);
  assert.equal(b.lands, null);
  assert.equal(b.distanceLeftKm, null);
  assert.equal(b.phase, "in-air");

  // Cruising away from where it lands, close to the line between them.
  flights.resetForTests(() => NOW);
  const leg = flights._legOf(
    [
      { code: "DEL", lat: 28.5665, lng: 77.1031 },
      { code: "CJB", lat: 11.03, lng: 77.0434 },
    ],
    { lat: 20, lng: 77.2, onGround: false, altitudeFt: 35000, headingDeg: 2 },
  );
  assert.equal(leg, null, "flying north, away from Coimbatore");
});

test("a route list with the right airport but another start: no route, even near the end", async (t) => {
  // Air India Express's AXB2404 on 27 Dec 2026: the route list said
  // Bengaluru to Hyderabad, but the plane came in from the east. At
  // 8:08 PM it was 202 km east of Hyderabad; at 8:21 PM, 62 km.
  const BLR = { iata: "BLR", icao: "VOBL", name: "Kempegowda International Airport", location: "Bangalore", lat: 13.1979, lon: 77.706299 };
  const HYD = { iata: "HYD", icao: "VOHS", name: "Rajiv Gandhi International Airport", location: "Hyderabad", lat: 17.231318, lon: 78.429855 };
  const ROUTE_2404 = { callsign: "AXB2404", airline_code: "AXB", _airport_codes_iata: "BLR-HYD", _airports: [BLR, HYD] };
  const ix = (extra) => ({ hex: "800c1b", flight: "AXB2404 ", t: "B38M", gs: 308, seen_pos: 0.5, ...extra });

  let where = ix({ lat: 17.1758, lon: 79.0097, alt_baro: 13075, track: 266, baro_rate: -1100 });
  const asked = stub(t, (url) =>
    url.includes("vrs-standing-data") ? answer(200, ROUTE_2404) : answer(200, { now: time, ac: [where] }),
  );
  let time = NOW;
  live.resetForTests(() => time);
  const r = routes();

  let b = (await flightOf(r, "IX 2404")).body;
  assert.equal(b.success, true);
  assert.equal(b.route, null, "62 km out, on the far side of Hyderabad from Bengaluru");
  assert.equal(b.lands, null);
  assert.equal(b.distanceLeftKm, null);

  // Three minutes on, 25 km out: near enough to be turning to land from
  // any side, but it was heard off this route, so the list isn't trusted.
  time += 3 * 60 * 1000;
  where = ix({ lat: 17.2, lon: 78.665, alt_baro: 6000, track: 268, baro_rate: -900 });
  b = (await flightOf(r, "IX 2404")).body;
  assert.equal(asked.filter((u) => u.includes("api.adsb.lol")).length, 2, "asked again: the minute was up");
  assert.equal(b.route, null, "remembered for the day");

  // The next day's flight, the memory gone: trusted again.
  time += 7 * 60 * 60 * 1000;
  where = ix({ lat: 16.697, lon: 78.259, alt_baro: 12000, track: 25, baro_rate: -1000 });
  b = (await flightOf(r, "IX 2404")).body;
  assert.equal(b.route.from.code, "BLR", "62 km out on Bengaluru's side: on its way from there");
});

test("near the airport it lands at: its last minutes say where it came from", async (t) => {
  const BLR = { iata: "BLR", icao: "VOBL", name: "Kempegowda International Airport", location: "Bangalore", lat: 13.1979, lon: 77.706299 };
  const HYD = { iata: "HYD", icao: "VOHS", name: "Rajiv Gandhi International Airport", location: "Hyderabad", lat: 17.231318, lon: 78.429855 };
  const ROUTE_2404 = { callsign: "AXB2404", airline_code: "AXB", _airport_codes_iata: "BLR-HYD", _airports: [BLR, HYD] };
  // AXB2404 at 8:30 PM, 27 Dec 2026: 13 km from Hyderabad, coming down.
  const ix = { hex: "801643", flight: "AXB2404 ", t: "B38M", alt_baro: 6125, gs: 236.5, track: 291, baro_rate: -900, lat: 17.1428, lon: 78.3491, seen_pos: 0.4 };
  // Its recent trace, as adsb.lol gave it: from 95 km east of Hyderabad.
  const cameFromEast = {
    icao: "801643",
    timestamp: NOW / 1000 - 1100,
    trace: [
      [294.62, 17.195605, 79.323398, 16425, 309.7, 266.1],
      [833.7, 17.146213, 78.551658, 8800, 263.7, 265.9],
    ],
  };
  const cameFromBengaluru = {
    icao: "801643",
    timestamp: NOW / 1000 - 900,
    trace: [
      [0, 16.55, 78.25, 15000, 300, 18],
      [400, 16.95, 78.36, 9000, 270, 15],
    ],
  };

  let trace = answer(200, cameFromEast);
  let time = NOW;
  const asked = stub(t, (url) =>
    url.includes("vrs-standing-data")
      ? answer(200, ROUTE_2404)
      : url.includes("/1/trace/recent/")
        ? trace
        : answer(200, { now: time, ac: [ix] }),
  );
  live.resetForTests(() => time);
  let r = routes();

  let b = (await flightOf(r, "IX 2404")).body;
  assert.ok(asked.includes("https://api.adsb.lol/1/trace/recent/801643"), "asked where it came from");
  assert.equal(b.route, null, "it came in from the east, not from Bengaluru");
  assert.equal(b.lands, null);

  // A minute on: remembered, and its trace isn't asked again.
  time += 2 * 60 * 1000;
  b = (await flightOf(r, "IX 2404")).body;
  assert.equal(b.route, null);
  assert.equal(asked.filter((u) => u.includes("/1/trace/")).length, 1);

  // A flight that did come from Bengaluru: its route stands, checked once.
  live.resetForTests(() => time);
  r = routes();
  trace = answer(200, cameFromBengaluru);
  const before = asked.filter((u) => u.includes("/1/trace/")).length;
  b = (await flightOf(r, "IX 2404")).body;
  assert.equal(b.route.from.code, "BLR");
  assert.equal(b.phase, "landing");
  time += 2 * 60 * 1000;
  await flightOf(r, "IX 2404");
  assert.equal(asked.filter((u) => u.includes("/1/trace/")).length, before + 1, "its trace asked once");

  // No trace to read: the route stands, as it looks now.
  live.resetForTests(() => time);
  r = routes();
  trace = answer(404, { error: "not found" });
  b = (await flightOf(r, "IX 2404")).body;
  assert.equal(b.route.from.code, "BLR");
});

test("past the turns near each airport, a plane is on its leg's side of both", () => {
  const BLR = { code: "BLR", lat: 13.1979, lng: 77.7063 };
  const HYD = { code: "HYD", lat: 17.2313, lng: 78.4299 };
  const at = (lat, lng, altitudeFt, headingDeg) => ({ lat, lng, onGround: false, altitudeFt, headingDeg });

  assert.equal(flights._legOf([BLR, HYD], at(16.697, 78.259, 12000, 25)).phase, "in-air", "62 km out, Bengaluru's side");
  assert.equal(flights._legOf([BLR, HYD], at(17.2313, 79.014, 12000, 270)), null, "62 km out, the far side");
  assert.equal(
    flights._legOf([BLR, HYD], at(17.2313, 78.713, 5000, 270)).phase,
    "landing",
    "30 km out on the far side: turning to land on runway 27",
  );
  assert.equal(flights._legOf([BLR, HYD], at(12.477, 77.7063, 12000, 180)), null, "80 km south of Bengaluru, flying south");
  assert.equal(flights._legOf([BLR, HYD], at(13.45, 77.62, 9000, 200)).phase, "in-air", "28 km out of Bengaluru, still turning");
});

test("on the ground: not taken off yet, landed, or at a stop on the way", async (t) => {
  const IXA = { iata: "IXA", icao: "VEAT", name: "Agartala Airport", location: "Agartala", lat: 23.886999, lon: 91.240402 };
  const IXB = { iata: "IXB", icao: "VEBD", name: "Bagdogra Airport", location: "Siliguri", lat: 26.6812, lon: 88.328598 };
  const BLR = { iata: "BLR", icao: "VOBL", name: "Bengaluru International Airport", location: "Bangalore", lat: 13.1979, lon: 77.706299 };
  let where = { lat: 23.889, lon: 91.243 };
  stub(t, (url) =>
    url.includes("vrs-standing-data")
      ? answer(200, { callsign: "AXB2963", _airports: [IXA, IXB, BLR] })
      : answer(200, heard(plane({ flight: "AXB2963", alt_baro: "ground", gs: 12, ...where }))),
  );
  const r = routes();

  const atStart = (await flightOf(r, "IX 2963")).body;
  assert.equal(atStart.phase, "not-taken-off");
  assert.equal(atStart.route.from.code, "IXA");
  assert.equal(atStart.route.to.code, "IXB");
  assert.equal(atStart.plane.altitudeFt, 0);
  assert.equal(atStart.lands, null);

  live.resetForTests(() => NOW);
  where = { lat: 26.684, lon: 88.33 };
  const atStop = (await flightOf(routes(), "IX 2963")).body;
  assert.equal(atStop.phase, "stopover");
  assert.equal(atStop.at.code, "IXB");
  assert.equal(atStop.route.to.city, "Bengaluru", "the name India uses now");

  live.resetForTests(() => NOW);
  where = { lat: 13.2, lon: 77.71 };
  const atEnd = (await flightOf(routes(), "IX 2963")).body;
  assert.equal(atEnd.phase, "landed");
  assert.equal(atEnd.route.from.code, "IXB");
  assert.equal(atEnd.route.to.code, "BLR");
});

test("on its last leg, about to land: a few minutes", async (t) => {
  stub(t, (url) =>
    url.includes("vrs-standing-data")
      ? answer(200, { callsign: "IGO6303", _airports: [
          { iata: "GOP", icao: "VEGK", name: "Gorakhpur Airport", location: "Gorakhpur", lat: 26.7397, lon: 83.449699 },
          { iata: "BLR", icao: "VOBL", name: "Bengaluru International Airport", location: "Bangalore", lat: 13.1979, lon: 77.706299 },
        ] })
      : answer(200, heard(plane({ flight: "IGO6303", alt_baro: 6350, gs: 183.8, track: 165.51, baro_rate: -640, lat: 13.219579, lon: 77.475393 }))),
  );
  const b = (await flightOf(routes(), "6E 6303")).body;
  assert.equal(b.phase, "landing");
  assert.equal(b.plane.vertical, "descending");
  assert.ok(b.lands.inMinutes >= 2 && b.lands.inMinutes <= 6, `${b.lands.inMinutes} min`);
});

test("a flight not heard, a route not known, and numbers that aren't flights", async (t) => {
  let ac = [];
  const asked = stub(t, (url) => (url.includes("vrs-standing-data") ? answer(404, null) : answer(200, heard(...ac))));
  const r = routes();

  const notHeard = await flightOf(r, "6E 2346");
  assert.equal(notHeard.status, 200);
  assert.deepEqual(notHeard.body, {
    success: false,
    reason: "not-seen",
    flight: { airline: "IndiGo", iata: "6E", number: "6E 2346", callsign: "IGO2346" },
  });

  live.resetForTests(() => NOW);
  ac = [plane({ flight: "SEJ8169" })];
  const noRoute = (await flightOf(routes(), "SG 8169")).body;
  assert.equal(noRoute.success, true);
  assert.equal(noRoute.route, null);
  assert.equal(noRoute.phase, "in-air");

  const before = asked.length;
  const unknownAirline = await flightOf(r, "XY 123");
  assert.equal(unknownAirline.status, 400);
  assert.equal(unknownAirline.body.reason, "unknown-airline");
  assert.equal((await flightOf(r, "../../etc")).body.reason, "bad-number");
  assert.equal((await flightOf(r, "")).body.reason, "bad-number");
  assert.equal(asked.length, before, "adsb.lol isn't asked for those");
});

test("adsb.lol's limit reached, or today's allowance used: busy, and it isn't asked", async (t) => {
  const asked = stub(t, () => answer(429, null, { "retry-after": "120" }));
  const r = routes();

  const busy = await flightOf(r, "6E 2346");
  assert.equal(busy.status, 503);
  assert.equal(busy.body.reason, "busy");
  assert.equal((await flightOf(r, "AI 503")).body.reason, "busy");
  assert.equal(asked.length, 1, "paused for as long as adsb.lol asks");

  live.resetForTests(() => NOW);
  let allowed = 0;
  const r2 = routes({ flightBudget: async () => (allowed += 1) <= 0 });
  const dayUsed = await flightOf(r2, "6E 2346");
  assert.equal(dayUsed.status, 503);
  assert.equal(dayUsed.body.reason, "day-used");
  assert.equal(asked.length, 1);
});

test("adsb.lol failing: unavailable, and not kept", async (t) => {
  let fail = true;
  const asked = stub(t, (url) => {
    if (url.includes("vrs-standing-data")) return answer(200, ROUTE_2346);
    if (fail) throw new Error("connect ETIMEDOUT");
    return answer(200, heard(plane()));
  });
  const r = routes();

  const out = await flightOf(r, "6E 2346");
  assert.equal(out.status, 502);
  assert.equal(out.body.reason, "unavailable");

  fail = false;
  assert.equal((await flightOf(r, "6E 2346")).body.success, true, "asked again");
  assert.equal(asked.filter((u) => u.includes("api.adsb.lol")).length, 2);
});

test("flight checks a day, apart from train checks: used only by an answer", async (t) => {
  stub(t, (url) => {
    if (url.includes("vrs-standing-data")) return answer(200, ROUTE_2346);
    if (url.includes("IGO9999")) return answer(200, heard());
    return answer(200, heard(plane()));
  });

  const used = new Map();
  const tries = new Map();
  const add = (map, key) => map.set(key, (map.get(key) || 0) + 1).get(key);
  const people = {
    whoIs: async (req) => (req.headers.who ? { userId: req.headers.who, tier: req.headers.who === "gold" ? "premium" : "free" } : { userId: null }),
    used: async ({ userId }, kind) => used.get(`${kind}:${userId}`) || 0,
    use: async ({ userId }, kind) => add(used, `${kind}:${userId}`),
    attempt: async ({ userId }, limit, kind) => add(tries, `${kind}:${userId}`) <= limit,
  };
  const r = routes({
    people,
    limits: { free: 2, premium: 5, misses: 3 },
    flightLimits: { free: 2, premium: 5, misses: 3 },
  });

  assert.equal((await flightOf(r, "6E 2346")).status, 401, "signed in only");

  const first = await flightOf(r, "6E 2346", "u1");
  assert.deepEqual(first.body.checks, { left: 1, limit: 2, premium: false, premiumLimit: 5 });

  const notHeard = await flightOf(r, "6E 9999", "u1");
  assert.equal(notHeard.body.reason, "not-seen");
  assert.equal(used.get("flight:u1"), 1, "a flight not heard uses no check");

  assert.equal((await flightOf(r, "6E 2346", "u1")).body.checks.left, 0);
  const over = await flightOf(r, "6E 2346", "u1");
  assert.equal(over.status, 429);
  assert.equal(over.body.reason, "no-checks-left");

  // Train checks are still all there.
  assert.equal(used.get("train:u1"), undefined);
  const left = await call(r["/api/live/checks"], { headers: { who: "u1" } });
  assert.deepEqual(left.body, {
    success: true,
    signedIn: true,
    checks: { left: 2, limit: 2, premium: false, premiumLimit: 5 },
    flightChecks: { left: 0, limit: 2, premium: false, premiumLimit: 5 },
  });

  const gold = await flightOf(r, "6E 2346", "gold");
  assert.deepEqual(gold.body.checks, { left: 4, limit: 5, premium: true, premiumLimit: 5 });
});

test("the landing estimate: from the distance left and speed, slower climbing out", () => {
  flights.resetForTests(() => NOW);
  const heardAt = new Date(NOW).toISOString();
  const BLR = { lat: 13.1979, lng: 77.7063 };

  // 25 km out, coming in to land.
  const near = flights._landingAt({ lat: 13.2196, lng: 77.4754, speedKmh: 340, onGround: false, altitudeFt: 6350, vertical: "descending", heardAt }, BLR);
  assert.ok(near.inMinutes >= 3 && near.inMinutes <= 5, `${near.inMinutes}`);

  // Just off the ground at Hyderabad, still climbing at 550 km/h: as if at
  // cruising speed, not its speed now.
  const hyd = { lat: 17.24, lng: 78.43, speedKmh: 550, onGround: false, altitudeFt: 12000, vertical: "climbing", heardAt };
  const climbing = flights._landingAt(hyd, BLR);
  const slow = flights._landingAt({ ...hyd, vertical: "level" }, BLR);
  assert.ok(climbing.inMinutes < slow.inMinutes);
  assert.ok(climbing.inMinutes >= 40 && climbing.inMinutes <= 55, `${climbing.inMinutes}`);

  assert.equal(flights._landingAt({ ...hyd, onGround: true }, BLR), null);
  assert.equal(flights._landingAt({ ...hyd, speedKmh: null }, BLR), null);
});
