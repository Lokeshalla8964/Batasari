// ============================================================
// THE ASSISTANT'S DAILY REPORT (Lokesh, 14 Nov 2026)
// ============================================================
//
// "What it has done it will note it down." Every evening at 9 PM IST
// the admins get one email: what was done automatically in the last 24
// hours - face checks, tickets answered - and what is waiting for a
// person. Everything in it is also in the staff portal (Activity,
// Verifications, Tickets); the email is so nothing waits unseen.
//
// POST /api/assistant/daily-report
//   header x-auto-verify-secret (the database's secret, auto-verify.js)
//   Called by the database's cron job assistant-daily-report
//   (supabase v22). Free: one email through Resend.

const { serviceClient, serverError, adminEmails, sendEmail } = require("./alerts.js");

const PORTAL = "https://staff.batasariapp.com";

/// The daily totals each AI job counts (rate-limit.js), what one use
/// costs at most, in rupees, and the daily limit - so the email can say
/// what the AI used today. Lokesh: "use the credit very very carefully".
const AI_USE = [
  { bucket: "support-ai:all", label: "Laddu answers", rupees: 0.07, cap: 15 },
  { bucket: "support-auto:all", label: "ticket checks", rupees: 0.1, cap: 5 },
  { bucket: "auto-verify:all", label: "women's face checks", rupees: 1, cap: 3 },
  { bucket: "agent-messages:all", label: "website messages read by the messages agent", rupees: 0.1, cap: 30 },
  { bucket: "agent-documents:all", label: "partner documents checked by the documents agent", rupees: 0.5, cap: 20 },
];

/// How many rows match - 0 when the count can't be read, so one broken
/// line never stops the report.
async function count(query) {
  try {
    const { count: n, error } = await query;
    if (error) {
      console.error("[daily-report] count failed:", error.message);
      return null;
    }
    return n ?? 0;
  } catch (e) {
    console.error("[daily-report] count failed:", e.message);
    return null;
  }
}

