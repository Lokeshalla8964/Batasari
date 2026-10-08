// node --test test/
//
// The station or airport used for each end of a trip
// (providers/transportHubs.js): a hand-picked place's own choice, else
// the nearest one to the place's position - and how far it is.

const test = require("node:test");
const assert = require("node:assert/strict");

const { resolveLocation } = require("../providers/locationCodes");
const { hubFor, hubHeader, point } = require("../providers/transportHubs");

const MUNNAR = [10.0889, 77.0595];

test("a hand-picked place keeps its own station and airport", () => {
  const train = hubFor("train", resolveLocation("munnar"), null);
  const flight = hubFor("flight", resolveLocation("munnar"), null);

  assert.deepEqual(train, { code: "AWY", name: "Aluva", km: null });
  assert.deepEqual(flight, { code: "COK", name: "Kochi", km: null });
});

test("with a position, it also says how far the station is by road", () => {
  const hub = hubFor("flight", resolveLocation("munnar"), MUNNAR);

  assert.equal(hub.code, "COK");
  assert.ok(hub.km > 70 && hub.km < 140, `Munnar to Kochi airport: ${hub.km} km`);
});

test("a place nobody picked uses the nearest station to it", () => {
  // Right beside Secunderabad station.
  const hub = hubFor("train", null, [17.433, 78.5]);

  assert.equal(hub.code, "SC");
  assert.equal(hub.name, "Secunderabad Jn");
  assert.ok(hub.km <= 2);
});

test("an unknown place with no position gets nothing to search", () => {
  assert.equal(hubFor("train", null, null), null);
  assert.equal(hubFor("flight", null, null), null);
});

test("too far from any station or airport: nothing, rather than a detour", () => {
  // The middle of the Bay of Bengal.
  assert.equal(hubFor("train", null, [15, 88]), null);
  assert.equal(hubFor("flight", null, [15, 88]), null);
});

test("a place with no sensible railway stays without one", () => {
  assert.equal(hubFor("train", resolveLocation("leh"), [34.16, 77.58]), null);
  assert.equal(hubFor("flight", resolveLocation("leh"), null).code, "IXL");
});

test("positions outside India, or not numbers, are ignored", () => {
  assert.deepEqual(point("17.4", "78.5"), [17.4, 78.5]);
  assert.equal(point("51.5", "0.1"), null);
  assert.equal(point("abc", "78"), null);
  assert.equal(point(undefined, "78"), null);
  assert.equal(point("", ""), null);
});

test("the header reads back as code, name and km", () => {
  const read = new URLSearchParams(hubHeader({ code: "AWY", name: "Aluva", km: 45 }));

  assert.equal(read.get("code"), "AWY");
  assert.equal(read.get("name"), "Aluva");
  assert.equal(read.get("km"), "45");
  assert.equal(new URLSearchParams(hubHeader({ code: "IXL", name: "Leh", km: null })).has("km"), false);
});
