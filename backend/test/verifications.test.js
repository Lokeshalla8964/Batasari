// node --test test/
//
// Verification decisions (verifications.js) against a fake Supabase
// client: what is saved, and which photos are deleted.

const test = require("node:test");
const assert = require("node:assert/strict");

const { _deletePhotos, _saveDecision, _neededPhotos, _reportedPerson } = require("../verifications.js");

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

test("decision: an approval keeps its photo and records who decided, only if still waiting", async () => {
  const log = [];
  const db = fakeTable([{ data: [{ id: "r1" }], error: null }], log);

  const saved = await _saveDecision(db, { id: "r1" }, "approved", "ignored for approvals", "staff-1");

  assert.equal(saved, true);
  assert.deepEqual(log, [{
    fields: { status: "approved", note: null, reviewed_by: "staff-1" },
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

test("needed photos: a waiting request's, and each traveller's latest approved one", async () => {
  const rows = [
    { user_id: "u1", selfie_path: "u1/old.jpg", status: "approved", reviewed_at: "2026-09-01T00:00:00Z" },
    { user_id: "u1", selfie_path: "u1/new.jpg", status: "approved", reviewed_at: "2026-10-01T00:00:00Z" },
    { user_id: "u2", selfie_path: "u2/wait.jpg", status: "pending", reviewed_at: null },
    { user_id: "u3", selfie_path: null, status: "approved", reviewed_at: "2026-10-01T00:00:00Z" },
  ];
  const db = {
    from() {
      return {
        select() { return this; },
        in(col, vals) { assert.deepEqual(vals, ["pending", "approved"]); return this; },
        eq() { return this; },
        then(resolve) { resolve({ data: rows, error: null }); },
      };
    },
  };

  assert.deepEqual([...(await _neededPhotos(db))].sort(), ["u1/new.jpg", "u2/wait.jpg"]);
});

test("a report names the person it is about", () => {
  const id = "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee";

  assert.equal(_reportedPerson(`Reported person: Ravi K (${id})\nWhere: squad Goa (x)`), id);
  assert.equal(_reportedPerson(`Post id: p\nPosted by: Sita (${id})`), id);
  assert.equal(_reportedPerson("I can't log in"), null);
});
