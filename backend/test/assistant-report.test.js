// node --test test/
//
// The assistant's daily email (assistant-report.js): what it says, and
// that only the database can send it.

const test = require("node:test");
const assert = require("node:assert/strict");

const { registerAssistantReport, _compose, _useClient, _useMailer } = require("../assistant-report.js");
const { _forgetSecret } = require("../auto-verify.js");

const NOW = new Date("2026-11-14T15:30:00Z");

function report(waiting = {}, done = {}) {
  return {
    done: { autoApproved: 0, autoRejected: 0, autoWaiting: 0, answered: [], ...done },
    waiting: {
      menWaiting: 0, womenWaiting: 0, otherWaiting: 0, ticketsOpen: 0, ticketsOverdue: 0, safetyOpen: 0,
      safetyNotes: 0, website: 0, feedback: 0, photoChecks: 0, problems: 0, ...waiting,
    },
    people: { newPeople: 4, newVerified: 2 },
    aiUse: [
      { label: "Laddu answers", rupees: 0.07, cap: 15, used: 10 },
      { label: "ticket checks", rupees: 0.1, cap: 5, used: 2 },
      { label: "women's face checks", rupees: 1, cap: 3, used: 1 },
    ],
  };
}

test("report: what was done and what waits, safety first", () => {
  const { subject, text } = _compose(report(
    { menWaiting: 2, safetyOpen: 1, ticketsOpen: 3, ticketsOverdue: 1 },
    { autoApproved: 3, autoRejected: 1, autoWaiting: 1, answered: ["How do I post a trip?"] },
  ), NOW);

  assert.equal(subject, "Batasari today: 5 done automatically, 6 waiting for you");
  assert.match(text, /Women's face checks: 3 approved, 1 rejected, 1 left for a person/);
  assert.match(text, /Support tickets answered: 1\n {4}· How do I post a trip\?/);
  assert.match(text, /- 2 men's face checks for you to approve/);
  assert.match(text, /- 3 support tickets open \(1 overdue\)/);
  assert.ok(text.indexOf("safety reports open") < text.indexOf("men's face checks for you"), "safety first");
  assert.match(text, /4 people joined, 2 got verified/);
  assert.match(text, /staff\.batasariapp\.com/);
  // 10 x 0.07 + 2 x 0.10 + 1 x 1 = Rs 1.90
  assert.match(text, /AI USED TODAY \(about Rs 1\.90 of Claude credit\)/);
  assert.match(text, /- 1 women's face checks \(limit 3 a day\)/);
});

test("report: nothing waiting says so", () => {
  const { subject, text } = _compose(report(), NOW);
  assert.equal(subject, "Batasari today: 0 done automatically, 0 waiting for you");
  assert.match(text, /Nothing - all clear\./);
});

test("report: a count that couldn't be read shows as ?, not as zero", () => {
  const { text } = _compose(report({ ticketsOpen: null }), NOW);
  assert.match(text, /- \? support tickets open/);
});

test("report: without the database's secret nothing is read or sent", async () => {
  _forgetSecret();
  const routes = {};
  registerAssistantReport({ post: (path, handler) => (routes[path] = handler) });

  let sent = false;
  _useMailer({ adminEmails: async () => ["a@example.invalid"], sendEmail: async () => { sent = true; return true; } });
  _useClient(() => ({ rpc: async () => ({ data: "s".repeat(64), error: null }), from() { throw new Error("read"); } }));

  let status = 200;
  const res = { status(c) { status = c; return this; }, json() { return this; } };
  await routes["/api/assistant/daily-report"]({ body: {}, get: () => "wrong-secret-wrong-secret-wrong-secret-xx" }, res);

  assert.equal(status, 403);
  assert.equal(sent, false);
  _forgetSecret();
});
