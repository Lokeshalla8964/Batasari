// node --test
//
// Package problems (package-problems.js): a traveller's report keeps the
// operator's share held, the operator can give their side, and an admin's
// decision moves the money the right way - release, full refund, or a
// part refund from the operator's share. Supabase and Razorpay are local
// fakes: nothing real is held, refunded or emailed.

const test = require("node:test");
const assert = require("node:assert/strict");

const { _reportProblem, _operatorSide, _decide, _lastReportDay } = require("../package-problems.js");

function fakeDb(tables = {}, { rpcError = null } = {}) {
  const data = Object.fromEntries(Object.entries(tables).map(([k, v]) => [k, v.map((r) => ({ ...r }))]));
  const calls = [];

  function query(table) {
    data[table] ??= [];
    const tests = [];
    let op = "select";
    let patch = null;
    let single = false;
    let inserted = null;

    const q = {
      select() { return q; },
      eq(c, v) { tests.push((r) => r[c] === v); return q; },
      is(c, v) { tests.push((r) => (r[c] ?? null) === v); return q; },
      maybeSingle() { single = true; return q; },
      single() { single = true; return q; },
      update(fields) { op = "update"; patch = fields; return q; },
      insert(row) {
        if (table === "package_problems" && data[table].some((r) => r.booking_id === row.booking_id)) {
          inserted = { error: { code: "23505", message: "duplicate" } };
        } else {
          const r = { id: `prob-${data[table].length + 1}`, status: "open", decided_at: null, ...row };
          data[table].push(r);
          inserted = { data: { id: r.id }, error: null };
        }
        return q;
      },
      then(resolve) {
        if (inserted) return resolve(inserted);
        const rows = data[table].filter((r) => tests.every((t) => t(r)));
        if (op === "update") {
          rows.forEach((r) => Object.assign(r, patch));
          return resolve({ data: rows.map((r) => ({ id: r.id })), error: null });
        }
        return resolve({ data: single ? rows[0] ?? null : rows, error: null });
      },
    };
    return q;
  }

  return {
    data,
    calls,
    from: query,
    rpc: async (name, args) => {
      calls.push([name, args]);
      if (name === "partner_package_problem_side") {
        if (rpcError) return { error: { message: rpcError } };
        const p = data.package_problems.find((r) => r.id === args.p_problem);
        Object.assign(p, { operator_side: args.p_side });
      }
      return { data: null, error: null };
    },
    auth: { admin: { getUserById: async (id) => ({ data: { user: { email: `${id}@example.com` } } }) } },
  };
}

function fakeRazorpay({ settled = false, refundFails = false } = {}) {
  const log = [];
  const transfer = { id: "trf_1", on_hold: true, settlement_status: settled ? "settled" : "on_hold" };
  return {
    log,
    payments: {
      fetchTransfer: async (paymentId) => { log.push(["fetchTransfer", paymentId]); return { items: [transfer] }; },
      refund: async (paymentId, body) => {
        log.push(["refund", paymentId, body]);
        if (refundFails) throw { error: { description: "refund failed" } };
        return { id: "rfnd_1" };
      },
    },
    transfers: {
      edit: async (id, body) => { log.push(["edit", id, body]); return {}; },
      reverse: async (id, body) => { log.push(["reverse", id, body]); return {}; },
    },
  };
}

const tables = (over = {}) => ({
  package_bookings: [{
    id: "pb1", user_id: "u1", package_id: "pk1", package_title: "Araku 3 days", travellers: 2,
    travel_date: "2026-12-20", total_amount: 14000, commission_amount: 1400, operator_amount: 12600,
    status: "paid", booking_id: "bk1", created_at: "2026-12-10T10:00:00Z", ...over,
  }],
  packages: [{ id: "pk1", days: 3, partner_id: "pa1" }],
  bookings: [{ id: "bk1", reference: "BTS-TEST1234", provider_payment_id: "pay_1", status: "paid" }],
  partners: [{ id: "pa1", legal_name: "Hill Tours Pvt Ltd", display_name: "Hill Tours", contact_email: "ops@hilltours.example" }],
  profiles: [{ id: "u1", full_name: "Meena Rao" }],
  package_problems: [],
});

function recorder(ok = true) {
  const sent = [];
  return { sent, fn: async (x) => { sent.push(x); return ok; } };
}

