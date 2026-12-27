// node --test test/
//
// /api/live/...: RailRadar's live train status and reclaim.city's APSRTC
// bus feed, with both stubbed out.

const test = require("node:test");
const assert = require("node:assert/strict");

const live = require("../live-tracking.js");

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
  text: async () => body,
});

function stub(t, reply) {
  const realFetch = global.fetch;
  const realKey = process.env.RAILRADAR_API_KEY;
  const asked = [];
  process.env.RAILRADAR_API_KEY = "test-key";
  global.fetch = async (url) => {
    asked.push(String(url));
    return reply(String(url));
  };
  t.after(() => {
    global.fetch = realFetch;
    if (realKey === undefined) delete process.env.RAILRADAR_API_KEY;
    else process.env.RAILRADAR_API_KEY = realKey;
    live.resetForTests();
  });
  live.resetForTests();
  return asked;
}

const LIVE_12727 = {
  success: true,
  data: {
    trainNumber: "12727",
    trainName: "Hyderabad Godavari SF Express",
    startDate: "2026-12-27",
    status: "running",
    isLive: true,
    delayMinutes: 25,
    lastUpdatedAt: "2026-12-27T19:05:00+05:30",
    train: { source: { code: "VSKP", name: "Visakhapatnam" }, destination: { code: "HYB", name: "Hyderabad" } },
    currentLocation: { stationCode: "RJY", stationName: "Rajahmundry", status: "departed", coordinates: { lat: 17.0, lng: 81.8 }, speedKmh: 72 },
    nextHalt: { stationCode: "TNKU", stationName: "Tanuku" },
    exceptions: [{ type: "DIVERTED", message: "[Train is diverted via Nidadavolu]" }],
    route: [
      { sequence: 2, stationCode: "RJY", stationName: "Rajahmundry", isHalt: true, scheduledArrival: "2026-12-27T18:50:00+05:30", actualArrival: "2026-12-27T19:15:00+05:30", provenance: "observed", delayArrival: 25, status: "departed", platform: 2 },
      { sequence: 1, stationCode: "VSKP", stationName: "Visakhapatnam", isHalt: true, scheduledDeparture: "2026-12-27T17:20:00+05:30", status: "departed" },
    ],
  },
};

test("a train's live status, cut down, and asked once in 3 minutes", async (t) => {
  const asked = stub(t, () => answer(200, LIVE_12727, { "x-ratelimit-remaining-month": "400" }));
  const r = routes()["/api/live/train/:number"];

  const first = await call(r, { params: { number: "12727" } });
  assert.equal(first.status, 200);
  assert.equal(first.body.train.name, "Hyderabad Godavari SF Express");
  assert.equal(first.body.delayMinutes, 25);
  assert.equal(first.body.now.name, "Rajahmundry");
  assert.equal(first.body.next.name, "Tanuku");
  assert.deepEqual(first.body.stops.map((s) => s.code), ["VSKP", "RJY"]);
  assert.equal(first.body.stops[1].reported, true);
  assert.equal(first.body.stops[1].platform, "2");
  assert.deepEqual(first.body.notices, ["Train is diverted via Nidadavolu"]);
  assert.equal(first.headers["Cache-Control"], "private, no-store", "one traveller's, not the edge's");
  assert.match(asked[0], /\/trains\/12727\/live/);

  await call(r, { params: { number: "12727" } });
  assert.equal(asked.length, 1, "the kept answer is used");
});

test("a wrong number, an unknown train, one not running", async (t) => {
  stub(t, (url) =>
    url.includes("/99999/")
      ? answer(404, { success: false })
      : answer(422, {
          success: false,
          error: { code: "TRAIN_NOT_RUNNING", details: { candidates: [{ journeyDate: "2026-12-28", phase: "upcoming" }] } },
        }),
  );
  const r = routes()["/api/live/train/:number"];

  assert.equal((await call(r, { params: { number: "12a" } })).status, 400);
  const unknown = await call(r, { params: { number: "99999" } });
  assert.equal(unknown.status, 404);
  assert.equal(unknown.body.reason, "unknown-train");
  const notRunning = await call(r, { params: { number: "15065" } });
  assert.equal(notRunning.body.reason, "not-running");
  assert.deepEqual(notRunning.body.runs, [{ date: "2026-12-28", phase: "upcoming", delayMinutes: null }]);
});

