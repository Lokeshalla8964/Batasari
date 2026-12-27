// node --test test/
//
// /api/live/...: RailRadar's live train status and reclaim.city's APSRTC
// bus feed, with both stubbed out.

const test = require("node:test");
const assert = require("node:assert/strict");

const live = require("../live-tracking.js");

function routes() {
  const r = {};
  live.registerLiveTracking({ get: (path, handler) => (r[path] = handler) });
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
  assert.match(first.headers["Cache-Control"], /s-maxage=180/);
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
  assert.equal(out.headers["Cache-Control"], "no-store");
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
