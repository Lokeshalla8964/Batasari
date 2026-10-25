// node --test test/
//
// Trains for the compare screen (Lokesh, 25 Oct 2026): every train
// listed, each one's main class priced live within RailRadar's
// allowance, the other classes when someone taps them.

const test = require("node:test");
const assert = require("node:assert/strict");

process.env.RAILRADAR_API_KEY = process.env.RAILRADAR_API_KEY || "test-key";

// As on the paid plan: the list prices each train's main class.
process.env.RAILRADAR_LIST_FARES = "12";
delete require.cache[require.resolve("../providers/railradar.js")];
const railradar = require("../providers/railradar.js");

// As on the free plan (the default): no fares with the list.
delete process.env.RAILRADAR_LIST_FARES;
delete require.cache[require.resolve("../providers/railradar.js")];
const freePlan = require("../providers/railradar.js");

const json = (body, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

const BETWEEN = {
  success: true,
  data: {
    from: { code: "SC", name: "Secunderabad Jn" },
    to: { code: "SBC", name: "Bangalore City Jn" },
    trains: [
      { train: { number: "22692", name: "Rajdhani Express", type: "Rajdhani", runDays: ["mon", "wed", "fri"] },
        from: { departure: "17:25", day: 1 }, to: { arrival: "05:20", day: 2 }, distance: 701, duration: 715 },
      { train: { number: "17603", name: "Kacheguda Yelahanka Express", type: "Express", runDays: ["mon", "tue", "wed", "thu", "fri", "sat", "sun"] },
        from: { departure: "21:05", day: 1 }, to: { arrival: "09:30", day: 2 }, distance: 640, duration: 745 },
      { train: { number: "20701", name: "Vande Bharat", type: "Vande Bharat", runDays: ["tue"] },
        from: { departure: "05:45", day: 1 }, to: { arrival: "14:00", day: 1 }, distance: 610, duration: 495 },
    ],
  },
};

const fare = (total) => json({ success: true, data: { breakdown: { baseFare: total - 60, reservationCharge: 40, superfastCharge: 20, totalFare: total } } });

/// RailRadar as these tests need it: [fares] maps "train:class" to a
/// total; a class not listed answers 404 (the train hasn't got it).
function fakeRailRadar(fares, asked = []) {
  return async (url) => {
    const u = new URL(String(url));
    asked.push(u.pathname + u.search);

    if (u.pathname.includes("/trains/between/")) return json(BETWEEN);

    const match = /\/trains\/(\d+)\/fare/.exec(u.pathname);
    const total = fares[`${match?.[1]}:${u.searchParams.get("classCode")}`];

    return total === 429 ? json({ success: false }, 429) : total ? fare(total) : json({ success: false }, 404);
  };
}

async function withFetch(fake, fn) {
  const real = global.fetch;
  global.fetch = fake;

  try {
    return await fn();
  } finally {
    global.fetch = real;
  }
}

test("every train listed, each main class priced, the others left to a tap", async () => {
  const asked = [];
  const trains = await withFetch(
    fakeRailRadar({ "22692:3A": 1925, "17603:SL": 380, "20701:CC": 1210 }, asked),
    () => railradar.searchTrains({ originCode: "SC", destCode: "SBC", date: "2026-11-06" })
  );

  assert.equal(trains.length, 3);

  const [rajdhani, kacheguda, vande] = trains;

  assert.equal(rajdhani.trainNumber, "22692");
  assert.equal(rajdhani.trainType, "Rajdhani");
  assert.deepEqual(rajdhani.runDays, ["mon", "wed", "fri"]);
  assert.deepEqual(rajdhani.classes, [
    { code: "3A", fare: 1925, live: true },
    { code: "2A", fare: null, live: false },
    { code: "1A", fare: null, live: false },
  ]);
  assert.equal(rajdhani.price, 1925);
  assert.equal(rajdhani.vehicleType, "3A");
  assert.equal(rajdhani.departure, "5:25 PM");
  assert.equal(rajdhani.departureMinutes, 1045);
  assert.equal(rajdhani.durationMinutes, 715);
  assert.equal(rajdhani.arrivalNextDay, true);
  assert.equal(rajdhani.fromCode, "SC");

  assert.equal(kacheguda.price, 380);
  assert.deepEqual(kacheguda.classes.map((c) => c.code), ["SL", "3A", "2A", "1A"]);
  assert.deepEqual(vande.classes.map((c) => [c.code, c.fare]), [["CC", 1210], ["EC", null]]);

  // One timetable call and one fare call per train - no more.
  assert.equal(asked.filter((a) => a.includes("/between/")).length, 1);
  assert.equal(asked.filter((a) => a.includes("/fare")).length, 3);
});

test("a main class the train hasn't got is dropped, and the next one priced", async () => {
  const [, kacheguda] = await withFetch(
    fakeRailRadar({ "22692:3A": 1925, "17603:3A": 1010, "20701:CC": 1210 }),
    () => railradar.searchTrains({ originCode: "SC", destCode: "SBC", date: "2026-11-06" })
  );

  assert.deepEqual(kacheguda.classes.map((c) => [c.code, c.fare]), [["3A", 1010], ["2A", null], ["1A", null]]);
  assert.equal(kacheguda.price, 1010);
});

test("RailRadar's limit part-way: the trains still list, the rest unpriced", async () => {
  const trains = await withFetch(
    fakeRailRadar({ "22692:3A": 1925, "17603:SL": 429, "20701:CC": 429 }),
    () => railradar.searchTrains({ originCode: "SC", destCode: "SBC", date: "2026-11-06" })
  );

  assert.equal(trains.length, 3);
  assert.equal(trains[0].price, 1925);
  assert.equal(trains[1].price, 0);
  assert.ok(trains[1].classes.every((c) => c.fare == null));
});

test("our own budget spent: no RailRadar call at all, the search says so", async () => {
  const asked = [];

  await assert.rejects(
    withFetch(fakeRailRadar({}, asked), () =>
      railradar.searchTrains({ originCode: "SC", destCode: "SBC", date: "2026-11-06", canCall: async () => false })
    ),
    railradar.RateLimitError
  );
  assert.equal(asked.length, 0);
});

test("a tap: the train's other classes, missing ones marked, nothing invented", async () => {
  const fares = await withFetch(
    fakeRailRadar({ "22692:2A": 2610 }),
    () => railradar.trainFares({
      trainNumber: "22692",
      originCode: "SC",
      destCode: "SBC",
      date: "2026-11-06",
      classes: ["2A", "1A", "XX"],
    })
  );

  assert.deepEqual(fares, [
    { code: "2A", fare: 2610, live: true },
    { code: "1A", missing: true },
  ]);
});

test("the free plan: every train listed for any day, no fare asked, one call", async () => {
  const asked = [];
  const trains = await withFetch(
    fakeRailRadar({ "22692:3A": 1925 }, asked),
    () => freePlan.searchTrains({ originCode: "SC", destCode: "SBC", date: "2026-11-06" })
  );

  assert.equal(freePlan.LIST_FARES, 0);
  assert.equal(trains.length, 3);
  assert.ok(trains.every((t) => t.price === 0 && t.classes.every((c) => c.fare == null)));
  assert.deepEqual(asked, ["/v1/trains/between/SC/SBC"], "the timetable only, not one date's");
});

test("each kind of train's usual classes, main one first", () => {
  assert.deepEqual(railradar._classesFor({ type: "Rajdhani", name: "Rajdhani" }), ["3A", "2A", "1A"]);
  assert.deepEqual(railradar._classesFor({ type: "Superfast", name: "Jan Shatabdi Express" }), ["2S", "CC"]);
  assert.deepEqual(railradar._classesFor({ type: "Vande Bharat", name: "Vande Bharat" }), ["CC", "EC"]);
  assert.deepEqual(railradar._classesFor({ type: "Express", name: "Godavari Express" }), ["SL", "3A", "2A", "1A"]);
});
