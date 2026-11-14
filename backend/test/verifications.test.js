// node --test test/
//
// Verification decisions (verifications.js) against a fake Supabase
// client: what is saved, and which photos are deleted.

const test = require("node:test");
const assert = require("node:assert/strict");

const { _deletePhotos, _saveDecision, _mayCheck } = require("../verifications.js");

const USER = "11111111-2222-4333-8444-555555555555";

function fakeStorage(files, log) {
  return {
    from(bucket) {
      assert.equal(bucket, "verifications");
      return {
        async list(prefix) {
          log.push(`list ${prefix}`);
          return { data: files, error: null };
        },
        async remove(paths) {
          log.push(`remove ${paths.join(",")}`);
          return { data: paths, error: null };
        },
      };
    },
  };
}

test("photos: every file in the traveller's folder goes, except a waiting request's", async () => {
  const log = [];
  const db = {
    storage: fakeStorage(
      [
        { id: "a", name: "1700000000000.jpg" },
        { id: "b", name: "1790000000000.jpg" },
        { id: null, name: "subfolder" },
      ],
      log
    ),
  };

  const n = await _deletePhotos(db, USER, new Set([`${USER}/1790000000000.jpg`]));

  assert.equal(n, 1);
  assert.deepEqual(log, [`list ${USER}`, `remove ${USER}/1700000000000.jpg`]);
});

test("photos: a folder name that isn't a user ID is never touched", async () => {
  const log = [];
  const db = { storage: fakeStorage([{ id: "a", name: "x.jpg" }], log) };

  assert.equal(await _deletePhotos(db, "../other", new Set()), 0);
  assert.equal(await _deletePhotos(db, "", new Set()), 0);
  assert.deepEqual(log, []);
});

function fakeTable(responses, log) {
  return {
    from(table) {
      assert.equal(table, "verification_requests");
      const q = {
        fields: null,
        filters: [],
        update(fields) { this.fields = fields; return this; },
        eq(col, val) { this.filters.push(`${col}=${val}`); return this; },
        async select() {
          log.push({ fields: this.fields, filters: this.filters });
          return responses.shift();
        },
      };
      return q;
    },
  };
}

test("decision: an approval drops the photo links too (deleted once decided), only if still waiting", async () => {
  const log = [];
  const db = fakeTable([{ data: [{ id: "r1" }], error: null }], log);
  const checklist = { face: true, same: true, live: true, gender: true, adult: true, by: "staff-1" };

  const request = { id: "r1", side_path: `${USER}/1-side.jpg` };
  const saved = await _saveDecision(db, request, "approved", "ignored for approvals", "staff-1", "woman", checklist);

  assert.equal(saved, true);
  assert.deepEqual(log, [{
    fields: { status: "approved", note: null, gender: "woman", reviewed_by: "staff-1", checklist, selfie_path: null, side_path: null },
    filters: ["id=r1", "status=pending"],
  }]);
});

test("decision: a rejection drops both photo links (the photos are deleted)", async () => {
  const log = [];
  const db = fakeTable([{ data: [{ id: "r1" }], error: null }], log);

  await _saveDecision(db, { id: "r1" }, "rejected", "Not a live face", "staff-1", "man", null);

  assert.deepEqual(log.map((l) => l.fields), [
    { status: "rejected", note: "Not a live face", reviewed_by: "staff-1", selfie_path: null, side_path: null },
  ]);
});

test("decision: before supabase v11 has run, it is saved without the new columns", async () => {
  const log = [];
  const db = fakeTable([
    { data: null, error: { code: "PGRST204", message: "Could not find the 'side_path' column" } },
    { data: [{ id: "r1" }], error: null },
  ], log);

  const saved = await _saveDecision(db, { id: "r1" }, "rejected", "The code isn't readable", "staff-1");

  assert.equal(saved, true);
  assert.deepEqual(log.map((l) => l.fields), [
    { status: "rejected", note: "The code isn't readable", reviewed_by: "staff-1", selfie_path: null, side_path: null },
    { status: "rejected", note: "The code isn't readable", reviewed_by: "staff-1" },
  ]);
});

test("decision: a request someone else already decided is not saved again", async () => {
  const db = fakeTable([{ data: [], error: null }], []);

  assert.equal(await _saveDecision(db, { id: "r1" }, "approved", "", "staff-1"), false);
});

test("decision: an approval saves the gender staff confirmed; a rejection never does", async () => {
  const log = [];
  const db = fakeTable([
    { data: [{ id: "r1" }], error: null },
    { data: [{ id: "r2" }], error: null },
  ], log);

  await _saveDecision(db, { id: "r1", side_path: `${USER}/1-side.jpg` }, "approved", "", "staff-1", "woman");
  await _saveDecision(db, { id: "r2" }, "rejected", "The code isn't readable", "staff-1", "man");

  assert.deepEqual(log.map((l) => l.fields), [
    { status: "approved", note: null, gender: "woman", reviewed_by: "staff-1", selfie_path: null, side_path: null },
    { status: "rejected", note: "The code isn't readable", reviewed_by: "staff-1", selfie_path: null, side_path: null },
  ]);
});

// Who may see a traveller's photos: profiles (the staff member's
// confirmed gender) and woman_checks_photos, faked.
function fakeGenderDb({ myGender = null, womanOnTeam = true }) {
  return {
    from(table) {
      assert.equal(table, "profiles");
      return {
        select() { return this; },
        eq() { return this; },
        maybeSingle: async () => ({ data: { verified_gender: myGender } }),
      };
    },
    rpc: async (name) => {
      assert.equal(name, "woman_checks_photos");
      return { data: womanOnTeam, error: null };
    },
  };
}

test("photos: women's only for women; the admin only while no woman can check", async () => {
  const verifier = { id: "s1", role: "verifier" };
  const admin = { id: "s2", role: "admin" };

  assert.equal(await _mayCheck(fakeGenderDb({ myGender: "man" }), verifier, "man"), true);
  assert.equal(await _mayCheck(fakeGenderDb({ myGender: "man" }), verifier, "unspecified"), true);
  assert.equal(await _mayCheck(fakeGenderDb({ myGender: "man" }), verifier, "woman"), false);
  assert.equal(await _mayCheck(fakeGenderDb({ myGender: "woman" }), verifier, "woman"), true);
  assert.equal(await _mayCheck(fakeGenderDb({ myGender: "man", womanOnTeam: true }), admin, "woman"), false);
  assert.equal(await _mayCheck(fakeGenderDb({ myGender: "man", womanOnTeam: false }), admin, "woman"), true);
  // A gender chosen at sign-up isn't enough: it must be confirmed.
  assert.equal(await _mayCheck(fakeGenderDb({ myGender: null }), verifier, "woman"), false);
});
