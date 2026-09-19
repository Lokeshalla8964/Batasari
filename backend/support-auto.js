// ============================================================
// AUTO-RESOLVE SIMPLE TICKETS
// ============================================================
//
// Answers and closes the tickets that only ever needed a sentence of
// explanation - "how do I see my trips", "what does Premium change" -
// and leaves everything else untouched for a human.
//
// This reverses, narrowly and on purpose, the rule stated at the top of
// staff-assist.js: that a human approves every word reaching a
// traveller. That rule is right for anything that costs money or makes
// a promise, and it still holds there - the draft assistant still only
// drafts. What it was over-serving is the third of the queue that is
// someone asking where a button is.
//
// The safety of this rests on three things, in order of how much they
// matter:
//
//   1. What it will not touch is decided in code, not in the prompt.
//      A prompt is an instruction to a model that can be argued with by
//      the very text it is reading; the category and tripwire checks
//      below run before the model is called at all, and no reply the
//      model produces can get past them.
//
//   2. The traveller can always say no. Any reply from them reopens
//      the ticket (see supabase/ticket_reopen.sql) and it lands back in
//      the queue. Without that trigger this feature must not ship.
//
//   3. Every automatic reply is attributable. It goes in with
//      author_id null and from_staff true, so the portal can tell an
//      assistant's answer from an agent's, and say so to the traveller.

const Anthropic = require("@anthropic-ai/sdk");
const { z } = require("zod");
const { zodOutputFormat } = require("@anthropic-ai/sdk/helpers/zod");
const { createClient } = require("@supabase/supabase-js");

const MODEL = "claude-haiku-4-5";
const MAX_TOKENS = 1024;

// How many tickets one run will look at.
//
// Bounded because this is a serverless function on a request timeout,
// and because a bug here should cost ten wrong replies, not four
// hundred.
const BATCH = 10;

// ------------------------------------------------------------
// WHAT IS NEVER TOUCHED
// ------------------------------------------------------------

// Categories the assistant may not answer, whatever it thinks.
//
// Payment and Account are money and access - the two places a wrong
// answer costs something that cannot be taken back. Booking is here
// because a "booking issue" is nearly always about a real reservation
// with money behind it, even when it reads like a question.
const BLOCKED_CATEGORIES = new Set([
  "Payment Issue",
  "Booking Issue",
  "Account Issue",
]);

// Words that pull a ticket out of scope no matter which category it
// was filed under.
//
// Category is chosen by a traveller from a dropdown while upset, so it
// is a hint, not a fact. Someone reporting being followed at a bus
// stand may well have picked "Other". These are checked against the
// subject and body together.
const TRIPWIRES = new RegExp(
  [
    // money
    "refund", "charged", "charge", "payment", "paid", "money", "rupees",
    "debited", "deducted", "upi", "card", "bank", "invoice", "receipt",
    // trust and law
    "fraud", "scam", "cheat", "police", "legal", "lawyer", "court",
    "complaint to", "consumer",
    // safety
    "unsafe", "harass", "threat", "abuse", "stalk", "follow", "emergency",
    "accident", "hospital", "injured", "assault", "blackmail", "stolen",
    // the person asking for a person
    "speak to a human", "talk to someone", "call me", "manager",
  ].join("|"),
  "i"
);

const DecisionSchema = z.object({
  can_resolve: z
    .boolean()
    .describe(
      "True only when this is a general question about how Batasari " +
        "works that you can answer completely and correctly from the " +
        "facts given, with no account lookup and no promise of any kind."
    ),
  confidence: z
    .enum(["low", "medium", "high"])
    .describe("How sure you are the answer is correct and complete."),
  reply: z
    .string()
    .describe(
      "The reply to send, if can_resolve. Two to four short sentences, " +
        "plain English, no greeting block or signature. Empty otherwise."
    ),
  reason: z
    .string()
    .describe(
      "One short line for the audit log saying why you could or could " +
        "not resolve it. Staff read this, travellers never do."
    ),
});

const SYSTEM_PROMPT = `You are deciding whether a Batasari support
ticket can be closed with a single explanatory reply, or whether it
needs a human.

Batasari is an Indian bus travel app for Telangana and Andhra Pradesh.
Travellers compare bus fares, post trips so others can join them, and
book through the app. Premium costs Rs 29 a month and reduces the
booking service fee, raises group and comparison limits, and speeds up
non-urgent notifications. Safety features are never behind payment.
Fares shown for some routes are demonstration data while supplier
integrations are being approved.

SET can_resolve TRUE only when ALL of these hold:
- It is a general question about how the app works.
- You can answer it completely from the facts above.
- Answering needs nothing looked up about this person's account,
  booking, payment or trip.
- Your answer commits Batasari to nothing: no refund, no fix, no
  timeline, no exception.

SET can_resolve FALSE for everything else, including:
- Anything about a specific booking, payment, refund or account
- Anything reporting something broken, missing, lost or wrong
- Safety, harassment, or an emergency
- Anger, or a threat to escalate
- Anything you would have to guess at

Being wrong here is expensive and being cautious is free. A human
reading a ticket you passed up costs a minute. A wrong answer sent
automatically to an upset customer costs the customer.

When you do answer: plain, warm English, two to four short sentences,
no markdown, no greeting block, no signature. Never invent a figure, a
date or a policy. Never claim you have done something in the app.`;

