// node --test
//
// The founding price (pricing.js): Rs 9 for 1 month and Rs 24 for 3
// months until Lokesh ends it - not after 200 members (12 Dec 2026).

const test = require("node:test");
const assert = require("node:assert/strict");

const pricing = require("../pricing.js");

const price = (offer, id) => offer.plans.find((p) => p.id === id).price;

test("the founding price is on", () => {
  assert.equal(pricing.FOUNDING_PRICE_ON, true);
});

test("Rs 9 and Rs 24 however many members there are - no end at 200", () => {
  for (const members of [0, 25, 199, 200, 201, 5000]) {
    const offer = pricing.membershipPricing(members);
    assert.equal(offer.isIntro, true, `${members} members`);
    assert.equal(offer.monthlyPrice, 9);
    assert.equal(price(offer, "1m"), 9);
    assert.equal(price(offer, "3m"), 24);
    assert.equal(offer.introSeatsLeft, 0, "no count of places is shown");
  }
});

test("a plan bought at 500 members is still the founding price", () => {
  assert.equal(pricing.resolveMembershipPlan("1m", 500).price, 9);
  assert.equal(pricing.resolveMembershipPlan("3m", 500).price, 24);
});

test("when Lokesh ends it: Rs 29 and Rs 78", () => {
  const offer = pricing.membershipPricing(10, false);
  assert.equal(offer.isIntro, false);
  assert.equal(price(offer, "1m"), 29);
  assert.equal(price(offer, "3m"), 78);
});
