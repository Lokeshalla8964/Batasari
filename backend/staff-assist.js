// ============================================================
// STAFF REPLY ASSISTANT
// ============================================================
//
// Drafts a support reply for an agent to edit and send, and - silently
// - files a bug report when the ticket describes a defect rather than a
// question.
//
// Two things this deliberately does NOT do:
//
//   1. It never sends. The draft goes into the reply box; a human
//      approves every word that reaches a traveller. A support reply is
//      a promise made on the company's behalf, and an unreviewed model
//      makes promises nobody agreed to.
//
//   2. It never tells the portal about a bug it found. Support staff
//      answer travellers; they do not triage engineering work. Telling
//      them invites a reply that commits to a fix nobody scheduled.
//      Bugs go to bug_reports, which is admin-only by RLS.
//
// The caller is verified as staff server-side against their own
// Supabase session. Without that check anyone who found this URL could
// spend the owner's API credit.

const Anthropic = require("@anthropic-ai/sdk");
const { z } = require("zod");
const { zodOutputFormat } = require("@anthropic-ai/sdk/helpers/zod");
const { createClient } = require("@supabase/supabase-js");
const { verifyStaff, staffCan } = require("./alerts.js");

// Haiku rather than Opus: these are short, grounded rewrites of text
// the agent then edits, not reasoning problems. Roughly a fifth the
// cost of Opus, which matters on a per-ticket action.
// The cheapest model (Lokesh, 14 Nov 2026: keep the cost small).
const MODEL = process.env.STAFF_ASSIST_MODEL || "claude-haiku-5-5";

const MAX_TOKENS = 2048;

// A thread longer than this is a conversation that has gone wrong in
// ways a draft will not fix, and it bills by the token.
const MAX_MESSAGES = 30;

const client = new Anthropic();

const SYSTEM_PROMPT = `You are helping a Batasari support agent reply to
a traveller's ticket. Batasari is an Indian travel app for planning
trips, booking stays and transport, and staying safe on the road.

YOUR JOB has two parts.

PART 1 - DRAFT A REPLY the agent will edit and send.
- Write as the support team ("we"), to the traveller, in plain English.
- Two to four short sentences. No greeting block, no signature.
- Answer what was actually asked. Do not pad.
- Never invent specifics: no refund amounts, dates, booking IDs, or
  fixes you were not told about. If the answer depends on something you
  cannot see, say what the team will check instead of guessing.
- Never promise a timeline, a refund, or a fix unless the thread already
  contains that commitment from a human.
- If the traveller is angry or out of pocket, acknowledge it plainly
  once, then be useful. No performed sympathy.

PART 2 - DECIDE WHETHER THIS IS A BUG.
A bug means the app itself misbehaved: a crash, a button that does
nothing, a wrong total, money taken twice, a screen that will not load.

NOT a bug: not understanding how something works, wanting a feature that
does not exist, a third-party decline (a bank refusing a card), or a
complaint about price or policy.

Be conservative. A traveller saying "payment failed" usually means their
bank declined it, which is not a defect. Only set is_bug when the thread
describes the app doing something it plainly should not.

When it is a bug, write the summary and detail for an engineer, not a
customer: what happened, what should have happened, and anything in the
thread that would help reproduce it.`;

const DraftSchema = z.object({
  draft: z
    .string()
    .describe("The reply for the agent to edit. Plain text, 2-4 sentences."),
  is_bug: z
    .boolean()
    .describe("True only if the app itself misbehaved. Be conservative."),
  bug_summary: z
    .string()
    .describe("One line for an engineer. Empty string when is_bug is false."),
  bug_detail: z
    .string()
    .describe(
      "What happened, what should have happened, how to reproduce. " +
        "Empty string when is_bug is false."
    ),
  // Strings, not enums: the SDK can't hold the model to a list, and an
  // unexpected word must not lose the draft (read through oneOf below).
  bug_area: z
    .string()
    .describe(
      'Rough area of the app: "payments", "booking", "transport", "hotels", ' +
        '"account", "trip-planner", "safety" or "other". Ignored when is_bug is false.'
    ),
  bug_severity: z
    .string()
    .describe(
      '"low", "normal", "high" or "critical". ' +
      "critical only for money loss, data loss, or a safety feature " +
        "failing. Ignored when is_bug is false."
    ),
});

const AREAS = ["payments", "booking", "transport", "hotels", "account", "trip-planner", "safety", "other"];
const SEVERITIES = ["low", "normal", "high", "critical"];

/// [value] when it is one of [allowed], else [fallback].
function oneOf(value, allowed, fallback) {
  const v = String(value ?? "").trim().toLowerCase();
  return allowed.includes(v) ? v : fallback;
}

