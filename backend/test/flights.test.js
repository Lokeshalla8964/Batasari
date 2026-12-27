// node --test test/
//
// Flights for the compare screen (Lokesh, 25 Oct 2026): every flight,
// each once with every site that sells it; Travelpayouts' tickets and
// each day's cheapest fare.

const test = require("node:test");
const assert = require("node:assert/strict");

const skyfare = require("../providers/flight/skyfare.js");
const travelpayouts = require("../providers/flight/travelpayouts.js");
const flights = require("../providers/flight/index.js");

const sky = (source, number, dep, arr, price, extra = {}) => ({
  source,
  flight_numbers: number,
  airline_names: number.slice(0, 2),
  airline_codes: "",
  departure_at: dep,
  arrival_at: arr,
  duration_minutes: 75,
  price,
  stops: 0,
  deep_link: source === "kiwi" ? `/en/booking/${number}` : `https://www.trip.com/${number}`,
  ...extra,
});

test("SkyFare: the same flight from two sites is one flight, cheapest site first", () => {
  const out = skyfare._shapeFlights(
    [
      sky("trip", "6E 6127", "2026-11-06 06:00:00", "2026-11-06 07:15:00", 3340),
      sky("kiwi", "6E6127", "2026-11-06T06:00:00", "2026-11-06T07:15:00", 3120),
      sky("trip", "IX 2971", "2026-11-06 07:10:00", "2026-11-06 08:35:00", 3450),
      // A bad source's price: left out.
      sky("jetcost", "QP 1342", "2026-11-06 08:40:00", "2026-11-06 09:45:00", 60),
    ],
    "2026-11-06"
  );

  assert.equal(out.length, 2);

  const [indigo, express] = out;

  assert.equal(indigo.airline, "IndiGo");
  assert.equal(indigo.airlineCode, "6E");
  assert.equal(indigo.price, 3120);
  assert.equal(indigo.seller, "Kiwi.com");
  assert.deepEqual(indigo.sellers.map((s) => [s.name, s.price]), [["Kiwi.com", 3120], ["Trip.com", 3340]]);
  assert.equal(indigo.providerBookingUrl, "https://www.kiwi.com/en/booking/6E6127");
  assert.equal(indigo.departure, "6:00 AM");
  assert.equal(indigo.departureMinutes, 360);
  assert.equal(indigo.stops, 0);
  assert.equal(indigo.arrivalNextDay, false);
  assert.equal(express.airline, "Air India Express");
});

test("SkyFare: a price in another money is left out, not shown as rupees (seen 27 Dec)", () => {
  const out = skyfare._shapeFlights(
    [
      sky("happyfares", "6E709", "2027-01-06T05:05:00", "2027-01-06T07:25:00", 9049, { currency: "INR" }),
      // The same flight from sites that answered in their own money.
      sky("flybillet", "6E709", "2027-01-06T05:05:00", "2027-01-06T07:25:00", 637.99, { currency: "DKK" }),
      sky("gotogate", "6E709", "2027-01-06T05:05:00", "2027-01-06T07:25:00", 92.61, { currency: "USD" }),
      sky("pelikan", "QP1201", "2027-01-06T06:00:00", "2027-01-06T08:15:00", 1140, { currency: "eur" }),
    ],
    "2027-01-06"
  );

  assert.equal(out.length, 1);
  assert.equal(out[0].price, 9049);
  assert.equal(out[0].seller, "HappyFares");
  assert.deepEqual(out[0].sellers.map((s) => s.name), ["HappyFares"]);
});

test("SkyFare: a time written with its offset reads as the airport's own time", () => {
  const [f] = skyfare._shapeFlights(
    [sky("skiplagged", "6E709", "2027-01-06T05:05:00+05:30", "2027-01-06T07:25:00+05:30", 9100, { currency: "INR" })],
    "2027-01-06"
  );

  assert.equal(f.departure, "5:05 AM");
  assert.equal(f.arrival, "7:25 AM");
  assert.equal(f.departureMinutes, 305);
  assert.equal(f.arrivalNextDay, false);
});

test("SkyFare is asked only the sites that price Indian flights in rupees", async () => {
  const realFetch = global.fetch;
  let asked = null;

  global.fetch = async (url) => {
    asked = new URL(url);

    return { ok: true, status: 200, json: async () => ({ status: "ok", data: { flights: [] } }) };
  };

  try {
    const out = await skyfare.searchFlights({ originCode: "HYD", destCode: "DEL", date: "2027-01-06" });

    assert.deepEqual(out, []);
    assert.equal(asked.searchParams.get("providers"), "kiwi,happyfares,cleartrip");
    assert.equal(asked.searchParams.get("currency"), "INR");
  } finally {
    global.fetch = realFetch;
  }
});

