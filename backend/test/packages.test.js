// node --test
//
// Private packages (packages.js): the split always adds up, a start date
// must be one the operator can run, and the order route refuses what it
// can't sell before it ever asks Razorpay. Supabase and Razorpay are
// stood in by local fakes - no network.

const test = require("node:test");
const assert = require("node:assert/strict");
const express = require("express");

const {
  splitFor,
  travelDateProblem,
  indiaToday,
  recordPackageBooking,
  payoutAt,
} = require("../packages.js");

test("the commission comes out of the price and the two always add up", () => {
  assert.deepEqual(splitFor({ price: 7000, commissionPercent: 10, travellers: 2 }), {
    gross: 14000,
    discount: 0,
    total: 14000,
    commission: 1400,
    operator: 12600,
  });

  // An odd rate: rounded to the rupee, and the operator takes the rest.
  for (const [price, percent, people, member] of [[6499, 12.5, 3, 0], [1999.5, 7.25, 1, 2], [100, 0, 4, 2], [250, 30, 7, 2], [5000, 1, 2, 2]]) {
    const split = splitFor({ price, commissionPercent: percent, travellers: people, memberDiscountPercent: member });

    assert.equal(split.commission + split.operator, split.total);
    assert.ok(Number.isInteger(split.total) && Number.isInteger(split.commission));
  }
});

test("Premium: 2% off, out of Batasari's commission - the operator gets the same", () => {
  const free = splitFor({ price: 7000, commissionPercent: 12.5, travellers: 2 });
  const member = splitFor({ price: 7000, commissionPercent: 12.5, travellers: 2, memberDiscountPercent: 2 });

  assert.deepEqual(member, { gross: 14000, discount: 280, total: 13720, commission: 1470, operator: 12250 });
  assert.equal(member.operator, free.operator);

  // A 1% commission: the discount stops at it, the operator still gets the same.
  const thin = splitFor({ price: 5000, commissionPercent: 1, travellers: 2, memberDiscountPercent: 2 });
  assert.deepEqual(thin, { gross: 10000, discount: 100, total: 9900, commission: 0, operator: 9900 });
});

test("India's date, not the server's: 7 pm UTC is already tomorrow in India", () => {
  assert.equal(indiaToday(new Date("2026-11-01T19:00:00Z")), "2026-11-02");
  assert.equal(indiaToday(new Date("2026-11-01T10:00:00Z")), "2026-11-01");
});

test("a start date: from tomorrow, within a year, inside the package's own dates", () => {
  const now = new Date("2026-11-01T06:00:00Z"); // 11:30 am in India
  const open = {};

  assert.equal(travelDateProblem("2026-11-02", open, now), null);
  assert.match(travelDateProblem("2026-11-01", open, now), /from tomorrow/);
  assert.match(travelDateProblem("2026-10-20", open, now), /from tomorrow/);
  assert.match(travelDateProblem("2027-11-05", open, now), /within the next year/);
  assert.match(travelDateProblem("2026-02-30", open, now), /Choose the day/);
  assert.match(travelDateProblem("tomorrow", open, now), /Choose the day/);
  assert.match(travelDateProblem(undefined, open, now), /Choose the day/);

  const season = { available_from: "2026-12-01", available_to: "2027-02-28" };

  assert.equal(travelDateProblem("2026-12-15", season, now), null);
  assert.match(travelDateProblem("2026-11-20", season, now), /runs from 2026-12-01/);
  assert.match(travelDateProblem("2027-03-01", season, now), /runs until 2027-02-28/);
});

