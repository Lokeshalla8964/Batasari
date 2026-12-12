// node --test
//
// Guide booking (guides.js): the price comes from the guide, a half day
// only when he takes half days, the slot is held before Razorpay is
// asked, his share is held until the day after the trip, a traveller
// may cancel up to 24 hours before, and a slot lost while paying is
// refunded at once. Supabase and Razorpay are local fakes - no network.

const test = require("node:test");
const assert = require("node:assert/strict");
const express = require("express");

const { indiaToday } = require("../packages.js");
const {
  dayProblem,
  priceFor,
  freeCancelUntil,
  travellerMayCancel,
  payoutAt,
  recordGuideBooking,
} = require("../guides.js");

const day = (n) => {
  const d = new Date(`${indiaToday()}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
};

test("days: from tomorrow to six months ahead", () => {
  assert.equal(dayProblem(day(0)), "Choose a day from tomorrow onwards.");
  assert.equal(dayProblem(day(1)), null);
  assert.equal(dayProblem(day(180)), null);
  assert.match(dayProblem(day(181)), /six months/);
  assert.equal(dayProblem("2026-02-30"), "Choose a day.");
  assert.equal(dayProblem("tomorrow"), "Choose a day.");
});

test("a half day only when the guide has a half-day price", () => {
  const g = { price_full_day: "2000.00", price_half_day: "1200.00" };
  assert.equal(priceFor(g, "full"), 2000);
  assert.equal(priceFor(g, "morning"), 1200);
  assert.equal(priceFor(g, "afternoon"), 1200);
  assert.equal(priceFor({ price_full_day: 2000, price_half_day: null }, "morning"), null);
});

test("free cancellation ends 24 hours before the start, India time", () => {
  // Full day and morning start 8 am, the afternoon 2 pm.
  assert.equal(freeCancelUntil("2027-01-20", "full").toISOString(), "2027-01-19T02:30:00.000Z");
  assert.equal(freeCancelUntil("2027-01-20", "morning").toISOString(), "2027-01-19T02:30:00.000Z");
  assert.equal(freeCancelUntil("2027-01-20", "afternoon").toISOString(), "2027-01-19T08:30:00.000Z");

  assert.equal(travellerMayCancel("2027-01-20", "full", new Date("2027-01-19T02:29:00Z")), true);
  assert.equal(travellerMayCancel("2027-01-20", "full", new Date("2027-01-19T02:31:00Z")), false);
  assert.equal(travellerMayCancel("2027-01-20", "afternoon", new Date("2027-01-19T08:00:00Z")), true);
});

test("the guide is paid at noon the day after the trip", () => {
  assert.equal(new Date(payoutAt("2027-01-20") * 1000).toISOString(), "2027-01-21T06:30:00.000Z");
  assert.equal(new Date(payoutAt("2027-01-31") * 1000).toISOString(), "2027-02-01T06:30:00.000Z");
});

// ---- the order route, with a fake database and Razorpay

const liveGuide = (over = {}) => ({
  id: "11111111-1111-1111-1111-111111111111",
  full_name: "Ravi Kumar",
  places: ["Araku Valley"],
  status: "live",
  approved_at: "2026-12-12T00:00:00Z",
  max_group: 10,
  price_full_day: "2000.00",
  price_half_day: "1200.00",
  commission_percent: "10.00",
  partner_id: "p1",
  partners: { status: "approved", category: "guide", razorpay_account_id: "acc_ABCDEFGHIJ1234" },
  ...over,
});

async function withRoute(guide, fn, { tier = "free", holdError = null } = {}) {
  const guidesPath = require.resolve("../guides.js");
  const supabasePath = require.resolve("@supabase/supabase-js");
  const realSupabase = require.cache[supabasePath];
  const calls = [];

  require.cache[supabasePath] = {
    id: supabasePath, filename: supabasePath, loaded: true,
    exports: {
      createClient: () => ({
        auth: { getUser: async (token) => (token === "good" ? { data: { user: { id: "u1" } } } : { error: new Error("bad") }) },
        rpc: async (name, args) => {
          calls.push([name, args]);
          if (name === "user_tier") return { data: args.uid === "u1" ? tier : null };
          if (name === "guide_hold") return holdError ? { error: { message: holdError } } : { data: "hold-1" };
          return { data: null };
        },
        from: () => ({
          select: () => ({ eq: () => ({ maybeSingle: async () => ({ data: guide, error: null }) }) }),
        }),
      }),
    },
  };
  delete require.cache[guidesPath];
  const { registerGuides } = require("../guides.js");

  const orders = [];
  const razorpay = {
    orders: {
      create: async (o) => {
        orders.push(o);
        return { id: "order_1", amount: o.amount };
      },
    },
  };

  const env = { url: process.env.SUPABASE_URL, key: process.env.SUPABASE_SERVICE_ROLE_KEY };
  process.env.SUPABASE_URL = "http://supabase.test";
  process.env.SUPABASE_SERVICE_ROLE_KEY = "test";

  const app = express();
  app.use(express.json());
  registerGuides(app, { razorpay });
  const server = await new Promise((resolve) => {
    const s = app.listen(0, () => resolve(s));
  });
  const post = async (body) => {
    const response = await fetch(`http://127.0.0.1:${server.address().port}/api/guides/create-order`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    });
    return { status: response.status, body: await response.json() };
  };

  try {
    await fn(post, orders, calls);
  } finally {
    server.close();
    if (realSupabase) require.cache[supabasePath] = realSupabase;
    else delete require.cache[supabasePath];
    delete require.cache[guidesPath];
    process.env.SUPABASE_URL = env.url ?? "";
    process.env.SUPABASE_SERVICE_ROLE_KEY = env.key ?? "";
    if (env.url === undefined) delete process.env.SUPABASE_URL;
    if (env.key === undefined) delete process.env.SUPABASE_SERVICE_ROLE_KEY;
  }
}