test("little of the month's allowance left: live status stops asking", async (t) => {
  const asked = stub(t, () => answer(200, LIVE_12727, { "x-ratelimit-remaining-month": "12" }));
  const r = routes()["/api/live/train/:number"];

  assert.equal((await call(r, { params: { number: "12727" } })).status, 200);
  const later = await call(r, { params: { number: "12728" } });
  assert.equal(later.status, 503);
  assert.equal(later.body.reason, "busy");
  assert.equal(asked.length, 1);
});

test("RailRadar's limit reached: busy, not an error page", async (t) => {
  stub(t, () => answer(429, { success: false }));
  const out = await call(routes()["/api/live/train/:number"], { params: { number: "12727" } });
  assert.equal(out.status, 503);
  assert.equal(out.body.reason, "busy");
  assert.equal(out.headers["Cache-Control"], "private, no-store");
});

test("today's allowance for tracking and PNR used: RailRadar isn't asked", async (t) => {
  const asked = stub(t, () => answer(200, LIVE_12727));
  const r = routes({ budget: async () => false });

  const train = await call(r["/api/live/train/:number"], { params: { number: "12727" } });
  assert.equal(train.status, 503);
  assert.equal(train.body.reason, "day-used");
  const pnr = await call(r["POST /api/live/pnr"], { body: { pnr: "4512345678" } });
  assert.equal(pnr.body.reason, "day-used");
  assert.equal(asked.length, 0);
});

// ------------------------------------------------------------
// A traveller's own train: by PNR, and for the date on the ticket
// ------------------------------------------------------------

const PNR_12805 = {
  success: true,
  data: {
    pnrNumber: "4512345678",
    train: {
      number: "12805",
      name: "Janmabhoomi Express",
      source: { code: "VSKP", name: "Visakhapatnam" },
      destination: { code: "LPI", name: "Lingampalli" },
      boardingPoint: { code: "BZA", name: "Vijayawada", lat: 16.51, lng: 80.62 },
      reservationUpto: { code: "SC", name: "Secunderabad" },
    },
    journey: { date: "2026-12-30", class: "CC", quota: "GN", bookingFare: "845" },
    charting: { isPrepared: false, status: "Chart Not Prepared", chartUrl: "https://www.irctc.co.in/online-charts/" },
    passengers: [
      { passengerNumber: 1, bookingStatus: "WL/14/GN", currentStatus: "CNF", coach: "C4", berthNumber: 58, berthCode: "WS", isConfirmed: true, isRAC: false, isWaitlisted: false, isCancelled: false },
      { passengerNumber: 2, bookingStatus: "WL/15/GN", currentStatus: "WL/3", coach: null, berthNumber: null, berthCode: null, isConfirmed: false, isRAC: false, isWaitlisted: true, isCancelled: false },
    ],
  },
};

test("a PNR's status: from the body, cut down, and kept under a hash", async (t) => {
  const asked = stub(t, () => answer(200, PNR_12805, { "x-ratelimit-remaining-month": "400" }));
  const r = routes()["POST /api/live/pnr"];

  assert.equal((await call(r, { body: { pnr: "12345" } })).status, 400);
  assert.equal((await call(r, {})).status, 400);

  const out = await call(r, { body: { pnr: "4512345678" } });
  assert.equal(out.status, 200);
  assert.equal(out.headers["Cache-Control"], "private, no-store");
  assert.equal(out.body.train.number, "12805");
  assert.equal(out.body.boarding.code, "BZA");
  assert.equal(out.body.upto.code, "SC");
  assert.equal(out.body.journey.date, "2026-12-30");
  assert.equal(out.body.chart.prepared, false);
  assert.deepEqual(
    out.body.passengers.map((p) => [p.number, p.now, p.coach, p.berth, p.confirmed, p.waiting]),
    [
      [1, "CNF", "C4", 58, true, false],
      [2, "WL/3", null, null, false, true],
    ],
  );
  const text = JSON.stringify(out.body);
  assert.equal(text.includes("4512345678"), false, "the PNR isn't sent back");
  assert.equal(/fare/i.test(text), false, "nor the fare");
  assert.match(asked[0], /\/v1\/pnr\/4512345678$/);

  const again = await call(r, { body: { pnr: "4512 345 678" } });
  assert.equal(again.body.train.number, "12805");
  assert.equal(asked.length, 1, "the kept answer is used");
});

