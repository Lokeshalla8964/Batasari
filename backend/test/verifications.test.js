// node --test test/
//
// Verification decisions (verifications.js) against a fake Supabase
// client: what is saved, and which photos are deleted.

const test = require("node:test");
const assert = require("node:assert/strict");

const { _deletePhotos, _saveDecision } = require("../verifications.js");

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

test("decision: saved with who decided and the photo link cleared, only if still waiting", async () => {
  const log = [];
  const db = fakeTable([{ data: [{ id: "r1" }], error: null }], log);

  const saved = await _saveDecision(db, { id: "r1" }, "approved", "ignored for approvals", "staff-1");

  assert.equal(saved, true);
  assert.deepEqual(log, [{
    fields: { status: "approved", note: null, reviewed_by: "staff-1", selfie_path: null },
    filters: ["id=r1", "status=pending"],
  }]);
});

test("decision: before v4_security.sql has run, it is saved without the new columns", async () => {
  const log = [];
  const db = fakeTable([
    { data: null, error: { code: "PGRST204", message: "Could not find the 'reviewed_by' column" } },
    { data: [{ id: "r1" }], error: null },
  ], log);

  const saved = await _saveDecision(db, { id: "r1" }, "rejected", "The code isn't readable", "staff-1");

  assert.equal(saved, true);
  assert.deepEqual(log.map((l) => l.fields), [
    { status: "rejected", note: "The code isn't readable", reviewed_by: "staff-1", selfie_path: null },
    { status: "rejected", note: "The code isn't readable" },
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

  await _saveDecision(db, { id: "r1" }, "approved", "", "staff-1", "woman");
  await _saveDecision(db, { id: "r2" }, "rejected", "The code isn't readable", "staff-1", "man");

  assert.deepEqual(log.map((l) => l.fields), [
    { status: "approved", note: null, gender: "woman", reviewed_by: "staff-1", selfie_path: null },
    { status: "rejected", note: "The code isn't readable", reviewed_by: "staff-1", selfie_path: null },
  ]);
});
