// ============================================================
// OWNER ALERTS
// ============================================================
//
// How a problem reaches the owner. Every alert is saved to bug_reports
// (the admin-only Problems tab in the staff portal) and emailed to each
// admin - so a failed payment, a broken key or a crash is known about
// without waiting for a traveller to complain.
//
// source: 'staff'   - Report a problem, in the staff portal
//         'backend' - this server noticed something
//         'dari'    - the assistant (Laddu; the id is from when it was
//                     Dari) spotted a bug in a conversation
//
// Email needs RESEND_API_KEY; without it alerts still land in the
// Problems tab. The same summary is emailed at most once per 30
// minutes per server instance, so a failure repeating on every request
// can't flood the inbox - every occurrence is still saved.

const { createClient } = require("@supabase/supabase-js");

const EMAIL_EVERY_MS = 30 * 60 * 1000;
const lastEmailed = new Map();

const SEVERITIES = new Set(["low", "normal", "high", "critical"]);
const SOURCES = new Set(["staff", "backend", "dari"]);

function sessionAal(accessToken) {
  try {
    const payload = accessToken.split(".")[1];
    return JSON.parse(Buffer.from(payload, "base64url").toString("utf8")).aal ?? null;
  } catch {
    return null;
  }
}

/// What each job on the team may do - the same list as the database's
/// staff_can() (supabase v11, items 14 and 15). Fixed work: everyone
/// always does the same job; an admin does everything.
const AREAS = {
  support: ["tickets", "customers", "website", "feedback", "partners"],
  safety: ["safety", "users", "customers", "moderation"],
  verifier: ["verify"],
};

function staffCan(role, area) {
  if (role === "admin") return true;
  return (AREAS[role] || []).includes(area);
}

/// The caller if they are staff - on the team, signed in with their
/// authenticator (two-step, aal2), and the current staff agreement
/// signed - the same rule as the database's is_staff(). With [area],
/// also only if that's part of their job. Null otherwise. A staff
/// member who has not set up an authenticator or signed yet gets
/// nothing: the staff portal does both before it calls any staff route.
async function verifyStaff(db, accessToken, area = null) {
  if (!accessToken) return null;

  const { data: caller, error } = await db.auth.getUser(accessToken);
  if (error || !caller?.user?.id) return null;

  const { data: role } = await db
    .from("user_roles")
    .select("role")
    .eq("user_id", caller.user.id)
    .maybeSingle();

  if (!role) return null;

  // The token was just checked by Supabase (getUser), so its aal claim
  // can be trusted.
  if (sessionAal(accessToken) !== "aal2") return null;

  const { data: signed, error: signedErr } = await db.rpc("staff_signed", {
    p_user: caller.user.id,
  });
  if (signedErr || signed !== true) return null;

  if (area && !staffCan(role.role, area)) return null;

  return { id: caller.user.id, email: caller.user.email, role: role.role };
}

/// Adds a line to the activity log (staff_activity). Returns false when
/// it couldn't - for a look at photos that must be logged, the caller
/// then refuses.
async function logStaff(db, staffId, action, targetUser = null, targetId = null, detail = null) {
  try {
    const { error } = await db.rpc("log_staff", {
      p_staff: staffId,
      p_action: action,
      p_target_user: targetUser,
      p_target: targetId,
      p_detail: detail,
    });
    if (error) {
      console.error("[activity] log failed:", error.message);
      return false;
    }
    return true;
  } catch (e) {
    console.error("[activity] log failed:", e.message);
    return false;
  }
}

function serviceClient() {
  if (!process.env.SUPABASE_URL || !process.env.SUPABASE_SERVICE_ROLE_KEY) {
    return null;
  }

  return createClient(
    process.env.SUPABASE_URL,
    process.env.SUPABASE_SERVICE_ROLE_KEY,
    { auth: { persistSession: false } }
  );
}

async function adminEmails(db) {
  const { data: admins } = await db
    .from("user_roles")
    .select("user_id")
    .eq("role", "admin");

  const emails = [];

  for (const a of admins ?? []) {
    const { data } = await db.auth.admin.getUserById(a.user_id);
    if (data?.user?.email) emails.push(data.user.email);
  }

  return emails;
}

