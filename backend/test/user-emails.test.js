// node --test test/
//
// Emails to travellers (user-emails.js): what they say, that only the
// database can send them, the daily cap, that nobody is emailed twice
// when Resend refuses, and the unsubscribe link.

const test = require("node:test");
const assert = require("node:assert/strict");

const ue = require("../user-emails.js");
const { _forgetSecret } = require("../auto-verify.js");

const SECRET = "s".repeat(64);
const A = "11111111-2222-4333-8444-555555555555";
const B = "66666666-7777-4888-9999-aaaaaaaaaaaa";

test("welcome: the free month for getting verified, with the steps", () => {
  const e = ue._welcomeEmail({ firstName: "Asha", unsubscribe: "https://x.invalid/u" });
  assert.equal(e.subject, "Welcome to Batasari: get verified, get 1 month of Premium free");
  assert.match(e.text, /^Hi Asha,/);
  assert.match(e.text, /Tap "Not verified yet"/);
  assert.match(e.text, /30 days of Premium are added automatically/);
  assert.match(e.text, /Unsubscribe: https:\/\/x\.invalid\/u/);
  assert.match(e.html, /href="https:\/\/x\.invalid\/u"/);
  assert.doesNotMatch(e.text, /₹/, "the welcome is about the free month, not a price");
});

test("welcome: no name set still reads well", () => {
  assert.match(ue._welcomeEmail({ firstName: null, unsubscribe: "u" }).text, /^Hi there,/);
});

test("premium: only Rs 9 while the early-member price runs", () => {
  const e = ue._premiumEmail({ firstName: "Ravi", price: 9, isIntro: true, verified: true, unsubscribe: "u" });
  assert.equal(e.subject, "Batasari Premium: only ₹9 for 1 month");
  assert.match(e.text, /only ₹9 for 1 month - our early-member price/);
  assert.match(e.text, /https:\/\/app\.batasariapp\.com\/\?pay=premium/);
  assert.match(e.html, /Get Premium for ₹9/);
  assert.doesNotMatch(e.text, /Not verified yet/, "verified people aren't told to verify");
});