test("a PNR not found, RailRadar failing, and never a PNR in the log", async (t) => {
  const logged = [];
  const realWarn = console.warn;
  console.warn = (...parts) => logged.push(parts.join(" "));
  t.after(() => (console.warn = realWarn));

  stub(t, (url) => (url.includes("1111111111") ? answer(404, { success: false }) : answer(500, { success: false })));
  const r = routes()["POST /api/live/pnr"];

  const unknown = await call(r, { body: { pnr: "1111111111" } });
  assert.equal(unknown.status, 404);
  assert.equal(unknown.body.reason, "unknown-pnr");
  const failed = await call(r, { body: { pnr: "2222222222" } });
  assert.equal(failed.status, 502);
  assert.equal(failed.body.reason, "unavailable");
  assert.equal(logged.length > 0, true);
  assert.equal(logged.some((line) => /1111111111|2222222222/.test(line)), false);
});

// Today and the next two days, India time, as the ticket dates below.
const indiaDay = (plus) => new Date(Date.now() + 5.5 * 3600e3 + plus * 864e5).toISOString().slice(0, 10);

/// 12727's run that began on [start]: Secunderabad is on its second day.
const runFrom = (start) => {
  const next = new Date(Date.parse(`${start}T00:00:00Z`) + 864e5).toISOString().slice(0, 10);
  return {
    success: true,
    data: {
      ...LIVE_12727.data,
      startDate: start,
      route: [
        { sequence: 1, stationCode: "VSKP", stationName: "Visakhapatnam", isHalt: true, scheduledDeparture: `${start}T17:20:00+05:30` },
        { sequence: 9, stationCode: "SC", stationName: "Secunderabad", isHalt: true, scheduledArrival: `${next}T05:25:00+05:30`, scheduledDeparture: `${next}T05:30:00+05:30` },
      ],
    },
  };
};
const dateAsked = (url) => new URL(url).searchParams.get("date");

test("a ticket for a stop on the run's second day: the run that began the day before", async (t) => {
  const [today, tomorrow, after] = [indiaDay(0), indiaDay(1), indiaDay(2)];
  const asked = stub(t, (url) => answer(200, runFrom(dateAsked(url))));
  const r = routes()["/api/live/train/:number"];

  const out = await call(r, { params: { number: "12727" }, query: { boardDate: tomorrow, board: "sc" } });
  assert.equal(out.status, 200);
  assert.equal(out.body.run, today);
  assert.deepEqual(asked.map(dateAsked), [tomorrow, today]);

  // Learnt: the next ticket for Secunderabad needs one request, or none.
  const next = await call(r, { params: { number: "12727" }, query: { boardDate: after, board: "SC" } });
  assert.equal(next.body.run, tomorrow);
  assert.equal(asked.length, 2, "that run was asked for already");
});

test("no run begins on the ticket's date: the timetable says the stop's day", async (t) => {
  const [today, tomorrow] = [indiaDay(0), indiaDay(1)];
  const asked = stub(t, (url) => {
    if (/\/trains\/12727\?haltsOnly/.test(url)) {
      return answer(200, {
        success: true,
        data: { route: [{ station: { code: "VSKP" }, departureDay: 1 }, { station: { code: "SC" }, arrivalDay: 2, departureDay: 2 }] },
      });
    }
    return dateAsked(url) === tomorrow
      ? answer(422, { success: false, error: { code: "TRAIN_NOT_RUNNING", details: { candidates: [] } } })
      : answer(200, runFrom(dateAsked(url)));
  });

  const out = await call(routes()["/api/live/train/:number"], {
    params: { number: "12727" },
    query: { boardDate: tomorrow, board: "SC" },
  });
  assert.equal(out.body.run, today);
  assert.equal(asked.length, 3);
});