test("a booking records its date, once per payment", async () => {
  const inserted = [];
  const db = {
    from: () => ({
      select: () => ({ eq: () => ({ maybeSingle: async () => ({ data: null }) }) }),
      insert: (row) => {
        inserted.push(row);
        return { select: () => ({ single: async () => ({ data: { id: "pb1" }, error: null }) }) };
      },
    }),
  };
  const order = {
    notes: {
      kind: "package", packageId: "p1", userId: "u1", travellers: "2",
      total: "14000", commission: "1400", operator: "12600",
      packageTitle: "Araku 3 days", priceAtBooking: "7000", travelDate: "2026-11-20",
    },
  };

  const id = await recordPackageBooking({ db, order, paymentId: "pay_1", bookingRowId: "b1" });

  assert.equal(id, "pb1");
  assert.equal(inserted[0].travel_date, "2026-11-20");
  assert.equal(inserted[0].status, "paid");
  assert.equal(inserted[0].commission_amount + inserted[0].operator_amount, inserted[0].total_amount);

  // Not a package order: nothing written.
  assert.equal(await recordPackageBooking({ db, order: { notes: { kind: "premium" } } }), null);
  assert.equal(inserted.length, 1);
});

// ------------------------------------------------------------
// The order route
// ------------------------------------------------------------

/// A package as the route reads it, with its operator.
const live = (over = {}) => ({
  id: "a0000000-0000-4000-8000-000000000001",
  title: "Araku 3 days",
  destination: "Araku Valley",
  price: 7000,
  commission_percent: 10,
  status: "live",
  max_travellers: 6,
  available_from: null,
  available_to: null,
  partner_id: "p1",
  days: 3,
  partners: { status: "approved", category: "package", razorpay_account_id: "acc_ABCDEFGHIJ1234" },
  ...over,
});

async function withRoute(pkg, fn, tier = "free") {
  const packagesPath = require.resolve("../packages.js");
  const supabasePath = require.resolve("@supabase/supabase-js");
  const realSupabase = require.cache[supabasePath];

  // The route's own database client, faked: the payer is u1, and the
  // package is whatever this test says.
  require.cache[supabasePath] = {
    id: supabasePath, filename: supabasePath, loaded: true,
    exports: {
      createClient: () => ({
        auth: { getUser: async (token) => (token === "good" ? { data: { user: { id: "u1" } } } : { error: new Error("bad") }) },
        rpc: async (fn, args) => (fn === "user_tier" && args.uid === "u1" ? { data: tier } : { data: null }),
        from: () => ({
          select: () => ({ eq: () => ({ maybeSingle: async () => ({ data: pkg, error: null }) }) }),
        }),
      }),
    },
  };
  delete require.cache[packagesPath];
  const { registerPackages } = require("../packages.js");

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
  registerPackages(app, { razorpay });
  const server = await new Promise((resolve) => {
    const s = app.listen(0, () => resolve(s));
  });
  const post = async (body) => {
    const response = await fetch(`http://127.0.0.1:${server.address().port}/api/packages/create-order`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    });

    return { status: response.status, body: await response.json() };
  };

  try {
    await fn(post, orders);
  } finally {
    server.close();
    if (realSupabase) require.cache[supabasePath] = realSupabase;
    else delete require.cache[supabasePath];
    delete require.cache[packagesPath];
    process.env.SUPABASE_URL = env.url ?? "";
    process.env.SUPABASE_SERVICE_ROLE_KEY = env.key ?? "";
    if (env.url === undefined) delete process.env.SUPABASE_URL;
    if (env.key === undefined) delete process.env.SUPABASE_SERVICE_ROLE_KEY;
  }
}

