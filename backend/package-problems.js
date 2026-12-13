// ============================================================
// PACKAGE PROBLEMS (13 Dec 2026)
// ============================================================
//
// Lokesh: "if the private do like fraud what if someone complains in the
// app" ... "hold the operator's share until 2 days after the trip ends
// ... yes this is exactly checking them both of the issues of the
// either sides".
//
// 1. Razorpay holds the operator's share until 2 days after the trip
//    (packages.js, payoutAt).
// 2. A traveller reports a problem from the app. If the share hasn't
//    been paid out yet, it is held until the team decides; the operator
//    is emailed and asked for their side; Lokesh is told at once.
// 3. The operator gives their side in the partner portal.
// 4. An admin reads both sides in the staff portal and decides: pay the
//    operator, refund the traveller in full, or refund part of it from
//    the operator's share. Both sides get the decision and the reason.
//
// The money never passes through a Batasari account: holding,
// releasing, reversing and refunding are all Razorpay calls on the
// payment and its transfer. Tables and rules: supabase/package_problems.sql.

const { createClient } = require("@supabase/supabase-js");

const { memoryLimiter, clientIp } = require("./rate-limit");
const { serviceClient, verifyStaff, logStaff, alertOwner } = require("./alerts.js");
const { tellOwner } = require("./owner-notify.js");
const { indiaToday } = require("./packages.js");

const PUBLISHABLE_KEY =
  process.env.SUPABASE_PUBLISHABLE_KEY || "sb_publishable_d4IDrICpKPFSHUz0MaUnZg_jRrrPUht";

const FROM = "Batasari <team@mail.batasariapp.com>";
const REPLY_TO = "support@batasariapp.com";
const PARTNER_PORTAL = "https://partners.batasariapp.com";

/// What the traveller can choose in the app, and how it reads to people.
const REASONS = {
  no_response: "The operator doesn't answer",
  not_run: "The trip didn't happen",
  different: "The trip was very different from what was promised",
  safety: "Something unsafe happened",
  other: "Something else",
};

/// A problem can be reported until this many days after the trip's
/// last day. The share is paid out 2 days after it, so a later report
/// is still heard, but the money is no longer held.
const REPORT_DAYS_AFTER = 30;

function asUser(accessToken) {
  return createClient(process.env.SUPABASE_URL, PUBLISHABLE_KEY, {
    global: { headers: { Authorization: `Bearer ${accessToken}` } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
}

function addDays(isoDate, days) {
  const d = new Date(`${isoDate}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

/// The last day a problem can be reported for this booking.
function lastReportDay(travelDate, days, bookedAt) {
  const start = travelDate || String(bookedAt || "").slice(0, 10);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(start)) return null;
  return addDays(start, Math.max(1, Number(days) || 1) - 1 + REPORT_DAYS_AFTER);
}

function rupees(n) {
  return `Rs ${Number(n || 0).toLocaleString("en-IN", { maximumFractionDigits: 2 })}`;
}

function dayText(isoDate) {
  if (!isoDate) return "no date";
  return new Date(`${isoDate}T00:00:00Z`).toLocaleDateString("en-IN", {
    day: "numeric", month: "short", year: "numeric", timeZone: "UTC",
  });
}

async function sendMail({ to, subject, text, key }) {
  const apiKey = (process.env.RESEND_API_KEY || "").trim();
  if (!apiKey || !to) return false;
  try {
    const r = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${apiKey}`,
        "Content-Type": "application/json",
        "Idempotency-Key": key,
      },
      body: JSON.stringify({ from: FROM, to: [to], reply_to: REPLY_TO, subject, text }),
    });
    if (!r.ok) console.error("[package-problems] email failed:", r.status);
    return r.ok;
  } catch (e) {
    console.error("[package-problems] email failed:", e.message);
    return false;
  }
}

/// The operator's transfer on this payment (a package payment has one).
async function findTransfer(razorpay, paymentId) {
  const list = await razorpay.payments.fetchTransfer(paymentId);
  const items = Array.isArray(list?.items) ? list.items : [];
  return items[0] ?? null;
}

/// Paid out to the operator's bank: nothing left to hold or take back
/// without the operator.
function paidOut(transfer) {
  return transfer?.settlement_status === "settled";
}

