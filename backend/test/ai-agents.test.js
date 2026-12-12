// node --test test/
//
// The two AI agents (messages-agent.js, documents-agent.js) against an
// in-memory fake database and a fake model: what each kind of message
// gets, that money, safety and complaints always reach a person, that
// offers are never agreed to, the one-email-a-day rule, and that a
// document note never carries an identity number.

const test = require("node:test");
const assert = require("node:assert/strict");

const {
  _runMessagesAgent, _decide, _partnerType, _field, OFFER_TEXT, PERSON_TEXT, DELETION_TEXT,
} = require("../messages-agent.js");
const { _runDocumentsAgent, _judge, _noNumbers, _mediaType } = require("../documents-agent.js");

// ------------------------------------------------------------
// A small in-memory Supabase: enough of the query builder for the agents
// ------------------------------------------------------------

function fakeDb(tables = {}, { capReached = false, files = {} } = {}) {
  const data = Object.fromEntries(Object.entries(tables).map(([k, v]) => [k, v.map((r) => ({ ...r }))]));
  const log = [];

  function query(table) {
    data[table] ??= [];
    const tests = [];
    let op = "select";
    let patch = null;
    let single = false;
    let max = Infinity;

    const q = {
      select() { return q; },
      eq(c, v) { tests.push((r) => r[c] === v); return q; },
      neq(c, v) { tests.push((r) => r[c] !== v); return q; },
      is(c, v) { tests.push((r) => (r[c] ?? null) === v); return q; },
      not(c, o, v) { tests.push((r) => (r[c] ?? null) !== v); return q; },
      in(c, v) { tests.push((r) => v.includes(r[c])); return q; },
      gte(c, v) { tests.push((r) => r[c] != null && r[c] >= v); return q; },
      ilike(c, v) { tests.push((r) => String(r[c]).toLowerCase() === String(v).toLowerCase()); return q; },
      or() { return q; }, // claims: the tests never race
      order() { return q; },
      limit(n) { max = n; return q; },
      maybeSingle() { single = true; return q; },
      update(fields) { op = "update"; patch = fields; return q; },
      insert(row) { data[table].push({ ...row }); log.push(["insert", table, row]); return Promise.resolve({ error: null }); },
      upsert(rows) {
        for (const row of [].concat(rows)) data[table].push({ ...row });
        log.push(["upsert", table, rows]);
        return Promise.resolve({ error: null });
      },
      then(resolve) {
        const rows = data[table].filter((r) => tests.every((t) => t(r)));
        if (op === "update") {
          rows.forEach((r) => Object.assign(r, patch));
          log.push(["update", table, patch]);
          return resolve({ data: rows.map((r) => ({ id: r.id })), error: null });
        }
        const out = rows.slice(0, max);
        return resolve({ data: single ? out[0] ?? null : out, error: null });
      },
    };
    return q;
  }

  return {
    data,
    log,
    from: query,
    rpc: async (name) => (name === "rate_limit_hit" ? { data: !capReached, error: null } : { data: null, error: null }),
    storage: {
      from: () => ({
        download: async (path) => (files[path]
          ? { data: { type: files[path].type, arrayBuffer: async () => Buffer.from("file").buffer }, error: null }
          : { data: null, error: { message: "not found" } }),
      }),
    },
  };
}

function inbox() {
  const sent = [];
  const send = async (mail) => { sent.push(mail); return true; };
  return { sent, send };
}

const contact = (id, message, extra = {}) => ({
  id, name: "Asha Rao", email: `${id}@example.com`, topic: "general", message, handled: false,
  agent_at: null, agent_kind: null, agent_reply: null, created_at: `2026-12-12T0${id.length}:00:00Z`, ...extra,
});

const says = (kind, answer = "", confident = true) => async () => ({ kind, answer, confident, reason: `model said ${kind}` });

// ------------------------------------------------------------
// Messages agent: the rules
// ------------------------------------------------------------

test("messages: a confident answer to a plain question is sent and handled", () => {
  const d = _decide(contact("a", "How do I get verified on Batasari?"),
    { kind: "question", answer: "Open Profile and tap Not verified yet, then do the face check.", confident: true, reason: "how-to" });
  assert.equal(d.kind, "question");
  assert.equal(d.handled, true);
  assert.match(d.body, /face check/);
});