test("premium: the price after the early-member price, and the free month for the unverified", () => {
  const e = ue._premiumEmail({ firstName: "Ravi", price: 29, isIntro: false, verified: false, unsubscribe: "u" });
  assert.equal(e.subject, "Batasari Premium: ₹29 for 1 month");
  assert.doesNotMatch(e.text, /only|early-member/);
  assert.match(e.text, /Not verified yet\? Get verified and we'll add 1 month of Premium free/);
});

test("premium: a name can't inject HTML", () => {
  const e = ue._premiumEmail({ firstName: "<b>x</b>", price: 9, isIntro: true, verified: true, unsubscribe: "u" });
  assert.match(e.html, /Hi &lt;b&gt;x&lt;\/b&gt;,/);
});

test("renew: the day it ends in India, what pauses, that nothing is deleted, and the renew link", () => {
  // 18:57 UTC on 10 Jan is 00:27 on 11 Jan in India.
  const e = ue._renewEmail({ firstName: "Asha", expiresAt: "2027-01-10T18:57:07Z", price: 9, isIntro: true, unsubscribe: "u" });
  assert.equal(e.subject, "Your Batasari Premium ends on 11 January");
  assert.match(e.text, /^Hi Asha,/);
  assert.match(e.text, /some Premium features pause/);
  assert.match(e.text, /Nothing is deleted/);
  assert.match(e.text, /carry on from where you left/);
  assert.match(e.text, /only ₹9 for 1 month/);
  assert.match(e.text, /lose no days/);
  assert.match(e.text, /https:\/\/app\.batasariapp\.com\/\?pay=premium/);
  assert.match(e.html, /Renew Premium for ₹9/);
});

test("renew: after the early-member price, no 'only'", () => {
  const e = ue._renewEmail({ firstName: null, expiresAt: "2027-03-01T06:00:00Z", price: 29, isIntro: false, unsubscribe: "u" });
  assert.equal(e.subject, "Your Batasari Premium ends on 1 March");
  assert.match(e.text, /^Hi there,/);
  assert.doesNotMatch(e.text, /only|early-member/);
});

test("unsubscribe tokens: right account only", () => {
  const t = ue._unsubscribeToken(SECRET, A);
  assert.equal(t.length, 32);
  assert.equal(ue._tokenOk(SECRET, A, t), true);
  assert.equal(ue._tokenOk(SECRET, B, t), false);
  assert.equal(ue._tokenOk(SECRET, A, t.slice(0, 31) + "x"), false);
  assert.equal(ue._tokenOk(SECRET, A, ""), false);
  assert.match(ue._unsubscribeUrl(SECRET, A), new RegExp(`/api/emails/unsubscribe\\?u=${A}&t=${t}$`));
});

/// A fake of the parts of supabase-js the module uses, keeping what it
/// was asked to do.
function fakeDb({ sentToday = 0, due = [], subscriptions = 8 } = {}) {
  const log = { inserted: [], deleted: [], optOuts: [], rpc: [] };
  let nextId = 1;
  const db = {
    log,
    rpc: async (name, args) => {
      if (name === "auto_verify_secret") return { data: SECRET, error: null };
      log.rpc.push([name, args]);
      return { data: due, error: null };
    },
    from(table) {
      const q = {
        select(_cols, opts) {
          if (opts?.head) {
            const count = table === "subscriptions" ? subscriptions : sentToday;
            return { gte: async () => ({ count, error: null }), then: (r) => r({ count, error: null }) };
          }
          return q;
        },
        insert(rows) {
          const withIds = rows.map((r) => ({ id: nextId++, ...r }));
          log.inserted.push(...withIds);
          return { select: async () => ({ data: withIds, error: null }) };
        },
        delete() {
          return { in: async (_c, ids) => { log.deleted.push(...ids); return { error: null }; } };
        },
        upsert: async (row) => { log.optOuts.push(row.user_id); return { error: null }; },
      };
      return q;
    },
  };
  return db;
}

function fakeApp() {
  const routes = { get: {}, post: {} };
  ue.registerUserEmails({
    get: (p, h) => (routes.get[p] = h),
    post: (p, h) => (routes.post[p] = h),
  });
  return routes;
}

function fakeRes() {
  const res = { status: 200, body: null, kind: null };
  res.status = function (c) { res.code = c; return res; };
  res.json = function (b) { res.body = b; return res; };
  res.type = function (t) { res.kind = t; return res; };
  res.send = function (b) { res.body = b; return res; };
  res.code = 200;
  return res;
}

const fromDb = { body: {}, get: () => SECRET };

test("jobs: without the database's secret nothing is read or sent", async () => {
  _forgetSecret();
  const db = fakeDb({ due: [{ user_id: A, email: "a@example.invalid", first_name: "A" }] });
  let sent = 0;
  ue._useClient(() => db);
  ue._useSender(async (emails) => { sent += emails.length; return true; });
  const routes = fakeApp();

  const res = fakeRes();
  await routes.post["/api/emails/welcome"]({ body: {}, get: () => "wrong-secret-wrong-secret-wrong-secret-xx" }, res);
  assert.equal(res.code, 403);
  assert.equal(sent, 0);
  assert.equal(db.log.inserted.length, 0);
  _forgetSecret();
});

test("welcome: sends to who's due, one email each, and records them", async () => {
  _forgetSecret();
  const db = fakeDb({ due: [
    { user_id: A, email: "a@example.invalid", first_name: "Asha" },
    { user_id: B, email: "b@example.invalid", first_name: null },
  ] });
  let batch = null;
  ue._useClient(() => db);
  ue._useSecret(async () => SECRET);
  ue._useSender(async (emails) => { batch = emails; return true; });
  const routes = fakeApp();

  const res = fakeRes();
  await routes.post["/api/emails/welcome"](fromDb, res);

  assert.equal(res.body.sent, 2);
  assert.deepEqual(db.log.rpc[0], ["email_welcome_due", { p_since: ue.WELCOME_FROM, p_limit: 20 }]);
  assert.deepEqual(batch.map((e) => e.to), [["a@example.invalid"], ["b@example.invalid"]]);
  assert.equal(batch[0].from, "Batasari <team@mail.batasariapp.com>");
  assert.equal(batch[0].reply_to, "support@batasariapp.com");
  assert.match(batch[0].headers["List-Unsubscribe"], new RegExp(`u=${A}&t=`));
  assert.equal(batch[0].headers["List-Unsubscribe-Post"], "List-Unsubscribe=One-Click");
  assert.deepEqual(db.log.inserted.map((r) => [r.user_id, r.kind]), [[A, "welcome"], [B, "welcome"]]);
  _forgetSecret();
});

test("premium: asks only for what fits under the daily cap, at today's price", async () => {
  const db = fakeDb({ sentToday: 35, due: [{ user_id: A, email: "a@example.invalid", first_name: "A", is_verified: false }] });
  let batch = null;
  ue._useClient(() => db);
  ue._useSecret(async () => SECRET);
  ue._useSender(async (emails) => { batch = emails; return true; });
  const routes = fakeApp();

  const res = fakeRes();
  await routes.post["/api/emails/premium"](fromDb, res);
  _forgetSecret();

  assert.deepEqual(db.log.rpc[0], ["email_premium_due", { p_limit: ue.DAILY_CAP - 35 }]);
  assert.equal(batch[0].subject, "Batasari Premium: only ₹9 for 1 month");
  assert.equal(res.body.sent, 1);
});

test("renew job: asks for who's due, sends, and records it as renew", async () => {
  const db = fakeDb({ sentToday: 10, due: [{ user_id: A, email: "a@example.invalid", first_name: "Asha", expires_at: "2027-01-10T18:57:07Z" }] });
  let batch = null;
  ue._useClient(() => db);
  ue._useSecret(async () => SECRET);
  ue._useSender(async (emails) => { batch = emails; return true; });
  const routes = fakeApp();

  const res = fakeRes();
  await routes.post["/api/emails/renew"](fromDb, res);
  _forgetSecret();

  assert.deepEqual(db.log.rpc[0], ["email_renew_due", { p_limit: ue.DAILY_CAP - 10 }]);
  assert.equal(batch[0].subject, "Your Batasari Premium ends on 11 January");
  assert.deepEqual(db.log.inserted.map((r) => [r.user_id, r.kind]), [[A, "renew"]]);
  assert.equal(res.body.sent, 1);
});

test("cap reached: nothing is asked for or sent", async () => {
  const db = fakeDb({ sentToday: ue.DAILY_CAP, due: [{ user_id: A, email: "a@example.invalid" }] });
  let called = false;
  ue._useClient(() => db);
  ue._useSecret(async () => SECRET);
  ue._useSender(async () => { called = true; return true; });
  const routes = fakeApp();

  const res = fakeRes();
  await routes.post["/api/emails/premium"](fromDb, res);
  _forgetSecret();

  assert.equal(res.body.sent, 0);
  assert.equal(called, false);
  assert.equal(db.log.rpc.length, 0);
});

test("Resend refuses: the claimed rows are given back so they go next time", async () => {
  const db = fakeDb({ due: [{ user_id: A, email: "a@example.invalid", first_name: "A" }] });
  ue._useClient(() => db);
  ue._useSecret(async () => SECRET);
  ue._useSender(async () => false);
  const routes = fakeApp();

  const res = fakeRes();
  await routes.post["/api/emails/welcome"](fromDb, res);
  _forgetSecret();

  assert.equal(res.body.sent, 0);
  assert.deepEqual(db.log.deleted, db.log.inserted.map((r) => r.id));
});

test("unsubscribe: opening the link only shows a button", async () => {
  const db = fakeDb();
  ue._useClient(() => db);
  ue._useSecret(async () => SECRET);
  const routes = fakeApp();

  const res = fakeRes();
  routes.get["/api/emails/unsubscribe"]({ query: { u: A, t: ue._unsubscribeToken(SECRET, A) } }, res);
  assert.equal(res.kind, "html");
  assert.match(res.body, /<form method="post"/);
  assert.equal(db.log.optOuts.length, 0);
});

test("unsubscribe: the button (or Gmail's one-click) records it; a wrong link doesn't", async () => {
  const db = fakeDb();
  ue._useClient(() => db);
  ue._useSecret(async () => SECRET);
  const routes = fakeApp();

  const bad = fakeRes();
  await routes.post["/api/emails/unsubscribe"]({ query: { u: A, t: ue._unsubscribeToken(SECRET, B) } }, bad);
  assert.equal(bad.code, 400);
  assert.equal(db.log.optOuts.length, 0);

  const ok = fakeRes();
  await routes.post["/api/emails/unsubscribe"]({ query: { u: A, t: ue._unsubscribeToken(SECRET, A) } }, ok);
  assert.match(ok.body, /you won't get these emails again/);
  assert.deepEqual(db.log.optOuts, [A]);
});