/// Everything the report says, read with the service key.
async function gather(db, now = new Date()) {
  const since = new Date(now.getTime() - 24 * 60 * 60 * 1000).toISOString();
  const head = { count: "exact", head: true };

  const autoChecks = async (outcome) =>
    count(db.from("verification_auto_checks").select("request_id", head)
      .eq("outcome", outcome).gte("checked_at", since));

  const [
    autoApproved, autoRejected, autoWaiting,
    menWaiting, womenWaiting, otherWaiting,
    ticketsOpen, ticketsOverdue, safetyOpen,
    safetyNotes, website, feedback, photoChecks, problems,
    newPeople, newVerified, partnerDocs,
  ] = await Promise.all([
    autoChecks("approved"),
    autoChecks("rejected"),
    autoChecks("waiting"),
    count(db.from("verification_requests").select("id", head).eq("status", "pending").eq("gender", "man")),
    count(db.from("verification_requests").select("id", head).eq("status", "pending").eq("gender", "woman")),
    count(db.from("verification_requests").select("id", head).eq("status", "pending")
      .or("gender.is.null,gender.eq.unspecified")),
    count(db.from("support_tickets").select("id", head).in("status", ["open", "in_progress"])),
    count(db.from("support_tickets").select("id", head).in("status", ["open", "in_progress"])
      .lt("respond_by", now.toISOString())),
    count(db.from("support_tickets").select("id", head).in("status", ["open", "in_progress"])
      .in("category", ["Safety", "Emergency", "safety", "emergency"])),
    count(db.from("safety_notes").select("id", head).eq("status", "new")),
    count(db.from("contact_messages").select("id", head).eq("handled", false)),
    count(db.from("app_feedback").select("id", head).eq("handled", false)),
    count(db.from("profile_photo_checks").select("id", head).eq("status", "pending")),
    count(db.from("bug_reports").select("id", head).eq("status", "new")),
    count(db.from("profiles").select("id", head).gte("created_at", since)),
    count(db.from("verification_requests").select("id", head).eq("status", "approved").gte("reviewed_at", since)),
    count(db.from("partner_documents").select("id", head).eq("status", "pending")),
  ]);

  // What the two AI agents did (messages-agent.js, documents-agent.js).
  const tally = (rows, key) => (rows ?? []).reduce((t, r) => {
    t[r[key]] = (t[r[key]] ?? 0) + 1;
    return t;
  }, {});
  let agentMessages = null;
  let agentDocuments = null;
  try {
    const { data, error } = await db.from("contact_messages")
      .select("agent_kind").gte("agent_at", since).not("agent_kind", "is", null).limit(500);
    if (error) throw new Error(error.message);
    agentMessages = tally(data, "agent_kind");
  } catch (e) {
    console.error("[daily-report] messages agent failed:", e.message);
  }
  try {
    const { data, error } = await db.from("partner_document_checks")
      .select("result").gte("checked_at", since).limit(500);
    if (error) throw new Error(error.message);
    agentDocuments = tally(data, "result");
  } catch (e) {
    console.error("[daily-report] documents agent failed:", e.message);
  }

  // What the AI used today. The totals count from midnight UTC (5:30 AM
  // in India), like the limits themselves.
  const dayStart = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate())).toISOString();
  let aiUse = AI_USE.map((a) => ({ ...a, used: 0 }));
  try {
    const { data: hits, error } = await db
      .from("rate_limit_hits")
      .select("bucket, hits")
      .eq("window_start", dayStart)
      .in("bucket", AI_USE.map((a) => a.bucket));
    if (error) throw new Error(error.message);
    aiUse = AI_USE.map((a) => ({ ...a, used: (hits ?? []).find((h) => h.bucket === a.bucket)?.hits ?? 0 }));
  } catch (e) {
    console.error("[daily-report] AI use failed:", e.message);
    aiUse = null;
  }

  // The tickets the assistant answered, by subject.
  let answered = [];
  try {
    const { data: replies } = await db
      .from("ticket_messages")
      .select("ticket_id, support_tickets(subject)")
      .is("author_id", null)
      .eq("from_staff", true)
      .eq("internal", false)
      .gte("created_at", since)
      .limit(20);
    answered = (replies ?? []).map((r) => r.support_tickets?.subject || "(no subject)");
  } catch (e) {
    console.error("[daily-report] answered tickets failed:", e.message);
  }

  return {
    done: { autoApproved, autoRejected, autoWaiting, answered, agentMessages, agentDocuments },
    waiting: {
      menWaiting, womenWaiting, otherWaiting, ticketsOpen, ticketsOverdue, safetyOpen,
      safetyNotes, website, feedback, photoChecks, problems, partnerDocs,
    },
    people: { newPeople, newVerified },
    aiUse,
  };
}

const n = (v) => (v == null ? "?" : String(v));

/// "AI USED TODAY (about Rs 1.20 of Claude credit)" and one line per job.
function aiLines(aiUse) {
  if (!aiUse) return ["AI USED TODAY: couldn't be read."];
  const rupees = aiUse.reduce((s, a) => s + a.used * a.rupees, 0);
  return [
    `AI USED TODAY (about Rs ${rupees.toFixed(2)} of Claude credit)`,
    ...aiUse.map((a) => `- ${a.used} ${a.label} (limit ${a.cap} a day)`),
  ];
}

