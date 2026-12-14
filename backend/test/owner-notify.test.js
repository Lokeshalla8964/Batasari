// node --test test/
//
// owner-notify.js: phoneOnly notices (face checks) never send an email.

const test = require("node:test");
const assert = require("node:assert/strict");

const { tellOwner } = require("../owner-notify.js");

function fakeDb() {
  const asked = [];
  const q = (name) => ({
    select() { return this; },
    eq() { return this; },
    in() { return this; },
    then(resolve) { asked.push(name); resolve({ data: [{ user_id: "admin-1" }], error: null }); },
  });
  return {
    asked,
    from: q,
    auth: { admin: { getUserById: async () => { asked.push("email lookup"); return { data: { user: { email: "admin@example.invalid" } } }; } } },
  };
}

test("tellOwner: phoneOnly - no email is looked up or sent", async () => {
  const realFetch = global.fetch;
  const sent = [];
  global.fetch = async (url) => { sent.push(String(url)); return { ok: true, json: async () => ({}) }; };
  const oldKey = process.env.RESEND_API_KEY;
  process.env.RESEND_API_KEY = "re_test_not_real";
  try {
    const db = fakeDb();
    await tellOwner(db, { subject: "s", text: "t", count: 1, tag: "x", phoneOnly: true });
    assert.equal(db.asked.includes("email lookup"), false);
    assert.equal(sent.some((u) => u.includes("resend")), false);

    // Without it, the email goes as before.
    const db2 = fakeDb();
    await tellOwner(db2, { subject: "s", text: "t", count: 1, tag: "x" });
    assert.equal(db2.asked.includes("email lookup"), true);
    assert.equal(sent.some((u) => u.includes("resend")), true);
  } finally {
    global.fetch = realFetch;
    if (oldKey === undefined) delete process.env.RESEND_API_KEY;
    else process.env.RESEND_API_KEY = oldKey;
  }
});

// ---------- the website app on a phone (iPhone), 14 Dec 2026 ----------

const push = require("../push.js");
const { registerOwnerNotify, _useClient } = require("../owner-notify.js");

test("push: a message also carries the website app's notification, with a tap link", () => {
  const m = push._messageFor("web-token", {
    title: "Batasari: 1 thing needs you",
    body: "A face check is waiting for you in the staff portal.",
    tag: "verify-waiting",
    private: true,
    data: { type: "staff_check", link: "https://staff.batasariapp.com" },
  });
  assert.equal(m.webpush.notification.title, "Batasari: 1 thing needs you");
  assert.equal(m.webpush.notification.body, "A face check is waiting for you in the staff portal.");
  assert.equal(m.webpush.notification.tag, "verify-waiting");
  assert.equal(m.webpush.headers.Urgency, "high");
  assert.deepEqual(m.webpush.fcm_options, { link: "https://staff.batasariapp.com" });
  assert.equal(m.data.link, "https://staff.batasariapp.com");
  // Android is as before.
  assert.equal(m.android.notification.visibility, "PRIVATE");

  // No link, or not https - no tap link.
  assert.equal(push._messageFor("t", { title: "x", body: "y" }).webpush.fcm_options, undefined);
  assert.equal(push._messageFor("t", { title: "x", data: { link: "http://x" } }).webpush.fcm_options, undefined);
});

function fakeApp() {
  const routes = {};
  return { routes, post: (path, fn) => { routes[path] = fn; } };
}

function fakeRes() {
  return {
    code: 200,
    body: null,
    status(c) { this.code = c; return this; },
    json(b) { this.body = b; return this; },
  };
}

function testDb({ uid = "u1", role = "admin", tokens = ["phone-a"], limited = false } = {}) {
  return {
    auth: { getUser: async (t) => (t === "good" ? { data: { user: { id: uid } }, error: null } : { data: null, error: { message: "bad" } }) },
    from(name) {
      const q = {
        select() { return this; },
        eq() { return this; },
        async maybeSingle() { return { data: name === "user_roles" && role ? { role } : null, error: null }; },
        then(resolve) { resolve({ data: name === "push_tokens" ? tokens.map((token) => ({ token })) : [], error: null }); },
      };
      return q;
    },
    rpc: async (name) => ({ data: name === "rate_limit_hit" ? !limited : null, error: null }),
  };
}

test("test-push: only a signed-in admin, only their own phones", async () => {
  const app = fakeApp();
  registerOwnerNotify(app);
  const route = app.routes["/api/staff/test-push"];

  const run = async (db, body) => {
    _useClient(() => db);
    const res = fakeRes();
    await route({ body }, res);
    return res;
  };

  assert.equal((await run(testDb(), {})).code, 400);
  assert.equal((await run(testDb(), { accessToken: "bad" })).code, 401);
  assert.equal((await run(testDb({ role: "verifier" }), { accessToken: "good" })).code, 403);
  assert.equal((await run(testDb({ role: null }), { accessToken: "good" })).code, 403);
  assert.equal((await run(testDb({ limited: true }), { accessToken: "good" })).code, 429);

  // No Firebase set up here: answered, nothing sent.
  const ok = await run(testDb(), { accessToken: "good" });
  assert.equal(ok.code, 200);
  assert.equal(ok.body.success, true);
});
