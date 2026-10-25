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
