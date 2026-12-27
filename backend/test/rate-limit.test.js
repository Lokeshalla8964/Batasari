// Shared limits: the usual one lets a request through when the database
// can't count it; the strict one, for RailRadar's small free allowance,
// doesn't (security review 27 Dec 2026).
const test = require("node:test");
const assert = require("node:assert/strict");

const { overSharedLimit, underSharedLimit, sharedHits } = require("../rate-limit");

/// A stand-in database whose rate_limit_hit answers [data] or [error].
function db({ data = null, error = null, throws = false, hits = null } = {}) {
  const calls = [];
  return {
    calls,
    rpc: async (name, args) => {
      calls.push({ name, args });
      if (throws) throw new Error("network down");
      return { data, error };
    },
    from: () => {
      const q = {
        select: () => q,
        eq: () => q,
        delete: () => q,
        lt: () => Promise.resolve({ error: null }),
        maybeSingle: async () => (throws ? Promise.reject(new Error("network down")) : { data: hits === null ? null : { hits }, error }),
      };
      return q;
    },
  };
}

test("within the limit, over it", async () => {
  const within = db({ data: true });
  assert.equal(await overSharedLimit(within, "b", 3, 60), false);
  assert.equal(await underSharedLimit(within, "b", 3, 60), true);
  assert.deepEqual(within.calls[0], { name: "rate_limit_hit", args: { p_bucket: "b", p_limit: 3, p_window_seconds: 60 } });

  const over = db({ data: false });
  assert.equal(await overSharedLimit(over, "b", 3, 60), true);
  assert.equal(await underSharedLimit(over, "b", 3, 60), false);
});

test("the database can't count: the usual limit lets it through, the strict one doesn't", async (t) => {
  t.mock.method(console, "error", () => {});

  for (const broken of [db({ error: { message: "function missing" } }), db({ throws: true }), db({ data: null })]) {
    assert.equal(await overSharedLimit(broken, "b", 3, 60), false);
    assert.equal(await underSharedLimit(broken, "b", 3, 60), false);
  }
});

test("no database at all, as on a laptop: nothing to count against", async () => {
  assert.equal(await overSharedLimit(null, "b", 3, 60), false);
  assert.equal(await underSharedLimit(null, "b", 3, 60), true);
});

test("hits so far in this window, without counting one", async (t) => {
  t.mock.method(console, "error", () => {});

  const counted = db({ hits: 2 });
  assert.equal(await sharedHits(counted, "live-checks:u1", 86400), 2);
  assert.equal(counted.calls.length, 0, "reading doesn't count a hit");

  assert.equal(await sharedHits(db({ hits: null }), "b", 86400), 0);
  assert.equal(await sharedHits(db({ throws: true }), "b", 86400), 0);
  assert.equal(await sharedHits(null, "b", 86400), 0);
});