// The line appended to every automatic reply.
//
// Travellers are told plainly that this was answered automatically and
// how to get a person. Hiding it would be a small lie that costs
// exactly the trust the feature is meant to save time on - and the
// reopen trigger means "just reply" is true, not a brush-off.
const AUTO_FOOTER =
  "\n\nThis was answered automatically. If it did not help, just reply " +
  "here and a member of our team will pick it up.";

const client = new Anthropic();

function registerSupportAuto(app) {
  app.post("/api/support/auto-resolve", async (req, res) => {
    const { accessToken } = req.body ?? {};

    if (!accessToken) {
      return res.status(400).json({
        success: false,
        message: "accessToken is required.",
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

    // Staff only. This spends API credit and writes to customers.
    let userId = null;

    try {
      const { data, error } = await admin.auth.getUser(accessToken);

      if (error || !data?.user?.id) {
        return res.status(401).json({ success: false, message: "Not signed in." });
      }

      userId = data.user.id;
    } catch {
      return res.status(401).json({ success: false, message: "Not signed in." });
    }

    const { data: role } = await admin
      .from("user_roles")
      .select("role")
      .eq("user_id", userId)
      .maybeSingle();

    if (!role) {
      return res.status(403).json({ success: false, message: "Staff only." });
    }

    // ----------------------------------------------------------
    // PICK CANDIDATES
    // ----------------------------------------------------------
    //
    // Open, unassigned, not urgent. Unassigned matters: a ticket an
    // agent has taken is theirs, and having an assistant answer over
    // the top of someone mid-investigation is worse than answering
    // nothing.
    const { data: tickets, error: listErr } = await admin
      .from("support_tickets")
      .select("id, subject, body, category, priority, user_id")
      .eq("status", "open")
      .is("assigned_to", null)
      .neq("priority", "urgent")
      .order("created_at", { ascending: true })
      .limit(BATCH * 3);

    if (listErr) {
      return res.status(500).json({ success: false, message: listErr.message });
    }

    const resolved = [];
    const skipped = [];

    for (const ticket of (tickets ?? []).slice(0, BATCH * 3)) {
      if (resolved.length + skipped.length >= BATCH) break;

      const text = `${ticket.subject ?? ""} ${ticket.body ?? ""}`;

      // --- code-level blocks, before the model is ever called ---

      if (BLOCKED_CATEGORIES.has(ticket.category)) {
        skipped.push({ id: ticket.id, why: `category: ${ticket.category}` });
        continue;
      }

      if (TRIPWIRES.test(text)) {
        skipped.push({ id: ticket.id, why: "mentions money, safety or a person" });
        continue;
      }

      // A conversation already in progress is not a simple question,
      // and an assistant should never be the second voice in one.
      const { data: messages } = await admin
        .from("ticket_messages")
        .select("id, from_staff")
        .eq("ticket_id", ticket.id);

      if ((messages ?? []).length > 0) {
        skipped.push({ id: ticket.id, why: "already has replies" });
        continue;
      }

      // --- only now, the model ---

      let parsed = null;

      try {
        const response = await client.messages.parse({
          model: MODEL,
          max_tokens: MAX_TOKENS,
          system: SYSTEM_PROMPT,
          messages: [
            {
              role: "user",
              content: [
                `Category: ${ticket.category ?? "unknown"}`,
                `Subject: ${ticket.subject ?? ""}`,
                "",
                String(ticket.body ?? "").slice(0, 4000),
              ].join("\n"),
            },
          ],
          output_config: { format: zodOutputFormat(DecisionSchema) },
        });

        parsed = response.parsed_output;
      } catch (error) {
        console.error("auto-resolve model call failed:", error.message);
        skipped.push({ id: ticket.id, why: "assistant unavailable" });
        continue;
      }

      if (!parsed || !parsed.can_resolve || parsed.confidence !== "high") {
        skipped.push({
          id: ticket.id,
          why: parsed?.reason || "not confident",
        });
        continue;
      }

      if (!parsed.reply || parsed.reply.trim().length < 20) {
        skipped.push({ id: ticket.id, why: "reply too short to send" });
        continue;
      }

      // --- send it ---
      //
      // author_id null with from_staff true is what marks this as the
      // assistant rather than a person. Nothing else in the schema
      // distinguishes them, and the portal reads it to label the
      // message.
      const { error: msgErr } = await admin.from("ticket_messages").insert({
        ticket_id: ticket.id,
        author_id: null,
        body: parsed.reply.trim() + AUTO_FOOTER,
        from_staff: true,
        internal: false,
      });

      if (msgErr) {
        console.error("auto-resolve reply insert failed:", msgErr.message);
        skipped.push({ id: ticket.id, why: "could not post the reply" });
        continue;
      }

      // Resolved, not closed. Resolved is the state a traveller can
      // argue with; the reopen trigger puts it straight back to open if
      // they do.
      await admin
        .from("support_tickets")
        .update({ status: "resolved", updated_at: new Date().toISOString() })
        .eq("id", ticket.id);

      // An internal note so the agent who later opens this sees what
      // happened and why, without the traveller seeing any of it.
      await admin.from("ticket_messages").insert({
        ticket_id: ticket.id,
        author_id: null,
        body: `Auto-resolved by the assistant. ${parsed.reason}`,
        from_staff: true,
        internal: true,
      });

      resolved.push({ id: ticket.id, subject: ticket.subject });
    }

    console.log(
      `AUTO-RESOLVE: ${resolved.length} resolved, ${skipped.length} left for staff`
    );

    return res.json({
      success: true,
      resolved: resolved.length,
      skipped: skipped.length,
      details: { resolved, skipped },
    });
  });
}

module.exports = { registerSupportAuto };