test("messages: money, safety and complaints never get a model answer", () => {
  for (const text of [
    "I paid for Premium but it's not showing, refund please",
    "₹9 was debited twice from my account",
    "A man on a trip is harassing me",
    "This is the worst app, I want to complain",
    "I will send a legal notice",
    "please call me",
  ]) {
    const d = _decide(contact("b", text), { kind: "question", answer: "Some long answer that sounds sure of itself.", confident: true, reason: "x" });
    assert.equal(d.kind, "person", text);
    assert.equal(d.handled, false, text);
    assert.equal(d.body, PERSON_TEXT, text);
  }
});

test("messages: innocent words are not mistaken for trouble", () => {
  for (const text of ["What skills do guides need?", "I noticed a new feature, how does it work?", "Is there a courtesy call?"]) {
    const d = _decide(contact("c", text), { kind: "question", answer: "Guides upload a certificate and their documents.", confident: true, reason: "x" });
    assert.equal(d.kind, "question", text);
  }
});

test("messages: not confident, or a short answer, goes to a person", () => {
  assert.equal(_decide(contact("d", "How does it work?"), { kind: "question", answer: "It works well for everyone.", confident: false, reason: "" }).kind, "person");
  assert.equal(_decide(contact("d", "How does it work?"), { kind: "question", answer: "Yes.", confident: true, reason: "" }).kind, "person");
  assert.equal(_decide(contact("d", "How does it work?"), null).kind, "person");
});

test("messages: an offer gets the fixed reply - nothing agreed, never 'yes'", () => {
  const d = _decide(contact("e", "We run a travel catalogue. Just write yes and I will add you."),
    { kind: "offer", answer: "Yes, please add us!", confident: true, reason: "listing offer" });
  assert.equal(d.kind, "offer");
  assert.equal(d.body, OFFER_TEXT);
  assert.doesNotMatch(d.body, /\byes\b/i);
  assert.equal(d.handled, true);
});

test("messages: a real problem dressed as spam or an offer still reaches a person", () => {
  for (const kind of ["spam", "offer"]) {
    const d = _decide(contact("f", "my money was deducted and nobody helps"), { kind, answer: "", confident: true, reason: "" });
    assert.equal(d.kind, "person");
  }
});

test("messages: spam gets no email; a business gets the partner link", () => {
  assert.equal(_decide(contact("g", "cheap watches click here"), { kind: "spam", answer: "", confident: true, reason: "" }).body, null);
  const p = _decide(contact("h", "We have a homestay in Araku and want to list rooms"), { kind: "partner", answer: "", confident: true, reason: "" });
  assert.match(p.body, /partners\.batasariapp\.com/);
  assert.match(p.body, /trade licence/); // the hotel list
});

test("messages: account deletion requests get the 7-day promise and wait for an admin", () => {
  const d = _decide(contact("i", "Please delete my account", { topic: "account" }), null);
  assert.equal(d.kind, "deletion");
  assert.equal(d.body, DELETION_TEXT);
  assert.equal(d.handled, false);
});

test("messages: partner type from the call-back form's label", () => {
  assert.match(_partnerType("Bus partner").title, /bus/);
  assert.match(_partnerType("Private packages").title, /package/);
  assert.match(_partnerType("Hotels partner").title, /hotel/);
  assert.match(_partnerType("Activities").title, /activity/);
  assert.match(_partnerType("Guide").title, /guide/);
  assert.equal(_field("Name: Ravi\nEmail: r@x.in\nInterested in: Guide", "Email"), "r@x.in");
});

// ------------------------------------------------------------
// Messages agent: a whole run
// ------------------------------------------------------------