test("a journey's date and station must make sense; a run too long ago", async (t) => {
  stub(t, () => answer(403, { success: false, error: { code: "HISTORICAL_NOT_INCLUDED" } }));
  const r = routes()["/api/live/train/:number"];
  const ask = (query) => call(r, { params: { number: "12727" }, query });

  assert.equal((await ask({ boardDate: "2026-02-30", board: "SC" })).status, 400);
  assert.equal((await ask({ boardDate: indiaDay(0), board: "S C!" })).status, 400);
  assert.equal((await ask({ boardDate: indiaDay(0) })).status, 400);
  assert.equal((await ask({ boardDate: "2020-01-01", board: "SC" })).status, 400);
  assert.equal(live._isNearDate(indiaDay(-20)), true);

  const past = await ask({ boardDate: indiaDay(-20), board: "SC" });
  assert.equal(past.body.reason, "past");
});

test("each traveller's checks a day: signed in, more with Premium, used only by an answer", async (t) => {
  stub(t, (url) => {
    if (url.includes("/pnr/")) return answer(200, PNR_12805);
    if (url.includes("/12728/")) {
      return answer(422, { success: false, error: { code: "TRAIN_NOT_RUNNING", details: { candidates: [] } } });
    }
    return answer(200, LIVE_12727);
  });

  const used = new Map();
  const people = {
    whoIs: async (req) =>
      ({ free: { userId: "u1", tier: "free" }, gold: { userId: "u2", tier: "premium" } })[req.headers.who] || {
        userId: null,
        tier: "free",
      },
    used: async ({ userId }) => used.get(userId) || 0,
    use: async ({ userId }) => used.set(userId, (used.get(userId) || 0) + 1),
  };
  const r = routes({ people, limits: { free: 2, premium: 5 } });
  const train = (who, number = "12727") => call(r["/api/live/train/:number"], { headers: { who }, params: { number } });

  const signedOut = await train(undefined);
  assert.equal(signedOut.status, 401);
  assert.equal(signedOut.body.reason, "sign-in");

  const first = await train("free");
  assert.deepEqual(first.body.checks, { left: 1, limit: 2, premium: false, premiumLimit: 5 });

  const notRunning = await train("free", "12728");
  assert.equal(notRunning.body.reason, "not-running");
  assert.equal(used.get("u1"), 1, "no answer, no check used");

  const pnr = await call(r["POST /api/live/pnr"], { headers: { who: "free" }, body: { pnr: "4512345678" } });
  assert.equal(pnr.body.checks.left, 0);

  const over = await train("free");
  assert.equal(over.status, 429);
  assert.equal(over.body.reason, "no-checks-left");
  assert.deepEqual(over.body.checks, { left: 0, limit: 2, premium: false, premiumLimit: 5 });

  const gold = await train("gold");
  assert.deepEqual(gold.body.checks, { left: 4, limit: 5, premium: true, premiumLimit: 5 });

  const left = await call(r["/api/live/checks"], { headers: { who: "free" } });
  assert.deepEqual(left.body, {
    success: true,
    signedIn: true,
    checks: { left: 0, limit: 2, premium: false, premiumLimit: 5 },
    // No flight limits given here: flights count without one.
    flightChecks: { left: null, limit: null, premium: false, premiumLimit: null },
  });
  assert.equal(left.headers["Cache-Control"], "private, no-store");
  assert.deepEqual((await call(r["/api/live/checks"], {})).body, { success: true, signedIn: false });
});

/// Travellers whose checks and tries are counted in memory, as the
/// database counts them: a try is counted before its answer.
function counted(tier = "free") {
  const used = new Map();
  const tries = new Map();
  const add = (map, userId) => map.set(userId, (map.get(userId) || 0) + 1).get(userId);
  return {
    used,
    tries,
    people: {
      whoIs: async (req) => (req.headers.who ? { userId: req.headers.who, tier } : { userId: null, tier }),
      used: async ({ userId }) => used.get(userId) || 0,
      use: async ({ userId }) => add(used, userId),
      attempt: async ({ userId }, limit) => add(tries, userId) <= limit,
    },
  };
}