async function sendEmail(to, subject, text) {
  const key = (process.env.RESEND_API_KEY || "").trim();

  if (!key || !to.length) return false;

  const r = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${key}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      from: "Batasari Alerts <alerts@mail.batasariapp.com>",
      to,
      subject,
      text,
    }),
  });

  if (!r.ok) {
    console.error("Alert email failed:", r.status, await r.text());
  }

  return r.ok;
}

/// Saves the problem and emails the admins. Never throws - an alert
/// must never break the request that raised it. Await it before
/// responding: on Vercel, work left running after the response may
/// never finish.
async function alertOwner({
  summary,
  detail = "",
  area = "backend",
  severity = "high",
  source = "backend",
  userId = null,
  ticketId = null,
}) {
  try {
    const db = serviceClient();
    if (!db) return;

    const cleanSummary = String(summary || "Problem").slice(0, 200);
    const cleanDetail = String(detail ?? "").slice(0, 4000);
    const cleanSeverity = SEVERITIES.has(severity) ? severity : "high";
    const cleanSource = SOURCES.has(source) ? source : "backend";

    const { error } = await db.from("bug_reports").insert({
      summary: cleanSummary,
      detail: cleanDetail,
      area: String(area || "unknown").slice(0, 40),
      severity: cleanSeverity,
      source: cleanSource,
      status: "new",
      user_id: userId,
      ticket_id: ticketId,
    });

    if (error) console.error("bug_reports insert failed:", error.message);

    const now = Date.now();
    if ((lastEmailed.get(cleanSummary) ?? 0) > now - EMAIL_EVERY_MS) return;
    lastEmailed.set(cleanSummary, now);

    const who =
      cleanSource === "staff"
        ? "A staff member reported a problem."
        : cleanSource === "dari"
          ? "Laddu noticed a problem in a conversation."
          : "The Batasari server noticed a problem.";

    await sendEmail(
      await adminEmails(db),
      `[Batasari ${cleanSeverity}] ${cleanSummary}`,
      [
        who,
        "",
        cleanSummary,
        "",
        `Area: ${area}`,
        `Severity: ${cleanSeverity}`,
        "",
        cleanDetail,
        "",
        "All problems: https://staff.batasariapp.com - Problems tab.",
      ].join("\n")
    );
  } catch (e) {
    console.error("alertOwner failed:", e.message);
  }
}

/// POST /api/staff/report-problem - "Report a problem" in the portal.
/// Any staff member may report; only admins can read the list.
function registerProblemReports(app) {
  app.post("/api/staff/report-problem", async (req, res) => {
    const { accessToken, summary, detail, area, severity, ticketId } =
      req.body ?? {};

    if (!accessToken || !summary || String(summary).trim().length < 4) {
      return res.status(400).json({
        success: false,
        message: "Describe the problem in a few words.",
      });
    }

    const db = serviceClient();

    if (!db) {
      return res.status(500).json({ success: false, message: "Server not configured." });
    }

    // Any job on the team; the same rule as the database's is_staff().
    const staff = await verifyStaff(db, accessToken);

    if (!staff) {
      return res.status(403).json({ success: false, message: "Staff only." });
    }

    const caller = { user: { id: staff.id, email: staff.email } };

    await alertOwner({
      summary: String(summary).trim(),
      detail: `${String(detail ?? "").trim()}\n\nReported by: ${caller.user.email}`,
      area: area || "unknown",
      severity: SEVERITIES.has(severity) ? severity : "normal",
      source: "staff",
      userId: caller.user.id,
      ticketId: ticketId || null,
    });

    return res.json({ success: true });
  });
}

/// Answers a failed request with a plain message and keeps the detail
/// in the Vercel logs. Database error text can name tables, columns
/// and constraints, which callers have no need to see.
function serverError(res, where, error, message = "Something went wrong. Please try again.") {
  console.error(`[${where}]`, error?.message || error);
  return res.status(500).json({ success: false, message });
}

module.exports = {
  alertOwner,
  // For the assistant's daily report (assistant-report.js).
  adminEmails,
  sendEmail,
  registerProblemReports,
  verifyStaff,
  staffCan,
  logStaff,
  serviceClient,
  serverError,
};