test("SkyFare: an overnight flight arrives the next day", () => {
  const [late] = skyfare._shapeFlights(
    [sky("trip", "AI 2752", "2026-11-06 23:30:00", "2026-11-07 04:10:00", 4650, { stops: 1, stop_cities: "MAA" })],
    "2026-11-06"
  );

  assert.equal(late.arrivalNextDay, true);
  assert.equal(late.stops, 1);
  assert.equal(late.stopCities, "MAA");
  assert.equal(late.routeNote, "1 stop via MAA.");
});

const tp = (airline, number, departure, price, extra = {}) => ({
  origin: "HYD",
  destination: "BLR",
  price,
  airline,
  flight_number: number,
  departure_at: departure,
  transfers: 0,
  duration_to: 75,
  link: `/search/HYD0611BLR1?t=${airline}${number}`,
  ...extra,
});

test("Travelpayouts: a day's tickets, each flight once, with a booking link", () => {
  const out = travelpayouts._shapeTickets(
    [
      tp("6E", "6127", "2026-11-06T06:00:00+05:30", 3200),
      tp("6E", "6127", "2026-11-06T06:00:00+05:30", 3120),
      tp("QP", "1342", "2026-11-06T23:20:00+05:30", 3890, { duration_to: 65 }),
      // Another day, and a bad price: left out.
      tp("AI", "2752", "2026-11-07T13:30:00+05:30", 4650),
      tp("IX", "2971", "2026-11-06T07:10:00+05:30", 90),
    ],
    "2026-11-06"
  );

  assert.deepEqual(out.map((f) => [f.flightNumber, f.price]), [["6E 6127", 3120], ["QP 1342", 3890]]);
  assert.equal(out[0].airline, "IndiGo");
  assert.equal(out[0].departure, "6:00 AM");
  assert.equal(out[0].arrival, "7:15 AM");
  assert.equal(out[0].seller, "Aviasales");
  assert.equal(out[0].foundRecently, true);
  assert.match(out[0].providerBookingUrl, /^https:\/\/www\.aviasales\.com\/search\/HYD0611BLR1\?t=6E6127/);
  assert.equal(out[1].arrival, "12:25 AM");
  assert.equal(out[1].arrivalNextDay, true);
});

test("Travelpayouts: each day's cheapest fare in the month", () => {
  const days = travelpayouts._cheapestEachDay(
    [
      tp("6E", "1", "2026-11-06T06:00:00+05:30", 3120),
      tp("IX", "2", "2026-11-06T09:00:00+05:30", 2990),
      tp("QP", "3", "2026-11-04T09:00:00+05:30", 3350),
      tp("AI", "4", "2026-12-01T09:00:00+05:30", 2000),
      tp("AI", "5", "2026-11-05T09:00:00+05:30", 99),
    ],
    "2026-11"
  );

  assert.deepEqual(days, [
    { date: "2026-11-04", price: 3350 },
    { date: "2026-11-06", price: 2990 },
  ]);
});

test("Two sources: a flight without its number is still the same flight (seen live, 25 Oct)", () => {
  // SkyFare's Kiwi results carry no flight number; Travelpayouts' do.
  const kiwi = skyfare._shapeFlights(
    [{ source: "kiwi", flight_numbers: "", airline_names: "Air India Express", airline_codes: "IX",
       departure_at: "2026-11-10T06:15:00", arrival_at: "2026-11-10T07:45:00", duration_minutes: 90,
       price: 10359, stops: 0, deep_link: "/en/booking/x" }],
    "2026-11-10"
  );
  const fromTp = travelpayouts._shapeTickets([tp("IX", "1246", "2026-11-10T06:15:00+05:30", 5101, { duration_to: 90 })], "2026-11-10");
  const alliance = travelpayouts._shapeTickets([tp("9I", "818", "2026-11-10T15:45:00+05:30", 4842)], "2026-11-10");

  const merged = flights._mergeFlights([kiwi, fromTp, alliance]);

  assert.equal(merged.length, 2);
  assert.equal(merged[0].operatorName, "Alliance Air 9I 818");
  assert.equal(merged[1].operatorName, "Air India Express IX 1246");
  assert.equal(merged[1].price, 5101);
  assert.deepEqual(merged[1].sellers.map((s) => [s.name, s.price]), [["Aviasales", 5101], ["Kiwi.com", 10359]]);
});

