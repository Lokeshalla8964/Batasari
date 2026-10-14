// node --test test/
//
// Security audit fixes: the shared rate limit (rate-limit.js) and the
// staff check (alerts.js verifyStaff), against fake Supabase clients.

const test = require("node:test");
const assert = require("node:assert/strict");

const { overSharedLimit } = require("../rate-limit.js");
const { verifyStaff, staffCan } = require("../alerts.js");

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

function fakeStaffDb({ role, signed = true }) {
  return {
    rpc: async (name, args) => {
      assert.equal(name, "staff_signed");
      assert.equal(args.p_user, "staff-1");
      return { data: signed, error: null };
    },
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
  const staff = await verifyStaff(fakeStaffDb({ role: "support" }), token("aal2"));

  assert.deepEqual(staff, { id: "staff-1", email: "s@example.com", role: "support" });
});

test("staff check: nothing until the staff agreement is signed", async () => {
  assert.equal(await verifyStaff(fakeStaffDb({ role: "admin", signed: false }), token("aal2")), null);
});

test("staff check: only the jobs that are theirs (fixed work)", async () => {
  const db = (role) => fakeStaffDb({ role });

  assert.ok(await verifyStaff(db("support"), token("aal2"), "tickets"));
  assert.equal(await verifyStaff(db("support"), token("aal2"), "verify"), null);
  assert.ok(await verifyStaff(db("verifier"), token("aal2"), "verify"));
  assert.equal(await verifyStaff(db("verifier"), token("aal2"), "users"), null);
  assert.ok(await verifyStaff(db("safety"), token("aal2"), "moderation"));
  assert.equal(await verifyStaff(db("safety"), token("aal2"), "tickets"), null);
  assert.ok(await verifyStaff(db("admin"), token("aal2"), "verify"));

  // The same list as the database's staff_can().
  assert.equal(staffCan("support", "partners"), true);
  assert.equal(staffCan("safety", "customers"), true);
  assert.equal(staffCan("verifier", "customers"), false);
  assert.equal(staffCan("nobody", "tickets"), false);
});

test("staff check: without two-step, a staff member is not staff", async () => {
  assert.equal(await verifyStaff(fakeStaffDb({ role: "admin" }), token("aal1")), null);
  assert.equal(await verifyStaff(fakeStaffDb({ role: "admin" }), token(undefined)), null);
});

test("staff check: two-step without a staff role is not staff", async () => {
  assert.equal(await verifyStaff(fakeStaffDb({ role: null }), token("aal2")), null);
});
