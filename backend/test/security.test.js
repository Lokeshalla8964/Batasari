// node --test test/
//
// Security audit fixes: the shared rate limit (rate-limit.js) and the
// staff check (alerts.js verifyStaff), against fake Supabase clients.

const test = require("node:test");
const assert = require("node:assert/strict");

const { overSharedLimit } = require("../rate-limit.js");
const { verifyStaff } = require("../alerts.js");

function fakeRpc(answer) {
  const calls = [];
  return {
    calls,
    rpc: async (name, args) => {
      calls.push({ name, args });
      return answer;
    },
  };
}

test("shared limit: within the limit lets the request through", async () => {
  const db = fakeRpc({ data: true, error: null });

  assert.equal(await overSharedLimit(db, "contact:ip:1.2.3.4", 5, 600), false);
  assert.deepEqual(db.calls, [{
    name: "rate_limit_hit",
    args: { p_bucket: "contact:ip:1.2.3.4", p_limit: 5, p_window_seconds: 600 },
  }]);
});

test("shared limit: over the limit across every server copy is refused", async () => {
  const db = fakeRpc({ data: false, error: null });

  assert.equal(await overSharedLimit(db, "support-ai:all", 1000, 86400), true);
});

test("shared limit: a database problem never refuses a request", async () => {
  assert.equal(await overSharedLimit(fakeRpc({ data: null, error: { message: "down" } }), "x", 1, 60), false);
  assert.equal(await overSharedLimit({ rpc: async () => { throw new Error("offline"); } }, "x", 1, 60), false);
  assert.equal(await overSharedLimit(null, "x", 1, 60), false);
});

// A token whose payload carries the given aal. verifyStaff trusts the
// claim only after getUser (faked here) has accepted the token.
function token(aal) {
  const payload = Buffer.from(JSON.stringify({ sub: "staff-1", aal })).toString("base64url");
  return `x.${payload}.y`;
}

function fakeStaffDb({ role }) {
  return {
    auth: {
      getUser: async () => ({ data: { user: { id: "staff-1", email: "s@example.com" } }, error: null }),
    },
    from(table) {
      assert.equal(table, "user_roles");
      return {
        select() { return this; },
        eq() { return this; },
        maybeSingle: async () => ({ data: role ? { role } : null }),
      };
    },
  };
}

test("staff check: a staff member signed in with their authenticator is staff", async () => {
  const staff = await verifyStaff(fakeStaffDb({ role: "agent" }), token("aal2"));

  assert.deepEqual(staff, { id: "staff-1", email: "s@example.com", role: "agent" });
});

test("staff check: without two-step, a staff member is not staff", async () => {
  assert.equal(await verifyStaff(fakeStaffDb({ role: "admin" }), token("aal1")), null);
  assert.equal(await verifyStaff(fakeStaffDb({ role: "admin" }), token(undefined)), null);
});

test("staff check: two-step without a staff role is not staff", async () => {
  assert.equal(await verifyStaff(fakeStaffDb({ role: null }), token("aal2")), null);
});