test("messages run: answers, labels and emails each website message once", async () => {
  const db = fakeDb({
    contact_messages: [
      contact("q1", "How do I post a trip?"),
      contact("o1", "Free listing for your business, just reply yes"),
      contact("s1", "buy followers now"),
      contact("p1", "I was charged twice, refund please"),
    ],
    support_tickets: [],
  });
  const asks = { q1: says("question", "Open the app, tap Post a trip and fill in where and when."), o1: says("offer"), s1: says("spam"), p1: says("question", "Refunds take 5 days.") };
  const mail = inbox();

  const out = await _runMessagesAgent(db, (m) => asks[m.id](), mail.send);

  const row = (id) => db.data.contact_messages.find((r) => r.id === id);
  assert.equal(out.done.length, 4);
  assert.equal(row("q1").agent_kind, "question");
  assert.equal(row("q1").handled, true);
  assert.equal(row("o1").agent_kind, "offer");
  assert.equal(row("s1").agent_kind, "spam");
  assert.equal(row("s1").agent_reply, null);
  assert.equal(row("p1").agent_kind, "person");
  assert.equal(row("p1").handled, false);

  // Three emails (spam gets none), each with the AI line and one key per message.
  assert.equal(mail.sent.length, 3);
  assert.ok(mail.sent.every((m) => /AI assistant/.test(m.text)));
  assert.deepEqual(new Set(mail.sent.map((m) => m.key)).size, 3);
  assert.doesNotMatch(mail.sent.find((m) => m.to === "p1@example.com").text, /5 days/);

  // A second run finds nothing to do.
  const again = await _runMessagesAgent(db, () => { throw new Error("not called"); }, mail.send);
  assert.equal(again.done.length, 0);
  assert.equal(mail.sent.length, 3);
});

test("messages run: one automatic email per address a day", async () => {
  const db = fakeDb({
    contact_messages: [
      contact("x1", "How do I post a trip?", { email: "same@example.com" }),
      contact("x2", "And how do squads work?", { email: "SAME@example.com" }),
    ],
    support_tickets: [],
  });
  const mail = inbox();
  await _runMessagesAgent(db, says("question", "Tap Post a trip and fill in where and when you go."), mail.send);
  assert.equal(mail.sent.length, 1);
  assert.match(db.data.contact_messages[1].agent_note, /already had an automatic reply today/);
});

test("messages run: over the daily limit nothing is read or sent", async () => {
  const db = fakeDb({ contact_messages: [contact("y1", "How do I post a trip?")], support_tickets: [] }, { capReached: true });
  const mail = inbox();
  const out = await _runMessagesAgent(db, () => { throw new Error("not called"); }, mail.send);
  assert.equal(mail.sent.length, 0);
  assert.equal(out.left[0].why, "daily limit reached");
  assert.equal(db.data.contact_messages[0].agent_at, null); // tried again later
});

test("messages run: a partner call-back gets the link and stays open for the call", async () => {
  const db = fakeDb({
    contact_messages: [],
    support_tickets: [{
      id: "t1", category: "partner", status: "open", subject: "Partner callback - Ravi",
      body: "Name: Ravi Kumar\nPhone: 9000000000\nEmail: ravi@example.com\nInterested in: Guide\n\n(no note)",
    }],
    ticket_messages: [],
  });
  const mail = inbox();
  await _runMessagesAgent(db, () => { throw new Error("not called"); }, mail.send);

  assert.equal(mail.sent.length, 1);
  assert.equal(mail.sent[0].to, "ravi@example.com");
  assert.match(mail.sent[0].text, /Hi Ravi/);
  assert.match(mail.sent[0].text, /guide certificate/);
  assert.match(mail.sent[0].text, /we will, on the number you gave us/);
  assert.equal(db.data.support_tickets[0].status, "open");
  const noteRow = db.data.ticket_messages[0];
  assert.equal(noteRow.internal, true);
  assert.match(noteRow.body, /please call them/);

  // Not emailed twice.
  await _runMessagesAgent(db, () => { throw new Error("not called"); }, mail.send);
  assert.equal(mail.sent.length, 1);
});

// ------------------------------------------------------------
// Documents agent
// ------------------------------------------------------------

const good = {
  is_expected_document: true, what_it_is: "a PAN card", readable: true, name_shown: "RAVI KUMAR",
  name_matches: "yes", number_matches: "yes", expires_on: "", edited_or_fake_signs: false,
};
const NOW = new Date("2026-12-12T06:00:00Z");

