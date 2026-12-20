// Laddu's answers about local guides and Tirumala live (19 Dec 2026):
// typed questions land on the right answer, and the answers already
// there keep theirs.

const test = require("node:test");
const assert = require("node:assert/strict");

const { faqMatch, FAQS } = require("../support-faqs.js");
const {
  MAX_DAYS,
  THREE_DAY_OFF,
  THREE_DAY_OFF_MEMBER,
  MAX_TIP,
  START_HOUR,
} = require("../guides.js");

const idFor = (q) => faqMatch(q)?.faqId ?? null;

test("guide questions get the guide answers", () => {
  for (const q of [
    "how do I book a guide",
    "can I hire a local guide for 3 days",
    "how much is a guide for 2 days",
    "can I tip my guide",
    "is there a trekking guide in Araku",
    "guided treks near Hyderabad",
  ]) {
    assert.equal(idFor(q), "local-guides", q);
  }

  for (const q of [
    "cancel my guide booking",
    "refund for my guide booking",
    "my guide didn't come",
    "the guide cancelled my booking",
  ]) {
    assert.equal(idFor(q), "guide-cancel", q);
  }
});

test("Tirumala questions get Tirumala live", () => {
  for (const q of [
    "tirumala darshan wait time",
    "TTD news",
    "any Tirumala updates today",
    "SSD tokens today",
    "tirupati darshan tickets",
  ]) {
    assert.equal(idFor(q), "tirumala-live", q);
  }
});

test("the answers already there keep their questions", () => {
  assert.equal(idFor("cancel my bus ticket"), "cancel-booking");
  assert.equal(idFor("cancel my booking"), "cancel-booking");
  assert.equal(idFor("which places does Batasari cover"), "destinations");
  assert.equal(idFor("how much is premium"), "premium-price");
  assert.equal(idFor("can I get a refund"), "refund");
  assert.equal(idFor("how do I join a trip"), "join-trip");
  // A place's trip guide in Explore is not a local guide.
  assert.notEqual(idFor("trip guide for Araku"), "local-guides");
});

// Lokesh, 20 Dec 2026: guide booking waits until there are more users,
// "but keep ready". Explore hides Local guides until one is approved, so
// the answer must be true with no guide live and stay true after.
test("the guide answer is true before any guide is live", () => {
  const book = FAQS.find((f) => f.id === "local-guides").answer;
  assert.doesNotMatch(book, /^Yes\b/);
  assert.match(book, /once our team has checked and approved them/);
  assert.match(book, /If you don't see that section, no guide is live yet/);
});

test("the guide answers say what the server does", () => {
  const book = FAQS.find((f) => f.id === "local-guides").answer;
  const cancel = FAQS.find((f) => f.id === "guide-cancel").answer;

  assert.equal(MAX_DAYS, 3);
  assert.match(book, /1, 2 or 3 days/);
  assert.match(book, new RegExp(`up to ₹${THREE_DAY_OFF} less`));
  assert.match(book, new RegExp(`up to ₹${THREE_DAY_OFF_MEMBER} for`));
  assert.match(book, new RegExp(`up to ₹${MAX_TIP.toLocaleString("en-IN")}`));

  assert.equal(START_HOUR.morning, 8);
  assert.equal(START_HOUR.full, 8);
  assert.equal(START_HOUR.afternoon, 14);
  assert.match(cancel, /24 hours before the start \(8 AM for a morning or a full day/);
  assert.match(cancel, /2 PM for an afternoon/);
});

test("travellers near me get Connect's Nearby, places stay with Home", () => {
  for (const q of [
    "how do I see travellers near me",
    "people nearby",
    "who is near me in connect",
    "how to turn off nearby",
    "travellers nearby",
  ]) {
    assert.equal(idFor(q), "connect-nearby", q);
  }
  for (const q of ["restaurants near me", "what's around me"]) {
    assert.equal(idFor(q), "nearby", q);
  }
});

test("Connect answers say what the app does now", () => {
  const who = FAQS.find((f) => f.id === "connections").answer;
  // Men have no group of their own (14 Oct 2026).
  assert.doesNotMatch(who, /Women, Men/);
  assert.match(who, /Prefer not to say/);

  const near = FAQS.find((f) => f.id === "connect-nearby").answer;
  assert.match(near, /Verified travellers within 10 km/);
  assert.match(near, /24 hours/);
  assert.match(near, /never their exact spot or a map/);
});
