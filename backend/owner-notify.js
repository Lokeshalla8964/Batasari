// Tells the admins at once when an AI agent leaves something for a
// person (Lokesh, 12 Dec 2026: "if any that I want to check, notify me").
//
// One notice per run at most: an email to every admin (the same
// address the problem alerts go to), and a push to the admins' phones
// when Firebase is set up (push.js). The push says only how many
// things are waiting, never who or what, because it shows on a locked
// phone; the details are in the email and the staff portal.
//
// Each thing is told once: its key goes in agent_notices
// (supabase/ai_agents.sql) when a notice about it went out. A notice
// that fails is tried again on the next run. Never throws: a failed
// notice must not stop an agent's work.

const { adminEmails, sendEmail } = require("./alerts.js");
const push = require("./push.js");

const PORTAL = "https://staff.batasariapp.com";
const PHONES = 5;

/// India's date, "2026-12-12": once-a-day notices use it in their key.
function indiaDay(now = new Date()) {
  return new Date(now.getTime() + 330 * 60 * 1000).toISOString().slice(0, 10);
}

/// The keys from [keys] that a notice already went out for.
async function alreadyTold(db, keys) {
  if (!keys.length) return new Set();
  const { data, error } = await db.from("agent_notices").select("key").in("key", keys);
  if (error) throw new Error(error.message);
  return new Set((data ?? []).map((r) => r.key));
}

async function markTold(db, keys) {
  if (!keys.length) return;
  const { error } = await db
    .from("agent_notices")
    .upsert(keys.map((key) => ({ key, sent_at: new Date().toISOString() })), { onConflict: "key" });
  if (error) console.error("[notify] could not save what was told:", error.message);
}

async function adminPhones(db) {
  const { data: admins } = await db.from("user_roles").select("user_id").eq("role", "admin");
  const ids = (admins ?? []).map((a) => a.user_id).filter(Boolean);
  if (!ids.length) return [];
  const { data: tokens } = await db.from("push_tokens").select("token").in("user_id", ids);
  return [...new Set((tokens ?? []).map((t) => t.token).filter(Boolean))].slice(0, PHONES);
}

/// The real notice: email + push, or only the push when [phoneOnly]
/// (face checks - Lokesh, 14 Dec 2026: "only phone notification i need
/// it no email"). True if either reached someone.
async function tellOwner(db, { subject, text, count, tag, body, phoneOnly = false }) {
  let emailed = false;
  let pushed = false;

  if (!phoneOnly) {
    try {
      emailed = await sendEmail(await adminEmails(db), subject, text);
    } catch (e) {
      console.error("[notify] email failed:", e.message);
    }
  }

  try {
    if (push.enabled()) {
      const phones = await adminPhones(db);
      const results = await Promise.all(phones.map((phone) => push.send(phone, {
        title: count === 1 ? "Batasari: 1 thing needs you" : `Batasari: ${count} things need you`,
        body: body || "The AI agents left it for you. Details are in your email and the staff portal.",
        tag,
        private: true,
        data: { type: "staff_check" },
      })));
      pushed = results.includes("sent");
    }
  } catch (e) {
    console.error("[notify] push failed:", e.message);
  }

  return emailed || pushed;
}

/// Sends one notice about [items] ({ key or keys, text }) not told yet,
/// then remembers them. [tell] is the real notice unless a test puts a
/// fake in. Returns how many were told.
async function noticeOnce(db, { items, subject, intro, tag, body, phoneOnly }, tell = tellOwner) {
  try {
    const keysOf = (i) => i.keys ?? [i.key];
    const told = await alreadyTold(db, items.flatMap(keysOf));
    // Fresh: something in it wasn't told yet.
    const fresh = items.filter((i) => keysOf(i).some((k) => !told.has(k)));
    if (!fresh.length) return 0;

    const text = [
      intro,
      "",
      fresh.map((i, n) => `${n + 1}. ${i.text}`).join("\n\n"),
      "",
      `Open the staff portal: ${PORTAL}`,
    ].join("\n");

    const ok = await tell(db, {
      subject: typeof subject === "function" ? subject(fresh.length) : subject,
      text,
      count: fresh.length,
      tag,
      body,
      phoneOnly,
    });
    if (!ok) return 0;

    await markTold(db, fresh.flatMap(keysOf));
    return fresh.length;
  } catch (e) {
    console.error("[notify] notice failed:", e.message);
    return 0;
  }
}

module.exports = { tellOwner, noticeOnce, indiaDay, PORTAL };