test("documents: a good PAN card looks right", () => {
  const v = _judge("pan", good, NOW);
  assert.equal(v.result, "ok");
  assert.match(v.note, /Looks right: a PAN card, readable, name matches, number matches/);
});

test("documents: wrong document, unreadable, edited, expired or wrong number is a problem", () => {
  assert.equal(_judge("pan", { ...good, is_expected_document: false, what_it_is: "a selfie" }, NOW).result, "problem");
  assert.match(_judge("pan", { ...good, is_expected_document: false, what_it_is: "a selfie" }, NOW).note, /a selfie, not the PAN card/);
  assert.equal(_judge("pan", { ...good, readable: false }, NOW).result, "problem");
  assert.equal(_judge("pan", { ...good, edited_or_fake_signs: true }, NOW).result, "problem");
  assert.equal(_judge("pan", { ...good, number_matches: "no" }, NOW).result, "problem");
  const old = _judge("fssai", { ...good, what_it_is: "an FSSAI licence", number_matches: "not_checked", expires_on: "2026-11-30" }, NOW);
  assert.equal(old.result, "problem");
  assert.match(old.note, /expired on 2026-11-30/);
});

test("documents: a different name or no expiry date is something to check", () => {
  const v = _judge("aadhaar", { ...good, what_it_is: "an Aadhaar card", name_matches: "no", name_shown: "Sita Devi", number_matches: "not_checked" }, NOW);
  assert.equal(v.result, "check");
  assert.match(v.note, /the name on it is Sita Devi/);
  assert.equal(_judge("fire_noc", { ...good, what_it_is: "a fire NOC", number_matches: "not_checked" }, NOW).result, "check");
  assert.match(_judge("fire_noc", { ...good, what_it_is: "a fire NOC", number_matches: "not_checked", expires_on: "2027-03-01" }, NOW).note, /valid until 2027-03-01/);
  assert.equal(_judge("pan", null, NOW).result, "check");
});

test("documents: no identity number ever reaches a note", () => {
  assert.equal(_noNumbers("ABCDE1234F"), "[number]");
  assert.equal(_noNumbers("1234 5678 9012"), "[number]");
  assert.equal(_noNumbers("29ABCDE1234F1Z5"), "[number]");
  const v = _judge("pan", { ...good, what_it_is: "a PAN card ABCDE1234F", name_matches: "no", name_shown: "Ravi 1234 5678 9012" }, NOW);
  assert.doesNotMatch(v.note, /ABCDE1234F|1234 5678 9012/);
});

test("documents: file kinds the model can read", () => {
  assert.equal(_mediaType("p/1/pan.JPG"), "image/jpeg");
  assert.equal(_mediaType("p/1/gst.pdf"), "application/pdf");
  assert.equal(_mediaType("p/1/photo.heic", "image/heic"), null);
});

test("documents run: checks each pending document once and leaves verifying to a person", async () => {
  const db = fakeDb({
    partner_documents: [
      { id: "d1", partner_id: "pa", doc_type: "pan", storage_path: "pa/pan.jpg", guide_name: null, status: "pending" },
      { id: "d2", partner_id: "pa", doc_type: "guide_certificate", storage_path: "pa/g.pdf", guide_name: "Ravi Kumar", status: "pending" },
      { id: "d3", partner_id: "pa", doc_type: "aadhaar", storage_path: "pa/a.heic", guide_name: null, status: "pending" },
      { id: "d4", partner_id: "pa", doc_type: "pan", storage_path: "pa/old.jpg", guide_name: null, status: "verified" },
    ],
    partner_document_checks: [],
    partners: [{ id: "pa", legal_name: "Ravi Treks", display_name: "Ravi Treks", pan: "ABCDE1234F", gstin: null }],
  }, { files: { "pa/pan.jpg": { type: "image/jpeg" }, "pa/g.pdf": { type: "application/pdf" }, "pa/a.heic": { type: "image/heic" } } });

  const asked = [];
  const ask = async (input) => {
    asked.push(input);
    return input.docType === "pan" ? good : { ...good, what_it_is: "a trek guide certificate", number_matches: "not_checked", expires_on: "2028-01-01" };
  };

  const out = await _runDocumentsAgent(db, ask, NOW);
  assert.equal(out.done.length, 3);

  // The PAN is compared with the application's PAN; the guide's certificate with the guide's name.
  assert.equal(asked.find((a) => a.docType === "pan").number, "ABCDE1234F");
  assert.equal(asked.find((a) => a.docType === "pan").media, "image/jpeg");
  assert.deepEqual(asked.find((a) => a.docType === "guide_certificate").names, ["Ravi Kumar"]);
  assert.equal(asked.find((a) => a.docType === "guide_certificate").media, "application/pdf");
  assert.equal(asked.length, 2); // the .heic file never reaches the model

  const check = (id) => db.data.partner_document_checks.find((c) => c.document_id === id);
  assert.equal(check("d1").result, "ok");
  assert.equal(check("d3").result, "check");
  assert.equal(check("d4"), undefined); // already verified: not looked at
  assert.ok(db.data.partner_documents.every((d) => d.status === (d.id === "d4" ? "verified" : "pending")));
  assert.ok(db.data.partner_document_checks.every((c) => !/ABCDE1234F/.test(c.note)));

  // Nothing is checked twice.
  const again = await _runDocumentsAgent(db, () => { throw new Error("not called"); }, NOW);
  assert.equal(again.done.length, 0);
});