/// Tomorrow and a week from now, in India.
const day = (n) => {
  const d = new Date(`${indiaToday()}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
};

test("a good order: priced from the table, split to the operator's account", async () => {
  await withRoute(live(), async (post, orders) => {
    const r = await post({ accessToken: "good", packageId: live().id, travellers: 2, travelDate: day(7), price: 1 });

    assert.equal(r.status, 201);
    assert.equal(r.body.total, 14000);
    assert.equal(r.body.commission, undefined, "the traveller is never told the split");
    assert.equal(orders[0].amount, 1400000);
    assert.deepEqual(orders[0].transfers.map((t) => [t.account, t.amount]), [["acc_ABCDEFGHIJ1234", 1260000]]);
    assert.equal(orders[0].notes.travelDate, day(7));
    assert.equal(orders[0].notes.commission, "1400");
    assert.equal(orders[0].notes.userId, "u1");

    // The operator's share is held until noon 2 days after the 3-day trip.
    assert.equal(orders[0].transfers[0].on_hold, true);
    assert.equal(orders[0].transfers[0].on_hold_until, payoutAt(day(7), 3));
  });
});

test("the operator is paid at noon, India time, 2 days after the trip's last day", () => {
  // A 3-day trip from 10 Jan ends 12 Jan: paid 14 Jan, 12:00 IST.
  assert.equal(payoutAt("2027-01-10", 3), Date.parse("2027-01-14T12:00:00+05:30") / 1000);
  // A day trip on 31 Jan: paid 2 Feb.
  assert.equal(payoutAt("2027-01-31", 1), Date.parse("2027-02-02T12:00:00+05:30") / 1000);
  // No length on file counts as one day.
  assert.equal(payoutAt("2027-01-31", null), payoutAt("2027-01-31", 1));
});

test("a Premium member's order: 2% less, the operator's transfer the same", async () => {
  await withRoute(live(), async (post, orders) => {
    const r = await post({ accessToken: "good", packageId: live().id, travellers: 2, travelDate: day(7) });

    assert.equal(r.status, 201);
    assert.equal(r.body.total, 13720);
    assert.equal(r.body.discount, 280);
    assert.equal(orders[0].amount, 1372000);
    assert.equal(orders[0].transfers[0].amount, 1260000);
    assert.equal(orders[0].notes.discount, "280");
    assert.equal(orders[0].notes.commission, "1120");
  }, "premium");
});

test("a new package's first day: members only", async () => {
  const fresh = live({ public_at: new Date(Date.now() + 20 * 60 * 60 * 1000).toISOString() });

  await withRoute(fresh, async (post, orders) => {
    const r = await post({ accessToken: "good", packageId: live().id, travellers: 1, travelDate: day(7) });
    assert.equal(r.status, 409);
    assert.match(r.body.message, /Premium members get this package first/);
    assert.equal(orders.length, 0);
  });

  await withRoute(fresh, async (post) => {
    const r = await post({ accessToken: "good", packageId: live().id, travellers: 1, travelDate: day(7) });
    assert.equal(r.status, 201);
  }, "premium");
});

test("refused before Razorpay: signed out, bad dates, too many people, not for sale", async () => {
  await withRoute(live(), async (post, orders) => {
    assert.equal((await post({ accessToken: "bad", packageId: live().id, travellers: 2, travelDate: day(7) })).status, 401);
    assert.equal((await post({ accessToken: "good", packageId: live().id, travellers: 2, travelDate: day(0) })).status, 400);
    assert.equal((await post({ accessToken: "good", packageId: live().id, travellers: 2 })).status, 400);
    assert.equal((await post({ accessToken: "good", packageId: live().id, travellers: 7, travelDate: day(7) })).status, 400);
    assert.equal((await post({ accessToken: "good", packageId: live().id, travellers: 1.5, travelDate: day(7) })).status, 400);
    assert.equal((await post({ accessToken: "good", packageId: "x'; drop", travellers: 1, travelDate: day(7) })).status, 400);
    assert.equal(orders.length, 0);
  });

  await withRoute(live({ status: "paused" }), async (post, orders) => {
    assert.equal((await post({ accessToken: "good", packageId: live().id, travellers: 1, travelDate: day(7) })).status, 409);
    assert.equal(orders.length, 0);
  });

  await withRoute(live({ partners: { status: "suspended", category: "package", razorpay_account_id: "acc_ABCDEFGHIJ1234" } }), async (post) => {
    assert.equal((await post({ accessToken: "good", packageId: live().id, travellers: 1, travelDate: day(7) })).status, 409);
  });

  await withRoute(live({ partners: { status: "approved", category: "package", razorpay_account_id: null } }), async (post, orders) => {
    assert.equal((await post({ accessToken: "good", packageId: live().id, travellers: 1, travelDate: day(7) })).status, 409);
    assert.equal(orders.length, 0);
  });
});