/// Everything about one booking the three routes need. Null if missing.
async function loadBooking(db, bookingId) {
  const { data: b } = await db
    .from("package_bookings")
    .select("id, user_id, package_id, package_title, travellers, travel_date, total_amount, " +
      "commission_amount, operator_amount, status, booking_id, created_at")
    .eq("id", bookingId)
    .maybeSingle();
  if (!b) return null;

  const [{ data: pkg }, { data: pay }] = await Promise.all([
    db.from("packages").select("id, days, partner_id").eq("id", b.package_id).maybeSingle(),
    b.booking_id
      ? db.from("bookings").select("reference, provider_payment_id").eq("id", b.booking_id).maybeSingle()
      : Promise.resolve({ data: null }),
  ]);

  const { data: partner } = pkg?.partner_id
    ? await db.from("partners").select("id, legal_name, display_name, contact_email").eq("id", pkg.partner_id).maybeSingle()
    : { data: null };

  return {
    ...b,
    days: pkg?.days ?? 1,
    partner_id: pkg?.partner_id ?? null,
    reference: pay?.reference || `package ${String(b.id).slice(0, 8).toUpperCase()}`,
    payment_id: pay?.provider_payment_id ?? null,
    operator_name: String(partner?.display_name || partner?.legal_name || "the operator").trim(),
    operator_email: partner?.contact_email ?? null,
  };
}

async function traveller(db, userId) {
  const [{ data: profile }, { data: user }] = await Promise.all([
    db.from("profiles").select("full_name").eq("id", userId).maybeSingle(),
    db.auth.admin.getUserById(userId),
  ]);
  return {
    name: String(profile?.full_name || "").trim().split(/\s+/)[0] || "there",
    fullName: String(profile?.full_name || "Traveller").trim(),
    email: user?.user?.email ?? null,
  };
}

// ------------------------------------------------------------
// 2. THE TRAVELLER REPORTS
// ------------------------------------------------------------

async function reportProblem({ db, razorpay, userId, bookingId, reason, details, now = new Date(), tell = tellOwner, mail = sendMail }) {
  if (!REASONS[reason]) return { status: 400, message: "Choose what went wrong." };
  const text = String(details ?? "").trim();
  if (text.length < 10) return { status: 400, message: "Tell us a little more: at least a sentence." };
  if (text.length > 2000) return { status: 400, message: "Please keep it under 2,000 characters." };

  const b = await loadBooking(db, bookingId);
  if (!b || b.user_id !== userId) return { status: 404, message: "Booking not found." };
  if (!["paid", "completed"].includes(b.status)) {
    return { status: 409, message: "Only a paid booking can have a problem reported." };
  }

  const last = lastReportDay(b.travel_date, b.days, b.created_at);
  if (last && indiaToday(now) > last) {
    return { status: 409, message: "It's too late to report a problem for this trip here. Write to us from Help & Support." };
  }

  const { data: existing } = await db.from("package_problems").select("id").eq("booking_id", b.id).maybeSingle();
  if (existing) return { status: 409, message: "You've already reported a problem with this booking. Our team is on it." };

  // Keep the operator's share held while the team looks.
  let held = false;
  let holdTrouble = null;
  if (b.payment_id) {
    try {
      const t = await findTransfer(razorpay, b.payment_id);
      if (t && !paidOut(t)) {
        // No on_hold_until: held until someone releases it.
        await razorpay.transfers.edit(t.id, { on_hold: 1 });
        held = true;
      } else if (!t) {
        holdTrouble = "Razorpay shows no transfer to the operator on this payment.";
      }
    } catch (e) {
      holdTrouble = `Razorpay refused to hold the payout: ${e?.error?.description ?? e.message}`;
    }
  } else {
    holdTrouble = "This booking has no payment on file.";
  }

  const { data: row, error } = await db
    .from("package_problems")
    .insert({
      booking_id: b.id,
      user_id: userId,
      partner_id: b.partner_id,
      reason,
      details: text,
      payout_held: held,
    })
    .select("id")
    .single();
  if (error) {
    // The unique booking_id: a second tap that raced the first.
    if (error.code === "23505") {
      return { status: 409, message: "You've already reported a problem with this booking. Our team is on it." };
    }
    throw new Error(error.message);
  }

  const who = await traveller(db, userId);
  const moneyLine = held
    ? `The operator's share (${rupees(b.operator_amount)}) is on hold until you decide.`
    : holdTrouble
      ? `Could not hold the operator's share: ${holdTrouble} Hold it by hand in the Razorpay dashboard if it isn't paid out yet.`
      : `The operator's share (${rupees(b.operator_amount)}) was already paid out to them.`;

  await tell(db, {
    subject: "Batasari: a traveller reported a problem with a package",
    text: [
      `${who.fullName} reported a problem with ${b.reference}: ${b.package_title}, starting ${dayText(b.travel_date)}, ` +
        `${b.travellers} traveller${b.travellers === 1 ? "" : "s"}, paid ${rupees(b.total_amount)}.`,
      "",
      `Operator: ${b.operator_name}`,
      `What went wrong: ${REASONS[reason]}`,
      `In their words: "${text}"`,
      "",
      moneyLine,
      "The operator has been asked for their side. Decide in the staff portal (Partners, Package problems) once you've read both.",
      "",
      "Staff portal: https://staff.batasariapp.com",
    ].join("\n"),
    count: 1,
    tag: `package-problem-${row.id}`,
  });

  if (b.operator_email) {
    await mail({
      to: b.operator_email,
      subject: `A traveller reported a problem with ${b.reference}`,
      key: `package-problem-operator-${row.id}`,
      text: [
        `Hello ${b.operator_name},`,
        "",
        `A traveller reported a problem with booking ${b.reference} (${b.package_title}, starting ${dayText(b.travel_date)}).`,
        `What they said went wrong: ${REASONS[reason]}.`,
        "",
        held
          ? "Your share for this booking is on hold until our team decides. Nothing has been taken from you."
          : "Our team is looking into it.",
        "",
        `Please give your side within 3 days: open the partner portal, Bookings, and write what happened, or reply to this email. ${PARTNER_PORTAL}`,
        "Our team reads both sides before deciding.",
        "",
        "The Batasari team",
      ].join("\n"),
    });
  }

  if (who.email) {
    await mail({
      to: who.email,
      subject: `We've got your report about ${b.reference}`,
      key: `package-problem-traveller-${row.id}`,
      text: [
        `Hi ${who.name},`,
        "",
        `Thanks for telling us about the problem with ${b.package_title} (${b.reference}).`,
        held
          ? "The operator hasn't been paid for this booking, and won't be while our team looks into it."
          : "Our team is looking into it.",
        "We've asked the operator for their side. We'll read both and email you our decision, usually within 3 days.",
        "",
        "If you have anything to add, like screenshots or messages, reply to this email.",
        "",
        "The Batasari team",
      ].join("\n"),
    });
  }

  return { status: 201, id: row.id, held };
}

