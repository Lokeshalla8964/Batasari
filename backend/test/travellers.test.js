// node --test test/
//
// Finding a traveller by their Batasari ID (travellers.js), with the
// database faked.

const test = require("node:test");
const assert = require("node:assert/strict");
const express = require("express");

const ME = "11111111-0000-4000-8000-000000000001";
const LOKI = "4f3a9c21-aaaa-4bbb-8ccc-dddddddddddd";

test("a Batasari ID is 8 letters and numbers, however it is typed", () => {
  const { _cleanShortId } = require("../travellers.js");

  assert.equal(_cleanShortId("4F3A9C21"), "4f3a9c21");
  assert.equal(_cleanShortId(" #4f3a 9c21 "), "4f3a9c21");
  assert.equal(_cleanShortId(LOKI), "4f3a9c21");
  assert.equal(_cleanShortId("4F3A9C2"), null);
  assert.equal(_cleanShortId("ZZZZZZZZ"), null);
  assert.equal(_cleanShortId(""), null);
});

test("the ID covers exactly the accounts that start with it", () => {
  const { _idRange } = require("../travellers.js");

  assert.deepEqual(_idRange("4f3a9c21"), [
    "4f3a9c21-0000-0000-0000-000000000000",
    "4f3a9c21-ffff-ffff-ffff-ffffffffffff",
  ]);
});

/// A Supabase client stand-in: each table answers with what [tables]
/// holds for it, and every query's filters are recorded.
function fakeDb(tables, log) {
  return {
    auth: {
      async getUser(token) {
        return token === "good" ? { data: { user: { id: ME } }, error: null } : { data: null, error: { message: "bad" } };
      },
    },
    from(table) {
      const q = { table, calls: [] };
      const chain = new Proxy(q, {
        get(target, prop) {
          if (prop === "then") {
            log.push(q);
            return (resolve) => resolve({ data: tables[table] ?? [], error: null });
          }
          return (...args) => { target.calls.push([prop, ...args]); return chain; };
        },
      });
      return chain;
    },
  };
}

async function withFind(tables, fn) {
  const alerts = require("../alerts.js");
  const real = alerts.serviceClient;
  const log = [];
  alerts.serviceClient = () => fakeDb(tables, log);

  delete require.cache[require.resolve("../travellers.js")];
  const { registerTravellers } = require("../travellers.js");

  const app = express();
  registerTravellers(app);
  const server = await new Promise((r) => { const s = app.listen(0, () => r(s)); });
  const base = `http://127.0.0.1:${server.address().port}/api/travellers/find`;
  const get = (q, token = "good") =>
    fetch(`${base}?id=${q}`, { headers: token ? { Authorization: `Bearer ${token}` } : {} });

  try {
    await fn(get, log);
  } finally {
    alerts.serviceClient = real;
    server.close();
  }
}

const LOKI_ROW = {
  id: LOKI, full_name: "loki", profile_image_url: "javascript:alert(1)", home_city: "Hyderabad", is_verified: true,
};

test("route: finds the traveller, with only what a trip card shows", async () => {
  await withFind({ profiles: [LOKI_ROW] }, async (get, log) => {
    const res = await get("4F3A9C21");
    const body = await res.json();

    assert.equal(res.status, 200);
    assert.deepEqual(body.traveller, {
      id: LOKI, batasariId: "4F3A9C21", name: "loki", photo: null,
      homeCity: "Hyderabad", verified: true, isYou: false,
    });

    const profileQuery = log.find((q) => q.table === "profiles");
    assert.deepEqual(profileQuery.calls.slice(1, 3), [
      ["gte", "id", "4f3a9c21-0000-0000-0000-000000000000"],
      ["lte", "id", "4f3a9c21-ffff-ffff-ffff-ffffffffffff"],
    ]);
    assert.ok(!JSON.stringify(profileQuery.calls).includes("email"));
  });
});

test("route: blocked either way, or suspended, is not found", async () => {
  await withFind({ profiles: [LOKI_ROW], user_blocks: [{ blocker_id: LOKI }] }, async (get) => {
    assert.equal((await get("4F3A9C21")).status, 404);
  });

  await withFind({ profiles: [LOKI_ROW], user_suspensions: [{ ends_at: null }] }, async (get) => {
    assert.equal((await get("4F3A9C21")).status, 404);
  });
});

test("route: signed-in travellers only; bad IDs, no match and clashes are clear", async () => {
  await withFind({ profiles: [] }, async (get) => {
    assert.equal((await get("4F3A9C21", null)).status, 401);
    assert.equal((await get("4F3A9C21", "bad")).status, 401);
    assert.equal((await get("nope")).status, 400);
    assert.equal((await get("4F3A9C21")).status, 404);
  });

  await withFind({ profiles: [LOKI_ROW, { ...LOKI_ROW, id: "4f3a9c21-0000-4000-8000-000000000000" }] }, async (get) => {
    assert.equal((await get("4F3A9C21")).status, 409);
  });
});

test("route: more than 10 searches a minute are refused", async () => {
  await withFind({ profiles: [LOKI_ROW] }, async (get) => {
    for (let i = 0; i < 10; i++) assert.equal((await get("4F3A9C21")).status, 200);
    assert.equal((await get("4F3A9C21")).status, 429);
  });
});