/// The email, as plain text a phone shows well.
function compose(r, now = new Date()) {
  const day = now.toLocaleDateString("en-IN", { day: "numeric", month: "short", timeZone: "Asia/Kolkata" });
  const w = r.waiting;
  const d = r.done;

  const waitingLines = [
    [w.safetyOpen, "safety reports open - look first"],
    [w.safetyNotes, "safety notes"],
    [w.menWaiting, "men's face checks for you to approve"],
    [w.womenWaiting, "women's face checks the automatic check left for a person"],
    [w.otherWaiting, "face checks without a stated gender"],
    [w.ticketsOpen, `support tickets open${w.ticketsOverdue ? ` (${w.ticketsOverdue} overdue)` : ""}`],
    [w.photoChecks, "profile photo checks"],
    [w.website, "website messages"],
    [w.feedback, "app feedback"],
    [w.problems, "problems reported"],
    [w.partnerDocs, "partner documents to verify"],
  ].filter(([v]) => v !== 0 && v !== undefined);

  const totalWaiting = waitingLines.reduce((s, [v]) => s + (Number(v) || 0), 0);
  const sum = (t) => Object.values(t ?? {}).reduce((s, v) => s + v, 0);
  const msgDone = sum(d.agentMessages) - ((d.agentMessages ?? {}).person ?? 0) - ((d.agentMessages ?? {}).deletion ?? 0);
  const doneCount = (Number(d.autoApproved) || 0) + (Number(d.autoRejected) || 0) + d.answered.length +
    Math.max(0, msgDone) + sum(d.agentDocuments);
  const m = d.agentMessages ?? {};
  const k = d.agentDocuments ?? {};
  const agentLines = [
    d.agentMessages === undefined ? null : d.agentMessages === null
      ? "- Website messages: couldn't be read"
      : `- Website messages answered by the messages agent: ${m.question ?? 0} questions, ${m.partner ?? 0} businesses sent the partner link, ${m.offer ?? 0} sales offers, ${m.spam ?? 0} spam; ${(m.person ?? 0) + (m.deletion ?? 0)} left for you`,
    d.agentDocuments === undefined ? null : d.agentDocuments === null
      ? "- Partner documents: couldn't be read"
      : `- Partner documents checked by the documents agent: ${k.ok ?? 0} look right, ${k.check ?? 0} to check, ${k.problem ?? 0} with a problem`,
  ].filter(Boolean);

  const lines = [
    `Batasari - ${day}`,
    "",
    "DONE AUTOMATICALLY (last 24 hours)",
    `- Women's face checks: ${n(d.autoApproved)} approved, ${n(d.autoRejected)} rejected, ${n(d.autoWaiting)} left for a person`,
    `- Support tickets answered: ${d.answered.length}`,
    ...d.answered.map((s) => `    · ${s}`),
    ...agentLines,
    "",
    "WAITING FOR YOU",
    ...(waitingLines.length
      ? waitingLines.map(([v, text]) => `- ${n(v)} ${text}`)
      : ["- Nothing - all clear."]),
    "",
    `NEW: ${n(r.people.newPeople)} people joined, ${n(r.people.newVerified)} got verified.`,
    "",
    ...aiLines(r.aiUse),
    "",
    "Instagram and Facebook messages aren't counted here yet - check the",
    "Meta Business Suite inbox for anything the auto-replies didn't answer.",
    "",
    `Staff portal: ${PORTAL}`,
  ];

  return {
    subject: `Batasari today: ${doneCount} done automatically, ${totalWaiting} waiting for you`,
    text: lines.join("\n"),
  };
}

// The database client; tests put a fake one in.
let clientFor = serviceClient;
let mailer = { adminEmails, sendEmail };

function registerAssistantReport(app) {
  app.post("/api/assistant/daily-report", async (req, res) => {
    // Required here: auto-verify.js loads verifications.js.
    const { fromDatabase } = require("./auto-verify.js");

    const db = clientFor();
    if (!db) return res.status(500).json({ success: false, message: "Server not configured." });

    if (!(await fromDatabase(req, db))) {
      return res.status(403).json({ success: false, message: "Not allowed." });
    }

    try {
      const report = compose(await gather(db));
      const to = await mailer.adminEmails(db);
      const sent = await mailer.sendEmail(to, report.subject, report.text);
      return res.json({ success: true, sent, to: to.length });
    } catch (error) {
      return serverError(res, "daily-report", error);
    }
  });
}

module.exports = {
  registerAssistantReport,
  _gather: gather,
  _compose: compose,
  _useClient: (factory) => {
    clientFor = factory;
  },
  _useMailer: (m) => {
    mailer = m;
  },
};