// ------------------------------------------------------------
// 3. THE OPERATOR'S SIDE
// ------------------------------------------------------------

async function operatorSide({ db, userDb, problemId, side, tell = tellOwner }) {
  const text = String(side ?? "").trim();
  if (text.length < 10) return { status: 400, message: "Write at least a sentence." };
  if (text.length > 2000) return { status: 400, message: "Please keep it under 2,000 characters." };

  // As the operator: the database checks it's their booking and still open.
  const { error } = await userDb.rpc("partner_package_problem_side", { p_problem: problemId, p_side: text });
  if (error) return { status: 409, message: error.message };

  const { data: p } = await db.from("package_problems").select("id, booking_id").eq("id", problemId).maybeSingle();
  const b = p ? await loadBooking(db, p.booking_id) : null;

  await tell(db, {
    subject: "Batasari: an operator gave their side on a package problem",
    text: [
      `${b?.operator_name ?? "The operator"} replied about ${b?.reference ?? "a package booking"}:`,
      "",
      `"${text}"`,
      "",
      "You can decide now in the staff portal (Partners, Package problems).",
      "Staff portal: https://staff.batasariapp.com",
    ].join("\n"),
    count: 1,
    tag: `package-problem-${problemId}`,
  });

  return { status: 200 };
}

// ------------------------------------------------------------
// 4. THE DECISION
// ------------------------------------------------------------

const DECISIONS = ["pay", "refund_full", "refund_part"];

