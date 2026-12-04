// Rider help pushes (supabase/rider_help.sql, Lokesh's notebook, 4 Dec
// 2026). The database writes what each person is told in
// rider_help_news - "A rider near you needs petrol", "Ravi is coming to
// help" - and calls here with its secret; this sends each to that
// person's phones through Firebase (push.js).
//
// The database decides who is told what; this only delivers. It takes
// what's waiting in one claim (two calls at once never send one twice),
// marks what went, and forgets phones Firebase says are gone. A push
// that fails for now is tried again by the next minute's tick, three
// times at most. Nothing about a push is logged but counts.

const { serviceClient, serverError } = require("./alerts.js");
const push = require("./push.js");

// Pushes sent at once: a handful is the usual, so this rarely matters.
const AT_ONCE = 10;
// Phones per person: the database keeps five at most.
const PHONES = 5;

let clientFor = serviceClient;

/// One person's news to their phones: true when it's done with (went
/// to a phone, or there's no phone to send it to), false to try again.
async function deliver(item, gone) {
  const phones = (item.tokens || []).slice(0, PHONES);
  if (!phones.length) return true;

  const results = await Promise.all(phones.map((phone) => push.send(phone, {
    title: item.title,
    body: item.body,
    tag: item.request_id,
    quiet: item.quiet === true,
    private: item.kind === "message",
    data: {
      type: "rider_help",
      request: item.request_id,
      role: item.role,
      kind: item.kind,
      news: item.id,
    },
  })));

  results.forEach((result, i) => {
    if (result === "gone") gone.push(phones[i]);
  });

  // Done once a phone has it, or none of the phones is there any more.
  return results.includes("sent") || results.every((r) => r === "gone");
}

/// Sends everything waiting. Returns counts only.
async function sendWaiting(db) {
  const { data, error } = await db.rpc("rider_help_claim_news", { p_limit: 200 });
  if (error) throw new Error(`claim: ${error.message}`);

  const items = Array.isArray(data) ? data : [];
  if (!items.length) return { waiting: 0, delivered: 0, retry: 0, gone: 0, push: push.enabled() };

  const done = [];
  const gone = [];
  let retry = 0;

  if (!push.enabled()) {
    // No Firebase yet: nothing to send. Marked so the database stops
    // asking; phones that are riding read it themselves.
    done.push(...items.map((item) => item.id));
  } else {
    for (let i = 0; i < items.length; i += AT_ONCE) {
      const batch = items.slice(i, i + AT_ONCE);
      const outcomes = await Promise.all(batch.map((item) => deliver(item, gone)));

      outcomes.forEach((ok, j) => {
        if (ok) done.push(batch[j].id);
        else retry++;
      });
    }
  }

  if (done.length) {
    const marked = await db.rpc("rider_help_news_sent", { p_ids: done });
    if (marked.error) throw new Error(`mark sent: ${marked.error.message}`);
  }

  if (gone.length) {
    const forgot = await db.rpc("forget_push_tokens", { p_tokens: [...new Set(gone)] });
    if (forgot.error) console.error("rider-help: couldn't forget gone phones");
  }

  return { waiting: items.length, delivered: done.length, retry, gone: gone.length, push: push.enabled() };
}

function registerRiderHelp(app) {
  app.post("/api/rider-help/send", async (req, res) => {
    // Required here: auto-verify.js loads verifications.js.
    const { fromDatabase } = require("./auto-verify.js");

    const db = clientFor();
    if (!db) return res.status(500).json({ success: false, message: "Server not configured." });

    if (!(await fromDatabase(req, db))) {
      return res.status(403).json({ success: false, message: "Not allowed." });
    }

    try {
      return res.json({ success: true, ...(await sendWaiting(db)) });
    } catch (error) {
      return serverError(res, "rider-help-send", error);
    }
  });
}

module.exports = {
  registerRiderHelp,
  _sendWaiting: sendWaiting,
  _useClient: (factory) => {
    clientFor = factory;
  },
};