test("a good order: the guide's price for the whole group, his share held until after the trip", async () => {
  await withRoute(liveGuide(), async (post, orders, calls) => {
    const r = await post({ accessToken: "good", guideId: liveGuide().id, day: day(5), slot: "full", groupSize: 4, price: 1 });

    assert.equal(r.status, 201);
    assert.equal(r.body.total, 2000);
    assert.equal(r.body.guideName, "Ravi");
    assert.equal(orders.length, 1);
    assert.equal(orders[0].amount, 200000);
    assert.equal(orders[0].transfers[0].amount, 180000);
    assert.equal(orders[0].transfers[0].account, "acc_ABCDEFGHIJ1234");
    assert.equal(orders[0].transfers[0].on_hold, true);
    assert.equal(orders[0].transfers[0].on_hold_until, payoutAt(day(5)));
    assert.equal(orders[0].notes.kind, "guide");
    assert.equal(orders[0].notes.guideBookingId, "hold-1");

    const names = calls.map(([n]) => n);
    assert.ok(names.indexOf("guide_hold") < names.indexOf("guide_set_order"), "held before the order is filed");
  });
});

test("half day price; Premium 2% off comes out of Batasari's commission", async () => {
  await withRoute(liveGuide(), async (post, orders) => {
    const r = await post({ accessToken: "good", guideId: liveGuide().id, day: day(5), slot: "afternoon", groupSize: 2 });
    assert.equal(r.status, 201);
    assert.equal(r.body.total, 1176);
    assert.equal(r.body.discount, 24);
    assert.equal(orders[0].transfers[0].amount, 108000);
  }, { tier: "premium" });
});