test("a few tries a day that find nothing: wrong numbers can't spend everyone's allowance", async (t) => {
  let asked = 0;
  stub(t, (url) => {
    asked += 1;
    if (url.includes("/pnr/")) return answer(404, { success: false, error: { code: "PNR_NOT_FOUND" } });
    return answer(200, LIVE_12727);
  });

  const { used, tries, people } = counted();
  const r = routes({ people, limits: { free: 2, premium: 5, misses: 3 } });
  const pnr = (who, number) => call(r["POST /api/live/pnr"], { headers: { who }, body: { pnr: number } });

  // A free traveller's 2 checks and 3 more tries: 5 tries in all.
  for (let i = 1; i <= 5; i++) {
    const out = await pnr("u1", `450000000${i}`);
    assert.equal(out.body.reason, "unknown-pnr");
  }
  assert.equal(used.get("u1") || 0, 0, "a PNR not found uses no check");

  const sixth = await pnr("u1", "4500000006");
  assert.equal(sixth.status, 429);
  assert.equal(sixth.body.reason, "too-many-misses");
  assert.equal(sixth.body.checks.left, 2);
  assert.equal(asked, 5, "RailRadar isn't asked once the tries are used");

  // No checks left is said before the tries are counted.
  used.set("u1", 2);
  const out = await pnr("u1", "4500000007");
  assert.equal(out.body.reason, "no-checks-left");
  assert.equal(tries.get("u1"), 6);

  // Not for anyone else.
  const other = await call(r["/api/live/train/:number"], { headers: { who: "u2" }, params: { number: "12727" } });
  assert.equal(other.body.success, true);
  assert.equal(used.get("u2"), 1);
});

test("one traveller's checks run one at a time: many at once can't get past the limit", async (t) => {
  let open;
  const held = new Promise((resolve) => (open = resolve));
  const asked = stub(t, async () => {
    await held;
    return answer(200, LIVE_12727);
  });

  const { used, people } = counted();
  const r = routes({ people, limits: { free: 2, premium: 5, misses: 3 } });
  const train = (who, number) => call(r["/api/live/train/:number"], { headers: { who }, params: { number } });

  const first = train("u1", "12727");
  await new Promise((resolve) => setImmediate(resolve));

  const atOnce = await Promise.all([train("u1", "12728"), call(r["POST /api/live/pnr"], { headers: { who: "u1" }, body: { pnr: "4512345678" } })]);
  for (const out of atOnce) {
    assert.equal(out.status, 429);
    assert.equal(out.body.reason, "too-many");
    assert.equal(out.headers["Cache-Control"], "no-store");
  }

  // Someone else isn't held up.
  const someoneElse = train("u2", "12729");
  open();
  assert.equal((await first).body.success, true);
  assert.equal((await someoneElse).body.success, true);

  // Free again once the first is answered, and after a refusal too.
  assert.equal((await train("u1", "12728")).body.checks.left, 0);
  assert.equal(used.get("u1"), 2);
  assert.equal((await train("u1", "12730")).body.reason, "no-checks-left");
  assert.equal((await train("u1", "12730")).body.reason, "no-checks-left", "not too-many: freed");
  assert.equal(asked.length, 3);
});

// Hyderabad's MGBS, Vijayawada's bus stand, Visakhapatnam's.
const STOPS = "stop_id,stop_name,stop_lat,stop_lon\n1,Hyderabad Mgbs,17.3780,78.4860\n2,Vijayawada Pnbs,16.5090,80.6170\n3,Visakhapatnam,17.7230,83.3040\n4,\"Suryapet, Old\",17.1400,79.6200\n";
const TRIPS = "route_id,service_id,trip_id,trip_short_name,trip_headsign,shape_id,trip_type\nhv,daily,HV_1,1234,Vijayawada,s0,Super Luxury\nvh,daily,VH_1,4321,Hyderabad,s1,Other\n";
const ROUTES = "route_id,agency_id,route_short_name,route_long_name,route_desc,route_type\nhv,APSRTC,HV,Hyderabad Mgbs – Vijayawada,x,3\nvh,APSRTC,VH,Vijayawada – Hyderabad Mgbs,x,3\n";

