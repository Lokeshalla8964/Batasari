// node --test test/
//
// The verification routes (verifications.js) with a fake Supabase
// client: who gets photo links, that every look is logged first, and
// that an approval needs the whole checklist.

const test = require("node:test");
const assert = require("node:assert/strict");

const { registerVerifications, _useClient, CHECKLIST } = require("../verifications.js");

const WOMAN = "11111111-2222-4333-8444-555555555555";
const REQUEST = "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee";

function token() {
  const payload = Buffer.from(JSON.stringify({ sub: "staff-1", aal: "aal2" })).toString("base64url");
  return `x.${payload}.y`;
}

/// A staff member (role, confirmed gender), one waiting request from a
/// woman, and a record of what happened.
function fakeDb({ role = "verifier", myGender = "woman", logWorks = true, womanOnTeam = true, oldApp = false } = {}) {
  const calls = [];

  const table = (name) => {
    const q = {
      name,
      filters: [],
      fields: null,
      select() { return this; },
      eq(col, val) { this.filters.push([col, val]); return this; },
      in() { return this; },
      update(fields) { this.fields = fields; calls.push(["update", name, fields]); return this; },
      async maybeSingle() {
        if (name === "user_roles") return { data: { role } };
        if (name === "profiles") return { data: { verified_gender: myGender } };
        if (name === "verification_requests") {
          return {
            data: {
              id: REQUEST, user_id: WOMAN, status: "pending", gender: "woman",
              selfie_path: `${WOMAN}/1-front.jpg`, side_path: oldApp ? null : `${WOMAN}/1-side.jpg`,
            },
            error: null,
          };
        }
        return { data: null };
      },
      then(resolve) {
        // An awaited update/select chain.
        resolve({ data: name === "verification_requests" ? [{ id: REQUEST, selfie_path: null, side_path: null }] : [], error: null });
      },
    };
    return q;
  };

  return {
    calls,
    auth: { getUser: async () => ({ data: { user: { id: "staff-1", email: "s@example.invalid" } }, error: null }) },
    from: table,
    rpc: async (name, args) => {
      calls.push(["rpc", name, args]);
      if (name === "staff_signed") return { data: true, error: null };
      if (name === "woman_checks_photos") return { data: womanOnTeam, error: null };
      if (name === "log_staff") return logWorks ? { data: null, error: null } : { data: null, error: { message: "down" } };
      return { data: null, error: null };
    },
    storage: {
      from: () => ({
        createSignedUrls: async (paths, seconds) => {
          calls.push(["sign", paths, seconds]);
          return { data: paths.map((p) => ({ path: p, signedUrl: `https://signed.example/${p}` })), error: null };
        },
        list: async (prefix) => {
          calls.push(["list", prefix]);
          return { data: [{ id: "f1", name: "1-front.jpg" }, { id: "f2", name: "1-side.jpg" }], error: null };
        },
        remove: async (paths) => {
          calls.push(["remove", paths]);
          return { data: paths, error: null };
        },
      }),
    },
  };
}

function routes() {
  const r = {};
  registerVerifications({ post: (path, handler) => (r[path] = handler) });
  return r;
}

async function call(path, body, db) {
  _useClient(() => db);
  let status = 200;
  let json;
  const res = {
    status(code) { status = code; return this; },
    json(b) { json = b; return this; },
  };
  await routes()[path]({ body: { accessToken: token(), ...body } }, res);
  return { status, json };
}

test("photos: a woman verifier gets two-minute links, after the look is logged", async () => {
  const db = fakeDb({ myGender: "woman" });
  const { status, json } = await call("/api/staff/verification-photos", { requestId: REQUEST }, db);

  assert.equal(status, 200);
  assert.match(json.front, /1-front\.jpg$/);
  assert.match(json.side, /1-side\.jpg$/);
  const order = db.calls.map((c) => (c[0] === "rpc" ? c[1] : c[0]));
  assert.ok(order.indexOf("log_staff") < order.indexOf("sign"), "logged before the links");
  assert.equal(db.calls.find((c) => c[0] === "sign")[2], 120);
});

test("photos: a man never gets a woman's photos, and nothing is logged", async () => {
  const db = fakeDb({ myGender: "man" });
  const { status } = await call("/api/staff/verification-photos", { requestId: REQUEST }, db);

  assert.equal(status, 403);
  assert.equal(db.calls.some((c) => c[0] === "sign"), false);
});

test("photos: the admin gets them only while no woman on the team can check", async () => {
  const blocked = await call("/api/staff/verification-photos", { requestId: REQUEST },
    fakeDb({ role: "admin", myGender: "man", womanOnTeam: true }));
  const allowed = await call("/api/staff/verification-photos", { requestId: REQUEST },
    fakeDb({ role: "admin", myGender: "man", womanOnTeam: false }));

  assert.equal(blocked.status, 403);
  assert.equal(allowed.status, 200);
});

test("photos: if the look can't be logged, no photos", async () => {
  const db = fakeDb({ logWorks: false });
  const { status } = await call("/api/staff/verification-photos", { requestId: REQUEST }, db);

  assert.equal(status, 503);
  assert.equal(db.calls.some((c) => c[0] === "sign"), false);
});

test("photos: other jobs on the team can't ask", async () => {
  const { status } = await call("/api/staff/verification-photos", { requestId: REQUEST }, fakeDb({ role: "support" }));
  assert.equal(status, 403);
});

test("decision: an approval needs every check ticked", async () => {
  const some = { face: true, same: true, live: true };
  const { status, json } = await call("/api/staff/verification-decision",
    { requestId: REQUEST, status: "approved", gender: "woman", checklist: some }, fakeDb());

  assert.equal(status, 400);
  assert.match(json.message, /Tick every check/);
});

test("decision: an approval saves the checklist and deletes the photos (14 Nov 2026)", async () => {
  const db = fakeDb();
  const all = Object.fromEntries(CHECKLIST.map((k) => [k, true]));
  const { status } = await call("/api/staff/verification-decision",
    { requestId: REQUEST, status: "approved", gender: "woman", checklist: all }, db);

  assert.equal(status, 200);
  const update = db.calls.find((c) => c[0] === "update" && c[1] === "verification_requests")[2];
  assert.equal(update.status, "approved");
  assert.equal(update.checklist.by, "staff-1");
  assert.ok(CHECKLIST.every((k) => update.checklist[k] === true));
  assert.equal(update.selfie_path, null);
  assert.equal(update.side_path, null);
  assert.ok(db.calls.some((c) => c[0] === "remove"), "photos deleted once decided");
});

test("decision: the older app's single selfie is still deleted after approval, as it promised", async () => {
  const db = fakeDb({ oldApp: true });
  const all = Object.fromEntries(CHECKLIST.map((k) => [k, true]));
  const { status } = await call("/api/staff/verification-decision",
    { requestId: REQUEST, status: "approved", gender: "woman", checklist: all }, db);

  assert.equal(status, 200);
  const update = db.calls.find((c) => c[0] === "update" && c[1] === "verification_requests")[2];
  assert.equal(update.selfie_path, null);
  assert.ok(db.calls.some((c) => c[0] === "remove"));
});

test("decision: a rejection deletes the photos", async () => {
  const db = fakeDb();
  const { status } = await call("/api/staff/verification-decision",
    { requestId: REQUEST, status: "rejected", note: "Not a live face" }, db);

  assert.equal(status, 200);
  assert.ok(db.calls.some((c) => c[0] === "remove"));
});