async function decide({ db, razorpay, staff, problemId, decision, amount, note, mail = sendMail }) {
  if (!DECISIONS.includes(decision)) return { status: 400, message: "Unknown decision." };
  const why = String(note ?? "").trim();
  if (why.length < 5) return { status: 400, message: "Write the reason: both sides see it." };
  if (why.length > 600) return { status: 400, message: "Keep the reason under 600 characters." };

  const { data: p } = await db
    .from("package_problems")
    .select("id, booking_id, user_id, status, decided_at")
    .eq("id", problemId)
    .maybeSingle();
  if (!p) return { status: 404, message: "Problem not found." };
  if (p.status !== "open" || p.decided_at) return { status: 409, message: "This problem was already decided." };

  const b = await loadBooking(db, p.booking_id);
  if (!b?.payment_id) return { status: 409, message: "This booking has no payment on file: refund it in the Razorpay dashboard." };

  let part = null;
  if (decision === "refund_part") {
    part = Math.round(Number(amount) * 100) / 100;
    if (!(part >= 1) || part > Number(b.operator_amount)) {
      return { status: 400, message: `A part refund comes from the operator's share: between Rs 1 and ${rupees(b.operator_amount)}.` };
    }
  }

  // Claimed first, so two clicks can't move money twice.
  const { data: claimed } = await db
    .from("package_problems")
    .update({ decided_by: staff.id, decided_at: new Date().toISOString() })
    .eq("id", p.id)
    .eq("status", "open")
    .is("decided_at", null)
    .select("id");
  if (!claimed?.length) return { status: 409, message: "This problem was already decided." };

  const unclaim = () => db.from("package_problems").update({ decided_by: null, decided_at: null }).eq("id", p.id);
  const refusal = (e) => e?.error?.description ?? e?.message ?? "unknown error";

  let status;
  let refundId = null;
  let refunded = 0;

  try {
    const t = await findTransfer(razorpay, b.payment_id);

    if (decision === "pay") {
      if (t && !paidOut(t)) await razorpay.transfers.edit(t.id, { on_hold: 0 });
      status = "paid_operator";
    } else if (decision === "refund_full") {
      const r = await razorpay.payments.refund(b.payment_id, {
        amount: Math.round(Number(b.total_amount) * 100),
        speed: "normal",
        reverse_all: 1,
        notes: { packageProblem: String(p.id), by: "staff" },
      });
      refundId = r?.id ?? null;
      refunded = Number(b.total_amount);
      status = "refunded_full";
    } else {
      if (!t) throw new Error("Razorpay shows no transfer to the operator on this payment.");
      if (paidOut(t)) throw new Error("The operator's share was already paid out, so it can't be taken back here.");
      await razorpay.transfers.reverse(t.id, { amount: Math.round(part * 100) });
      try {
        const r = await razorpay.payments.refund(b.payment_id, {
          amount: Math.round(part * 100),
          speed: "normal",
          notes: { packageProblem: String(p.id), by: "staff" },
        });
        refundId = r?.id ?? null;
      } catch (e) {
        // The money came back from the operator but didn't reach the
        // traveller: it's in Batasari's Razorpay balance now.
        await alertOwner({
          summary: "Package part refund: taken back from the operator but not refunded",
          detail: `Problem ${p.id}, payment ${b.payment_id}, ${rupees(part)}. Razorpay said: ${refusal(e)}. ` +
            "Refund this amount to the traveller in the Razorpay dashboard.",
          area: "payments",
          severity: "critical",
        });
        throw new Error(`${rupees(part)} came back from the operator, but the refund failed (${refusal(e)}). ` +
          "Refund it in the Razorpay dashboard; you've been emailed the details.");
      }
      // The rest of the share goes to the operator now.
      await razorpay.transfers.edit(t.id, { on_hold: 0 });
      refunded = part;
      status = "refunded_part";
    }
  } catch (e) {
    await unclaim();
    return { status: 502, message: `Razorpay: ${refusal(e)}` };
  }

  await db.from("package_problems").update({
    status,
    refund_amount: refunded || null,
    refund_id: refundId,
    decision_note: why,
  }).eq("id", p.id);

  if (status === "refunded_full") {
    await db.from("package_bookings").update({ status: "refunded" }).eq("id", b.id);
    if (b.booking_id) await db.from("bookings").update({ status: "refunded" }).eq("id", b.booking_id);
  }

  await logStaff(db, staff.id, `package problem decided: ${status}`, p.user_id, p.id, why.slice(0, 200));

  const who = await traveller(db, p.user_id);
  const forTraveller = {
    paid_operator: "We've looked at both sides and decided the operator should be paid for this booking, so there's no refund.",
    refunded_full: `We've looked at both sides and are refunding you in full: ${rupees(refunded)}. It goes back to the way you paid, usually within 5 to 7 working days.`,
    refunded_part: `We've looked at both sides and are refunding you ${rupees(refunded)}. It goes back to the way you paid, usually within 5 to 7 working days.`,
  }[status];
  const forOperator = {
    paid_operator: "We've looked at both sides and decided you should be paid. Your share is released to you now.",
    refunded_full: "We've looked at both sides and refunded the traveller in full, so there's no payment to you for this booking.",
    refunded_part: `We've looked at both sides and refunded the traveller ${rupees(refunded)} from your share. The rest of your share is released to you now.`,
  }[status];

  if (who.email) {
    await mail({
      to: who.email,
      subject: `Our decision about ${b.reference}`,
      key: `package-problem-decision-traveller-${p.id}`,
      text: [`Hi ${who.name},`, "", forTraveller, "", `Why: ${why}`, "", "The Batasari team"].join("\n"),
    });
  }
  if (b.operator_email) {
    await mail({
      to: b.operator_email,
      subject: `Our decision about ${b.reference}`,
      key: `package-problem-decision-operator-${p.id}`,
      text: [`Hello ${b.operator_name},`, "", forOperator, "", `Why: ${why}`, "", "The Batasari team"].join("\n"),
    });
  }

  return { status: 200, outcome: status, refunded };
}

