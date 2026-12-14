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