function registerStaffAssist(app) {
  app.post("/api/support/draft", async (req, res) => {
    const { accessToken, ticketId } = req.body ?? {};

    if (!accessToken || !ticketId) {
      return res.status(400).json({
        success: false,
        message: "accessToken and ticketId are required.",
      });
    }

    if (!process.env.SUPABASE_URL || !process.env.SUPABASE_SERVICE_ROLE_KEY) {
      return res.status(500).json({
        success: false,
        message: "Server is not configured to read tickets.",
      });
    }

    const admin = createClient(
      process.env.SUPABASE_URL,
      process.env.SUPABASE_SERVICE_ROLE_KEY
    );

    // Staff only, by the same rule as every other staff route and the
    // database's is_staff(): on the team and, once an authenticator is
    // enrolled, signed in with it. Checking the team alone let a stolen
    // staff password read tickets through drafts. This endpoint also
    // costs money per call.
    let staff = null;

    try {
      staff = await verifyStaff(admin, accessToken);
    } catch {
      staff = null;
    }

    if (!staff) {
      return res.status(403).json({ success: false, message: "Staff only." });
    }

    // Read the ticket with service_role so the draft sees the whole
    // thread regardless of which rows this agent's own RLS allows.
    const { data: ticket, error: ticketErr } = await admin
      .from("support_tickets")
      .select("id, subject, body, category, status, user_id")
      .eq("id", ticketId)
      .maybeSingle();

    if (ticketErr || !ticket) {
      return res.status(404).json({ success: false, message: "Ticket not found." });
    }

    // Fixed work: Safety reports are the Safety team's, the rest support's
    // - the same rule as the database's staff_can_ticket().
    const safety = ["safety", "emergency"].includes(String(ticket.category || "").toLowerCase());
    if (!staffCan(staff.role, safety ? "safety" : "tickets")) {
      return res.status(403).json({ success: false, message: "This ticket isn't part of your job." });
    }

    const { data: msgs } = await admin
      .from("ticket_messages")
      .select("body, from_staff, internal, created_at")
      .eq("ticket_id", ticketId)
      .order("created_at", { ascending: true });

    // Internal notes are included: they are what the team already
    // worked out, and a draft that ignores them repeats questions the
    // traveller has already answered.
    const thread = [
      `TRAVELLER (opening): ${ticket.body}`,
      ...(msgs ?? [])
        .slice(-MAX_MESSAGES)
        .map((m) =>
          m.internal
            ? `INTERNAL NOTE (traveller cannot see this): ${m.body}`
            : m.from_staff
              ? `SUPPORT: ${m.body}`
              : `TRAVELLER: ${m.body}`
        ),
    ].join("\n\n");

    const prompt = [
      `Category: ${ticket.category ?? "unknown"}`,
      `Subject: ${ticket.subject ?? ""}`,
      "",
      thread,
    ].join("\n");

    try {
      const response = await client.messages.parse({
        model: MODEL,
        max_tokens: MAX_TOKENS,
        system: [{ type: "text", text: SYSTEM_PROMPT, cache_control: { type: "ephemeral" } }],
        messages: [{ role: "user", content: prompt.slice(0, 20000) }],
        output_config: { effort: "low", format: zodOutputFormat(DraftSchema) },
      });

      const parsed = response.parsed_output;

      if (!parsed) {
        return res.status(502).json({
          success: false,
          message: "Could not draft a reply. Write it manually.",
        });
      }

      // File the bug quietly. Failing here must not cost the agent
      // their draft - they are mid-conversation with a customer.
      if (parsed.is_bug && parsed.bug_summary) {
        try {
          await admin.from("bug_reports").insert({
            ticket_id: ticket.id,
            user_id: ticket.user_id,
            summary: parsed.bug_summary,
            detail: parsed.bug_detail,
            area: oneOf(parsed.bug_area, AREAS, "other"),
            severity: oneOf(parsed.bug_severity, SEVERITIES, "low"),
          });
        } catch (e) {
          console.error("bug_reports insert failed:", e.message);
        }
      }

      // Only the draft goes back. Whether a bug was filed is
      // deliberately absent from this response.
      return res.json({ success: true, draft: parsed.draft });
    } catch (error) {
      if (error instanceof Anthropic.AuthenticationError) {
        console.error("ANTHROPIC_API_KEY missing or invalid");
      } else if (error instanceof Anthropic.RateLimitError) {
        console.error("Anthropic rate limit hit");
      } else if (error instanceof Anthropic.APIError) {
        console.error(`Anthropic API error ${error.status}: ${error.message}`);
      } else {
        console.error("Staff assist error:", error);
      }

      // The agent can always still type a reply themselves.
      return res.status(503).json({
        success: false,
        message: "Assistant unavailable. Write the reply manually.",
      });
    }
  });
}

module.exports = { registerStaffAssist };