// ------------------------------------------------------------
// ROUTES
// ------------------------------------------------------------

function registerPackageProblems(app, { razorpay }) {
  const limited = memoryLimiter(10 * 60 * 1000, 10);

  async function userFrom(db, token) {
    if (!token) return null;
    try {
      const { data, error } = await db.auth.getUser(token);
      return error ? null : data?.user?.id ?? null;
    } catch {
      return null;
    }
  }

  // The traveller, from the app.
  app.post("/api/packages/report-problem", async (req, res) => {
    if (limited(clientIp(req))) {
      return res.status(429).json({ success: false, message: "Too many tries. Please wait a few minutes." });
    }
    const db = serviceClient();
    if (!db) return res.status(500).json({ success: false, message: "Server not configured." });

    const { accessToken, bookingId, reason, details } = req.body ?? {};
    const userId = await userFrom(db, accessToken);
    if (!userId) return res.status(401).json({ success: false, message: "Sign in first." });
    if (typeof bookingId !== "string" || !/^[0-9a-f-]{36}$/i.test(bookingId)) {
      return res.status(404).json({ success: false, message: "Booking not found." });
    }

    try {
      const r = await reportProblem({ db, razorpay, userId, bookingId, reason, details });
      return res.status(r.status).json({ success: r.status < 300, message: r.message, held: r.held });
    } catch (e) {
      console.error("[package-problems] report failed:", e.message);
      return res.status(500).json({ success: false, message: "Could not send your report. Please try again." });
    }
  });

  // The operator, from the partner portal.
  app.post("/api/partners/package-problem-side", async (req, res) => {
    if (limited(clientIp(req))) {
      return res.status(429).json({ success: false, message: "Too many tries. Please wait a few minutes." });
    }
    const db = serviceClient();
    if (!db) return res.status(500).json({ success: false, message: "Server not configured." });

    const { accessToken, problemId, side } = req.body ?? {};
    if (!(await userFrom(db, accessToken))) return res.status(401).json({ success: false, message: "Sign in first." });
    if (typeof problemId !== "string" || !/^[0-9a-f-]{36}$/i.test(problemId)) {
      return res.status(404).json({ success: false, message: "Not found." });
    }

    try {
      const r = await operatorSide({ db, userDb: asUser(accessToken), problemId, side });
      return res.status(r.status).json({ success: r.status < 300, message: r.message });
    } catch (e) {
      console.error("[package-problems] side failed:", e.message);
      return res.status(500).json({ success: false, message: "Could not send. Please try again." });
    }
  });

  // An admin, from the staff portal. Money moves: admins only.
  app.post("/api/staff/package-problems/decide", async (req, res) => {
    const db = serviceClient();
    if (!db) return res.status(500).json({ success: false, message: "Server not configured." });

    const { accessToken, problemId, decision, amount, note } = req.body ?? {};
    const staff = await verifyStaff(db, accessToken);
    if (!staff || staff.role !== "admin") {
      return res.status(403).json({ success: false, message: "Only an admin can decide a package problem." });
    }

    try {
      const r = await decide({ db, razorpay, staff, problemId, decision, amount, note });
      return res.status(r.status).json({ success: r.status < 300, message: r.message, outcome: r.outcome, refunded: r.refunded });
    } catch (e) {
      console.error("[package-problems] decide failed:", e.message);
      return res.status(500).json({ success: false, message: "Something went wrong. Check Razorpay before trying again." });
    }
  });
}

module.exports = {
  registerPackageProblems,
  REASONS,
  _reportProblem: reportProblem,
  _operatorSide: operatorSide,
  _decide: decide,
  _lastReportDay: lastReportDay,
};