const NOW = new Date("2026-12-21T06:00:00Z");
const report = (db, rzp, over = {}) => {
  const told = recorder();
  const mail = recorder();
  return _reportProblem({
    db, razorpay: rzp, userId: "u1", bookingId: "pb1", reason: "not_run",
    details: "Nobody came to pick us up and the operator stopped answering.",
    now: NOW, tell: (_db, n) => told.fn(n), mail: mail.fn, ...over,
  }).then((r) => ({ r, told: told.sent, mail: mail.sent }));
};

const admin = { id: "staff-1", role: "admin" };

// ------------------------------------------------------------
// The report
// ------------------------------------------------------------

test("report: holds the operator's share, tells Lokesh, asks the operator, confirms to the traveller", async () => {
  const db = fakeDb(tables());
  const rzp = fakeRazorpay();
  const { r, told, mail } = await report(db, rzp);

  assert.equal(r.status, 201);
  assert.equal(r.held, true);
  assert.deepEqual(rzp.log.find((l) => l[0] === "edit"), ["edit", "trf_1", { on_hold: 1 }]);
  assert.equal(db.data.package_problems[0].payout_held, true);
  assert.equal(db.data.package_problems[0].partner_id, "pa1");

  assert.equal(told.length, 1);
  assert.match(told[0].text, /Meena Rao reported a problem with BTS-TEST1234/);
  assert.match(told[0].text, /on hold until you decide/);

  const toOperator = mail.find((m) => m.to === "ops@hilltours.example");
  assert.match(toOperator.text, /give your side within 3 days/);
  assert.match(toOperator.text, /on hold until our team decides/);
  assert.doesNotMatch(toOperator.text, /Meena|u1@example/); // the case, not the traveller's details
  const toTraveller = mail.find((m) => m.to === "u1@example.com");
  assert.match(toTraveller.text, /won't be while our team looks into it/);
});

test("report: already paid out - recorded, and Lokesh is told the money wasn't held", async () => {
  const db = fakeDb(tables());
  const rzp = fakeRazorpay({ settled: true });
  const { r, told } = await report(db, rzp);
  assert.equal(r.status, 201);
  assert.equal(r.held, false);
  assert.equal(rzp.log.some((l) => l[0] === "edit"), false);
  assert.match(told[0].text, /already paid out/);
});

test("report: one per booking, only your own, only paid, only in time", async () => {
  const db = fakeDb(tables());
  assert.equal((await report(db, fakeRazorpay())).r.status, 201);
  assert.equal((await report(db, fakeRazorpay())).r.status, 409);

  assert.equal((await report(fakeDb(tables()), fakeRazorpay(), { userId: "someone-else" })).r.status, 404);
  assert.equal((await report(fakeDb(tables({ status: "refunded" })), fakeRazorpay())).r.status, 409);
  assert.equal((await report(fakeDb(tables()), fakeRazorpay(), { reason: "bad" })).r.status, 400);
  assert.equal((await report(fakeDb(tables()), fakeRazorpay(), { details: "bad" })).r.status, 400);

  // A 3-day trip from 20 Dec ends 22 Dec; reports until 30 days later.
  assert.equal(_lastReportDay("2026-12-20", 3), "2027-01-21");
  const late = await report(fakeDb(tables()), fakeRazorpay(), { now: new Date("2027-01-22T06:00:00Z") });
  assert.equal(late.r.status, 409);
});

// ------------------------------------------------------------
// The operator's side
// ------------------------------------------------------------

test("operator's side: saved through the database's own check, and Lokesh is told", async () => {
  const db = fakeDb(tables());
  await report(db, fakeRazorpay());
  const told = recorder();
  const r = await _operatorSide({
    db, userDb: db, problemId: "prob-1", side: "We waited at the station from 6 am; their phone was off.",
    tell: (_db, n) => told.fn(n),
  });
  assert.equal(r.status, 200);
  assert.equal(db.data.package_problems[0].operator_side, "We waited at the station from 6 am; their phone was off.");
  assert.match(told.sent[0].text, /Hill Tours replied about BTS-TEST1234/);

  const refused = await _operatorSide({ db: fakeDb(tables(), { rpcError: "This problem is closed" }), userDb: fakeDb(tables(), { rpcError: "This problem is closed" }), problemId: "prob-1", side: "Some long enough side text." });
  assert.equal(refused.status, 409);
});

// ------------------------------------------------------------
// The decision
// ------------------------------------------------------------

async function caseOpen(rzpOptions) {
  const db = fakeDb(tables());
  await report(db, fakeRazorpay());
  return { db, rzp: fakeRazorpay(rzpOptions) };
}

test("decide: pay the operator releases the held share", async () => {
  const { db, rzp } = await caseOpen();
  const mail = recorder();
  const r = await _decide({ db, razorpay: rzp, staff: admin, problemId: "prob-1", decision: "pay", note: "The traveller didn't come to the pick-up.", mail: mail.fn });
  assert.equal(r.status, 200);
  assert.deepEqual(rzp.log.find((l) => l[0] === "edit"), ["edit", "trf_1", { on_hold: 0 }]);
  assert.equal(rzp.log.some((l) => l[0] === "refund"), false);
  assert.equal(db.data.package_problems[0].status, "paid_operator");
  assert.equal(mail.sent.length, 2);
  assert.ok(mail.sent.every((m) => /Why: The traveller didn't come/.test(m.text)));
});

test("decide: a full refund takes everything back from the held share", async () => {
  const { db, rzp } = await caseOpen();
  const r = await _decide({ db, razorpay: rzp, staff: admin, problemId: "prob-1", decision: "refund_full", note: "The trip never ran.", mail: recorder().fn });
  assert.equal(r.status, 200);
  const refund = rzp.log.find((l) => l[0] === "refund");
  assert.equal(refund[1], "pay_1");
  assert.equal(refund[2].amount, 1400000);
  assert.equal(refund[2].reverse_all, 1);
  assert.equal(db.data.package_problems[0].status, "refunded_full");
  assert.equal(db.data.package_bookings[0].status, "refunded");
  assert.equal(db.data.bookings[0].status, "refunded");
});

test("decide: a part refund comes from the operator's share, and the rest is released", async () => {
  const { db, rzp } = await caseOpen();
  const r = await _decide({ db, razorpay: rzp, staff: admin, problemId: "prob-1", decision: "refund_part", amount: 3000, note: "One of three days didn't happen.", mail: recorder().fn });
  assert.equal(r.status, 200);
  assert.deepEqual(rzp.log.map((l) => l[0]), ["fetchTransfer", "reverse", "refund", "edit"]);
  assert.deepEqual(rzp.log[1], ["reverse", "trf_1", { amount: 300000 }]);
  assert.equal(rzp.log[2][2].amount, 300000);
  assert.equal(rzp.log[2][2].reverse_all, undefined);
  assert.deepEqual(rzp.log[3], ["edit", "trf_1", { on_hold: 0 }]);
  assert.equal(db.data.package_problems[0].refund_amount, 3000);

  // Never more than the operator's share.
  const again = await caseOpen();
  const tooMuch = await _decide({ db: again.db, razorpay: again.rzp, staff: admin, problemId: "prob-1", decision: "refund_part", amount: 13000, note: "Too much.", mail: recorder().fn });
  assert.equal(tooMuch.status, 400);
  assert.equal(again.rzp.log.length, 0);
});

test("decide: only once, and a Razorpay failure leaves the case open to try again", async () => {
  const { db, rzp } = await caseOpen({ refundFails: true });
  const failed = await _decide({ db, razorpay: rzp, staff: admin, problemId: "prob-1", decision: "refund_full", note: "The trip never ran.", mail: recorder().fn });
  assert.equal(failed.status, 502);
  assert.equal(db.data.package_problems[0].status, "open");
  assert.equal(db.data.package_problems[0].decided_at, null);

  const ok = await _decide({ db, razorpay: fakeRazorpay(), staff: admin, problemId: "prob-1", decision: "pay", note: "Checked again.", mail: recorder().fn });
  assert.equal(ok.status, 200);
  const twice = await _decide({ db, razorpay: fakeRazorpay(), staff: admin, problemId: "prob-1", decision: "refund_full", note: "Changed my mind.", mail: recorder().fn });
  assert.equal(twice.status, 409);
});

test("decide: a reason is required, because both sides see it", async () => {
  const { db, rzp } = await caseOpen();
  const r = await _decide({ db, razorpay: rzp, staff: admin, problemId: "prob-1", decision: "pay", note: "", mail: recorder().fn });
  assert.equal(r.status, 400);
  assert.equal(rzp.log.length, 0);
});