test("Two sources: one flight once, every seller kept, cheapest fare shown", () => {
  const fromSkyfare = skyfare._shapeFlights(
    [sky("trip", "6E 6127", "2026-11-06 06:00:00", "2026-11-06 07:15:00", 3340)],
    "2026-11-06"
  );
  const fromTravelpayouts = travelpayouts._shapeTickets(
    [
      tp("6E", "6127", "2026-11-06T06:00:00+05:30", 3120),
      tp("QP", "1342", "2026-11-06T08:40:00+05:30", 3890),
    ],
    "2026-11-06"
  );

  const merged = flights._mergeFlights([fromSkyfare, fromTravelpayouts]);

  assert.equal(merged.length, 2);
  assert.equal(merged[0].flightNumber, "6E 6127");
  assert.equal(merged[0].price, 3120);
  assert.deepEqual(merged[0].sellers.map((s) => s.name), ["Aviasales", "Trip.com"]);
  assert.equal(merged[0].seller, "Aviasales");
  assert.equal(merged[1].flightNumber, "QP 1342");
});

// ----------------------------------------------------------------
// A failed live search is never "no flights" (20 Dec 2026: from 22 Nov
// SkyFare failed unseen, and Travelpayouts' empty answers went out as
// "no flights that day").
// ----------------------------------------------------------------

/// Runs [fn] with the two sources answering as given, then puts them back.
async function withSources({ sky: skyAnswer, tp: tpAnswer }, fn) {
  const saved = {
    sky: { isEnabled: skyfare.isEnabled, searchFlights: skyfare.searchFlights },
    tp: { isEnabled: travelpayouts.isEnabled, searchFlights: travelpayouts.searchFlights },
  };
  const answer = (a) => async () => {
    if (a instanceof Error) throw a;
    return a;
  };
  const warn = console.warn;
  const warned = [];

  console.warn = (...args) => warned.push(args.join(" "));
  Object.assign(skyfare, { isEnabled: skyAnswer !== undefined, searchFlights: answer(skyAnswer) });
  Object.assign(travelpayouts, { isEnabled: tpAnswer !== undefined, searchFlights: answer(tpAnswer) });

  try {
    await fn(warned);
  } finally {
    console.warn = warn;
    Object.assign(skyfare, saved.sky);
    Object.assign(travelpayouts, saved.tp);
  }
}

const ask = { originCode: "HYD", destCode: "DEL", date: "2026-12-25" };
const recent = () =>
  travelpayouts._shapeTickets([tp("6E", "2178", "2026-12-25T19:15:00+05:30", 10938)], "2026-12-25");

test("SkyFare failing and nothing found recently: couldn't check, not no flights", async () => {
  await withSources({ sky: new Error("SkyFare request failed (403): You are not subscribed to this API."), tp: [] }, async (warned) => {
    await assert.rejects(flights.searchFlights(ask), /not subscribed/);
    assert.ok(warned.some((w) => w.includes("[flight] skyfare failed") && w.includes("not subscribed")));
  });
});

test("SkyFare failing: recent fares are shown, but marked so they aren't kept", async () => {
  await withSources({ sky: new Error("SkyFare request failed (429)"), tp: recent() }, async () => {
    const list = await flights.searchFlights(ask);

    assert.equal(list.length, 1);
    assert.equal(list[0].flightNumber, "6E 2178");
    assert.equal(list.partial, true);
    // Not part of what's sent or kept.
    assert.equal(JSON.stringify(list).includes("partial"), false);
  });
});

test("Only recent fares known (no live search set up) and none found: couldn't check", async () => {
  await withSources({ tp: [] }, async () => {
    await assert.rejects(flights.searchFlights(ask));
  });
});

test("The live search answering no flights is a real no flights", async () => {
  await withSources({ sky: [], tp: [] }, async () => {
    const list = await flights.searchFlights(ask);

    assert.deepEqual(list, []);
    assert.equal(list.partial, undefined);
  });
});

test("The live search answering while Travelpayouts fails is a whole answer", async () => {
  const live = skyfare._shapeFlights(
    [sky("trip", "6E 2178", "2026-12-25 19:15:00", "2026-12-25 21:25:00", 10938)],
    "2026-12-25"
  );

  await withSources({ sky: live, tp: new Error("Travelpayouts request failed (500)") }, async () => {
    const list = await flights.searchFlights(ask);

    assert.equal(list.length, 1);
    assert.equal(list.partial, undefined);
  });
});

test("SkyFare says why it failed, without the key", async () => {
  const realFetch = global.fetch;

  global.fetch = async () => ({
    ok: false,
    status: 403,
    json: async () => ({ message: "You are not subscribed to this API." }),
  });

  try {
    await assert.rejects(
      skyfare.searchFlights({ originCode: "HYD", destCode: "DEL", date: "2026-12-25" }),
      (err) => err.message === "SkyFare request failed (403): You are not subscribed to this API."
    );
  } finally {
    global.fetch = realFetch;
  }
});
