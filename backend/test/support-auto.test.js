// node --test test/
//
// The ticket assistant (support-auto.js) against a fake Supabase client
// and a fake model: what it answers, what it leaves for a person, and
// that money, safety and scams never reach the model.

const test = require("node:test");
const assert = require("node:assert/strict");

const { _autoResolve, _tripwires, ANSWERABLE } = require("../support-auto.js");

function ticket(id, subject, body, category = "Other") {
  return { id, subject, body, category, priority: "normal", user_id: `user-${id}` };
}

/// Tickets, which of them already have messages, and whether the daily
/// total is used up; every call recorded.
function fakeAdmin({ tickets = [], withMessages = [], capReached = false } = {}) {
  const calls = [];

  const from = (table) => {
    const q = {
      table,
      filters: [],
      select() { return this; },
      eq(c, v) { this.filters.push(["eq", c, v]); return this; },
      neq(c, v) { this.filters.push(["neq", c, v]); return this; },
      in(c, v) { this.filters.push(["in", c, v]); return this; },
      order() { return this; },
      limit() { return this; },
      async insert(row) { calls.push(["insert", table, row]); return { error: null }; },
      update(fields) { calls.push(["update", table, fields]); return this; },
      then(resolve) {
        if (table === "support_tickets" && !calls.some((c) => c[0] === "list")) {
          calls.push(["list", this.filters]);
          resolve({ data: tickets, error: null });
        } else if (table === "ticket_messages") {
          const id = this.filters.find((f) => f[1] === "ticket_id")?.[2];
          resolve({ data: withMessages.includes(id) ? [{ id: "m1" }] : [], error: null });
        } else {
          resolve({ data: null, error: null });
        }
      },
    };
    return q;
  };

  return {
    calls,
    from,
    rpc: async (name, args) => {
      calls.push(["rpc", name, args]);
      if (name === "rate_limit_hit") return { data: !capReached, error: null };
      return { data: null, error: null };
    },
  };
}

const confident = (reply) => async () => ({ can_resolve: true, confidence: "high", reply, reason: "general how-to question" });

test("tickets: only Other and Trips & squads are ever looked at", async () => {
  const db = fakeAdmin();
  await _autoResolve(db, async () => { throw new Error("not called"); });

  const list = db.calls.find((c) => c[0] === "list")[1];
  assert.deepEqual(list.find((f) => f[0] === "in"), ["in", "category", ANSWERABLE]);
  assert.deepEqual(ANSWERABLE, ["Other", "Trips & squads"]);
  assert.ok(list.some((f) => f[0] === "neq" && f[2] === "urgent"));
});

test("tickets: money, safety, scams and asking for a person never reach the model", () => {
  for (const text of [
    "I was charged twice", "refund please", "he asked for an OTP", "someone sent me a link http://x",
    "fake profile asking for advance", "I feel unsafe", "let me talk to someone", "pay Rs 500 to join",
    "message me on whatsapp", "₹200 deducted",
  ]) {
    assert.ok(_tripwires.test(text), text);
  }
  for (const text of ["How do I post a trip?", "What is a squad?", "How do I get verified?"]) {
    assert.equal(_tripwires.test(text), false, text);
  }
});

test("tickets: a simple question is answered, marked as automatic, resolved and noted", async () => {
  const db = fakeAdmin({ tickets: [ticket("t1", "How do I post a trip?", "Where is the button")] });
  const { resolved } = await _autoResolve(db, confident("Open Batasari, tap Create, then Post a trip and add the place and dates."));

  assert.equal(resolved.length, 1);
  const inserts = db.calls.filter((c) => c[0] === "insert" && c[1] === "ticket_messages").map((c) => c[2]);
  const reply = inserts.find((m) => !m.internal);
  assert.equal(reply.author_id, null);
  assert.equal(reply.from_staff, true);
  assert.match(reply.body, /This was answered automatically/);
  assert.ok(inserts.some((m) => m.internal && /Answered automatically/.test(m.body)));
  assert.deepEqual(db.calls.find((c) => c[0] === "update")[2].status, "resolved");
  assert.ok(db.calls.some((c) => c[0] === "rpc" && c[1] === "log_staff" && c[2].p_action === "assistant answered a ticket"));
});

test("tickets: a scam mention is left for a person with a note, and the model is never asked", async () => {
  const db = fakeAdmin({ tickets: [ticket("t1", "Help", "A traveller asked me to pay an advance on UPI")] });
  let asked = false;
  const { resolved, skipped } = await _autoResolve(db, async () => { asked = true; });

  assert.equal(asked, false);
  assert.equal(resolved.length, 0);
  assert.equal(skipped.length, 1);
  const note = db.calls.find((c) => c[0] === "insert")[2];
  assert.equal(note.internal, true);
  assert.match(note.body, /left this for a person/);
});

test("tickets: not sure - a note for staff, no reply, and it's never asked about again", async () => {
  const db = fakeAdmin({ tickets: [ticket("t1", "Trip question", "Can I change my trip date after people joined?")] });
  await _autoResolve(db, async () => ({ can_resolve: false, confidence: "medium", reply: "", reason: "needs the trip's details" }));

  const inserts = db.calls.filter((c) => c[0] === "insert").map((c) => c[2]);
  assert.equal(inserts.length, 1);
  assert.equal(inserts[0].internal, true);
  assert.match(inserts[0].body, /needs the trip's details/);
  assert.equal(db.calls.some((c) => c[0] === "update"), false);
});

test("tickets: someone already wrote on it - not touched", async () => {
  const db = fakeAdmin({ tickets: [ticket("t1", "How do I post a trip?", "")], withMessages: ["t1"] });
  let asked = false;
  await _autoResolve(db, async () => { asked = true; });

  assert.equal(asked, false);
  assert.equal(db.calls.some((c) => c[0] === "insert"), false);
});

test("tickets: the day's total is used up - nothing is asked, everything waits", async () => {
  const db = fakeAdmin({ tickets: [ticket("t1", "How do I post a trip?", "")], capReached: true });
  let asked = false;
  const { skipped } = await _autoResolve(db, async () => { asked = true; });

  assert.equal(asked, false);
  assert.equal(skipped[0].why, "daily limit reached");
  assert.equal(db.calls.some((c) => c[0] === "insert"), false);
});

test("tickets: no credit - left without a note, so a later run tries again", async () => {
  const db = fakeAdmin({ tickets: [ticket("t1", "How do I post a trip?", "")] });
  const { skipped } = await _autoResolve(db, async () => { throw new Error("Your credit balance is too low"); });

  assert.equal(skipped[0].why, "assistant unavailable");
  assert.equal(db.calls.some((c) => c[0] === "insert"), false);
});