function feed(nowS) {
  const bus = (id, trip, route, lat, lng, seen) => ({
    id,
    vehicle: { trip: { tripId: trip, routeId: route }, position: { latitude: lat, longitude: lng, speed: 10 }, timestamp: String(seen), stopId: "1", vehicle: { id, licensePlate: id === "a" ? "AP39Z0654" : "AP16Z0001" } },
  });
  const update = (id, stops) => ({
    id: `tu-${id}`,
    tripUpdate: { vehicle: { id }, stopTimeUpdate: stops.map(([stopId, at, delay]) => ({ stopId, arrival: { time: String(at), delay } })) },
  });
  return {
    positions: {
      header: { timestamp: String(nowS) },
      entity: [
        bus("a", "HV_1", "hv", 17.37, 78.5, nowS - 60),
        bus("b", "VH_1", "vh", 16.5, 80.6, nowS - 60),
        bus("c", "HV_1", "hv", 17.37, 78.5, nowS - 3600),
        bus("d", "HV_1", "hv", 17.37, 78.5, nowS - 60),
      ],
    },
    updates: {
      entity: [
        update("a", [["1", nowS + 600, 300], ["4", nowS + 9000, 300], ["2", nowS + 18000, 300]]),
        update("b", [["2", nowS + 600, 0], ["1", nowS + 18000, 0]]),
        update("c", [["1", nowS + 600, 0], ["2", nowS + 18000, 0]]),
        // Hyderabad to Vijayawada in 10 minutes: a stop in the wrong place.
        update("d", [["1", nowS + 600, 0], ["2", nowS + 1200, 0]]),
      ],
    },
  };
}

function stubBuses(t, nowS) {
  const f = feed(nowS);
  return stub(t, (url) =>
    url.endsWith("stops.txt") ? answer(200, STOPS)
      : url.endsWith("trips.txt") ? answer(200, TRIPS)
      : url.endsWith("routes.txt") ? answer(200, ROUTES)
      : url.endsWith("vehicle_positions.json") ? answer(200, f.positions)
      : answer(200, f.updates),
  );
}

const HYD = { fromLat: "17.385", fromLng: "78.4867" };
const BZA = { toLat: "16.5062", toLng: "80.648" };

test("the buses still to come through one city on their way to the other", async (t) => {
  stubBuses(t, Math.floor(Date.now() / 1000));
  const out = await call(routes()["/api/live/buses"], { query: { ...HYD, ...BZA } });

  assert.equal(out.status, 200);
  assert.equal(out.body.served, true);
  assert.equal(out.body.stopped, false);
  assert.equal(out.body.buses.length, 1, "not the one going the other way, the one lost an hour ago, nor the impossible one");
  const bus = out.body.buses[0];
  assert.equal(bus.plate, "AP39Z0654");
  assert.equal(bus.service, "1234");
  assert.equal(bus.kind, "Super Luxury");
  assert.equal(bus.route, "Hyderabad Mgbs – Vijayawada");
  assert.equal(bus.board.name, "Hyderabad Mgbs");
  assert.equal(bus.drop.name, "Vijayawada Pnbs");
  assert.equal(bus.delayMinutes, 5);
  assert.deepEqual(bus.stops.map((s) => s.name), ["Hyderabad Mgbs", "Suryapet, Old", "Vijayawada Pnbs"]);
  assert.match(out.body.credit.text, /reclaim\.city/);
});

test("a place APSRTC doesn't go, and a feed that has stopped", async (t) => {
  const nowS = Math.floor(Date.now() / 1000);
  stubBuses(t, nowS - 3600);
  const r = routes()["/api/live/buses"];

  const delhi = await call(r, { query: { fromLat: "28.61", fromLng: "77.2", toLat: "26.91", toLng: "75.78" } });
  assert.equal(delhi.body.served, false);
  const stopped = await call(r, { query: { ...HYD, ...BZA } });
  assert.equal(stopped.body.stopped, true);
  assert.deepEqual(stopped.body.buses, []);
  assert.equal((await call(r, { query: { fromLat: "x" } })).status, 400);
});

test("one bus by its number plate", async (t) => {
  stubBuses(t, Math.floor(Date.now() / 1000));
  const r = routes()["/api/live/bus/:plate"];

  const found = await call(r, { params: { plate: "ap 39 z 0654" } });
  assert.equal(found.status, 200);
  assert.equal(found.body.bus.goingTo, "Vijayawada");
  assert.equal((await call(r, { params: { plate: "AP01X9999" } })).body.reason, "not-on-road");
  assert.equal((await call(r, { params: { plate: "hello" } })).status, 400);
});

test("GTFS rows with quotes, and bus kinds", () => {
  assert.deepEqual(live._csvRows('a,b\n"x, y",z\n'), [{ a: "x, y", b: "z" }]);
  assert.equal(live._busKind("Green Saptagiri(2+2 Ac Ev)"), "Green Saptagiri (2+2 AC EV)");
  assert.equal(live._busKind("Other"), null);
});