// ------------------------------------------------------------
// Telling Lokesh: whatever needs him, at once, and only once
// ------------------------------------------------------------

function owner({ works = true } = {}) {
  const told = [];
  const tell = async (_db, notice) => { told.push(notice); return typeof works === "function" ? works(told.length) : works; };
  return { told, tell };
}

const recent = new Date(Date.now() - 60 * 60 * 1000).toISOString();

test("notify: a message that needs a person is told to Lokesh once", async () => {
  const db = fakeDb({
    contact_messages: [contact("n1", "I was charged twice, refund please", { name: "Meena" })],
    support_tickets: [],
  });
  const mail = inbox();
  const me = owner();

  const out = await _runMessagesAgent(db, says("question", "Refunds take 5 days."), mail.send, me.tell);
  assert.equal(out.told, 1);
  assert.equal(me.told.length, 1);
  assert.equal(me.told[0].subject, "Batasari: 1 message needs you");
  assert.equal(me.told[0].count, 1);
  assert.match(me.told[0].text, /Meena \(n1@example.com\)/);
  assert.match(me.told[0].text, /refund please/);
  assert.match(me.told[0].text, /within 24 hours/);
  assert.match(me.told[0].text, /staff\.batasariapp\.com/);

  // The next run doesn't tell it again.
  await _runMessagesAgent(db, () => { throw new Error("not called"); }, mail.send, me.tell);
  assert.equal(me.told.length, 1);
});

test("notify: answered questions, offers and spam are not told", async () => {
  const db = fakeDb({
    contact_messages: [
      contact("q9", "How do I post a trip?"),
      contact("o9", "Free listing for your business, reply yes"),
      contact("s9", "buy followers now"),
    ],
    support_tickets: [],
  });
  const asks = { q9: says("question", "Tap Post a trip and fill in where and when you go."), o9: says("offer"), s9: says("spam") };
  const me = owner();
  const out = await _runMessagesAgent(db, (m) => asks[m.id](), inbox().send, me.tell);
  assert.equal(out.done.length, 3);
  assert.equal(me.told.length, 0);
});

test("notify: a notice that didn't go out is tried again on the next run", async () => {
  const db = fakeDb({
    contact_messages: [contact("r1", "A man on my trip is harassing me")],
    support_tickets: [],
  });
  const me = owner({ works: (n) => n > 1 }); // the first email fails
  const first = await _runMessagesAgent(db, says("person"), inbox().send, me.tell);
  assert.equal(first.told, 0);
  const second = await _runMessagesAgent(db, () => { throw new Error("not called"); }, inbox().send, me.tell);
  assert.equal(second.told, 1);
  assert.equal(me.told.length, 2);
  assert.match(me.told[1].text, /harassing/);
});