test("refused before Razorpay is asked", async () => {
  await withRoute(liveGuide({ price_half_day: null }), async (post, orders) => {
    const id = liveGuide().id;
    assert.equal((await post({ accessToken: "good", guideId: id, day: day(5), slot: "morning", groupSize: 2 })).body.message, "This guide only takes full days.");
    assert.match((await post({ accessToken: "good", guideId: id, day: day(5), slot: "full", groupSize: 11 })).body.message, /up to 10 people/);
    assert.equal((await post({ accessToken: "good", guideId: id, day: day(0), slot: "full", groupSize: 2 })).status, 400);
    assert.equal((await post({ accessToken: "good", guideId: id, day: day(5), slot: "evening", groupSize: 2 })).status, 400);
    assert.equal((await post({ accessToken: "bad", guideId: id, day: day(5), slot: "full", groupSize: 2 })).status, 401);
    assert.equal(orders.length, 0);
  });

  await withRoute(liveGuide({ status: "paused" }), async (post, orders) => {
    assert.equal((await post({ accessToken: "good", guideId: liveGuide().id, day: day(5), slot: "full", groupSize: 2 })).status, 409);
    assert.equal(orders.length, 0);
  });

  await withRoute(liveGuide({ partners: { status: "approved", category: "guide", razorpay_account_id: null } }), async (post, orders) => {
    assert.equal((await post({ accessToken: "good", guideId: liveGuide().id, day: day(5), slot: "full", groupSize: 2 })).status, 409);
    assert.equal(orders.length, 0);
  });
});

test("a slot already taken: the traveller is told, nothing is charged", async () => {
  await withRoute(liveGuide(), async (post, orders) => {
    const r = await post({ accessToken: "good", guideId: liveGuide().id, day: day(5), slot: "full", groupSize: 2 });
    assert.equal(r.status, 409);
    assert.match(r.body.message, /already booked/);
    assert.equal(orders.length, 0);
  }, { holdError: "That time is already booked. Choose another day or half." });
});

// ---- after the payment

function fakeDb(confirmResult) {
  const calls = [];
  const updates = [];
  return {
    calls,
    updates,
    rpc: async (name, args) => {
      calls.push([name, args]);
      if (name === "guide_confirm") return { data: confirmResult };
      return { data: null, error: null };
    },
    from: () => ({
      select: () => ({
        eq: () => ({
          maybeSingle: async () => ({ data: { id: "b1", total_amount: "2000.00", payment_id: "pay_1", booking_id: "row1" } }),
        }),
      }),
      update: (v) => ({ eq: async () => { updates.push(v); return {}; } }),
    }),
  };
}

test("a package or membership payment is not a guide booking", async () => {
  const db = fakeDb("paid");
  assert.equal(await recordGuideBooking({ db, razorpay: {}, order: { id: "o", notes: { kind: "package" } }, paymentId: "p", bookingRowId: "r" }), null);
  assert.equal(db.calls.length, 0);
});

test("paid: recorded, no refund", async () => {
  const db = fakeDb("paid");
  const refunds = [];
  const razorpay = { payments: { refund: async (...a) => { refunds.push(a); return { id: "rf" }; } } };
  assert.equal(await recordGuideBooking({ db, razorpay, order: { id: "order_1", notes: { kind: "guide" } }, paymentId: "pay_1", bookingRowId: "row1" }), "paid");
  assert.equal(refunds.length, 0);
});

test("slot lost while paying: refunded in full, the guide's held share comes back", async () => {
  const db = fakeDb("conflict");
  const refunds = [];
  const razorpay = { payments: { refund: async (...a) => { refunds.push(a); return { id: "rfnd_1" }; } } };

  assert.equal(await recordGuideBooking({ db, razorpay, order: { id: "order_1", notes: { kind: "guide" } }, paymentId: "pay_1", bookingRowId: "row1" }), "conflict");
  assert.equal(refunds.length, 1);
  assert.equal(refunds[0][0], "pay_1");
  assert.equal(refunds[0][1].amount, 200000);
  assert.equal(refunds[0][1].reverse_all, 1);

  const release = db.calls.find(([n]) => n === "guide_release");
  assert.equal(release[1].p_status, "refunded");
  assert.equal(release[1].p_refund_id, "rfnd_1");
  assert.deepEqual(db.updates, [{ status: "refunded" }]);
});

test("a confirm that finds no booking is raised, not swallowed", async () => {
  await assert.rejects(
    recordGuideBooking({ db: fakeDb("missing"), razorpay: {}, order: { id: "order_9", notes: { kind: "guide" } }, paymentId: "p", bookingRowId: "r" }),
    /missing/
  );
});