test("notify: a business call-back is told with the phone number to call", async () => {
  const db = fakeDb({
    contact_messages: [],
    support_tickets: [{
      id: "t7", category: "partner", status: "open", created_at: recent,
      body: "Name: Ravi Kumar\nPhone: 9000000000\nEmail: ravi@example.com\nInterested in: Guide",
    }],
    ticket_messages: [],
  });
  const me = owner();
  await _runMessagesAgent(db, () => { throw new Error("not called"); }, inbox().send, me.tell);
  assert.equal(me.told.length, 1);
  assert.match(me.told[0].text, /Ravi Kumar asked for a call back about joining as Guide/);
  assert.match(me.told[0].text, /Phone: 9000000000/);
  await _runMessagesAgent(db, () => { throw new Error("not called"); }, inbox().send, me.tell);
  assert.equal(me.told.length, 1);
});

test("notify: account deletions are told, with what the person was promised", async () => {
  const db = fakeDb({
    contact_messages: [contact("del1", "Please delete my account and all my data", { topic: "account" })],
    support_tickets: [],
  });
  const me = owner();
  await _runMessagesAgent(db, () => { throw new Error("not called"); }, inbox().send, me.tell);
  assert.equal(me.told.length, 1);
  assert.match(me.told[0].text, /Account deletion request/);
  assert.match(me.told[0].text, /within 7 days/);
});

test("notify: the messages limit is told once a day", async () => {
  const db = fakeDb({ contact_messages: [contact("l1", "How do I post a trip?")], support_tickets: [] }, { capReached: true });
  const me = owner();
  await _runMessagesAgent(db, () => { throw new Error("not called"); }, inbox().send, me.tell);
  await _runMessagesAgent(db, () => { throw new Error("not called"); }, inbox().send, me.tell);
  assert.equal(me.told.length, 1);
  assert.match(me.told[0].text, /reached today's limit/);
});

test("notify: a partner is told once every document has a note, and again after a new upload", async () => {
  const db = fakeDb({
    partner_documents: [
      { id: "e1", partner_id: "pb", doc_type: "pan", storage_path: "pb/pan.jpg", guide_name: null, status: "pending" },
      { id: "e2", partner_id: "pb", doc_type: "aadhaar", storage_path: "pb/a.jpg", guide_name: null, status: "pending" },
      { id: "e3", partner_id: "pb", doc_type: "bank_proof", storage_path: "pb/missing.jpg", guide_name: null, status: "pending" },
      { id: "e4", partner_id: "pb", doc_type: "gst_certificate", storage_path: "pb/g.jpg", guide_name: null, status: "pending" },
    ],
    partner_document_checks: [],
    partners: [{ id: "pb", legal_name: "Hill Stays Pvt Ltd", display_name: "Hill Stays", pan: "ABCDE1234F", gstin: null }],
  }, { files: { "pb/pan.jpg": { type: "image/jpeg" }, "pb/a.jpg": { type: "image/jpeg" }, "pb/g.jpg": { type: "image/jpeg" } } });
  const me = owner();
  const ask = async () => good;

  // 3 a run: the fourth document is still waiting, so nothing is told yet.
  await _runDocumentsAgent(db, ask, NOW, me.tell);
  assert.equal(me.told.length, 0);

  // Now all four have a note (the missing file is noted for a person to look at).
  await _runDocumentsAgent(db, ask, NOW, me.tell);
  assert.equal(me.told.length, 1);
  assert.equal(me.told[0].subject, "Batasari: partner documents to check");
  assert.match(me.told[0].text, /Hill Stays: 4 documents ready for you to Verify or Reject/);
  assert.match(me.told[0].text, /couldn't open|to check/);
  assert.doesNotMatch(me.told[0].text, /ABCDE1234F/);

  // Not told again...
  await _runDocumentsAgent(db, () => { throw new Error("not called"); }, NOW, me.tell);
  assert.equal(me.told.length, 1);

  // ...until they upload something new and it has its note.
  db.data.partner_documents.push({ id: "e5", partner_id: "pb", doc_type: "pan", storage_path: "pb/pan.jpg", guide_name: null, status: "pending" });
  await _runDocumentsAgent(db, ask, NOW, me.tell);
  assert.equal(me.told.length, 2);
  assert.match(me.told[1].text, /Hill Stays: 5 documents/);
});

