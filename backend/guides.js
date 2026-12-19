// ============================================================
// GUIDE BOOKING (12 Dec 2026)
// ============================================================
//
// A traveller books a guide for a full day or half a day, for one price
// for the whole group, and pays in the app (supabase/guides.sql has the
// tables and the rules). Built like a private package (packages.js):
// the server reads the price, Batasari keeps a commission, and the
// guide's share goes to his own Razorpay linked account.
//
// THE ONE DIFFERENCE FROM PACKAGES: THE GUIDE'S SHARE IS HELD
// -----------------------------------------------------------
// A package operator is paid at once. A guide is paid the day after the
// trip: travellers may cancel for a full refund up to 24 hours before
// (Lokesh, 12 Dec 2026), and a guide who cancels must refund in full,
// so until the day has passed the money may have to go back. Razorpay
// holds the transfer (on_hold_until) and releases it on its own - still
// no payout step here, and nothing for a person to remember.
//
// WHAT THE CLIENT IS NOT TRUSTED WITH
// -----------------------------------
// The app says which guide, which day, which half and how many people.
// The price, the commission and the amount come from the guides table.
//
// HALF A DAY TO 3 DAYS, A 3-DAY SAVING, TIPS (Lokesh, 14 Dec 2026)
// ----------------------------------------------------------------
// A guide is booked for half a day, or 1, 2 or 3 full days at his
// full-day price. 3 days take ₹50 off, or ₹100 for a Premium member
// (Lokesh: "50 to 100 was fine", Premium a little more), paid by
// Batasari out of its commission: the guide's share is never touched
// (guideSplit). A tip,
// if the traveller adds one, goes to the guide in full with his share;
// Batasari never takes any of it. Both are refunded with the booking.

const { createClient } = require("@supabase/supabase-js");

const { memoryLimiter, clientIp } = require("./rate-limit");
const { splitFor, indiaToday, MEMBER_DISCOUNT_PERCENT } = require("./packages.js");

// The publishable key is public by design (it is in every page of the
// website); with a traveller's own sign-in it asks the database as them.
const PUBLISHABLE_KEY =
  process.env.SUPABASE_PUBLISHABLE_KEY || "sb_publishable_d4IDrICpKPFSHUz0MaUnZg_jRrrPUht";

const SLOTS = ["full", "morning", "afternoon"];

/// When each kind of booking starts, India time. The guide and the
/// traveller agree the exact meeting time after booking; these are the
/// times the 24-hour rule is counted from, and the app shows them.
const START_HOUR = { full: 8, morning: 8, afternoon: 14 };

/// How long a slot is held while the traveller pays.
const HOLD_MINUTES = 20;

/// Bookings open from tomorrow (a guide needs notice) to six months out.
const MAX_DAYS_AHEAD = 180;

/// The longest booking, in days (Lokesh: "max 2 to 3 days").
const MAX_DAYS = 3;

/// Rupees off a 3-day booking, out of Batasari's commission.
const THREE_DAY_OFF = 50;
const THREE_DAY_OFF_MEMBER = 100;

/// The biggest tip one booking can carry, in rupees.
const MAX_TIP = 5000;

function admin() {
  return createClient(process.env.SUPABASE_URL, process.env.SUPABASE_SERVICE_ROLE_KEY);
}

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

/// When the booking starts, as a Date.
function startOf(day, slot) {
  const hour = String(START_HOUR[slot] ?? 8).padStart(2, "0");
  return new Date(`${day}T${hour}:00:00+05:30`);
}

/// Up to when a traveller may cancel for a full refund.
function freeCancelUntil(day, slot) {
  return new Date(startOf(day, slot).getTime() - 24 * 60 * 60 * 1000);
}

function travellerMayCancel(day, slot, now = new Date()) {
  return now.getTime() <= freeCancelUntil(day, slot).getTime();
}

/// When Razorpay pays the guide his share: noon India time the day
/// after the trip. Unix seconds.
function payoutAt(day) {
  return Math.floor(new Date(`${addDays(day, 1)}T12:00:00+05:30`).getTime() / 1000);
}

/// Why this day can't be booked, or null.
function dayProblem(day, now = new Date()) {
  if (typeof day !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(day)) return "Choose a day.";

  const parsed = new Date(`${day}T00:00:00Z`);
  if (Number.isNaN(parsed.getTime()) || parsed.toISOString().slice(0, 10) !== day) {
    return "Choose a day.";
  }

  const today = indiaToday(now);
  if (day <= today) return "Choose a day from tomorrow onwards.";
  if (day > addDays(today, MAX_DAYS_AHEAD)) return "Choose a day within the next six months.";

  return null;
}

/// The price for this kind of booking, or null when the guide doesn't
/// take it (no half-day price: full days only).
function priceFor(guide, slot) {
  if (slot === "full") return Number(guide.price_full_day);
  if (guide.price_half_day == null) return null;
  return Number(guide.price_half_day);
}

/// The money on a guide booking, in whole rupees. [price] is for one
/// day (or the half day). Premium's 2% and the 3-day saving both come out
/// of Batasari's commission, never more than all of it, so the guide's
/// share is the same whatever the traveller saves; the tip is all his.
/// commission + operator + tip === total, always. The supabase
/// browse_guides works out the 3-day saving the same way, for the app.
function guideSplit({ price, days = 1, commissionPercent, member = false, tip = 0 }) {
  const base = splitFor({
    price,
    commissionPercent,
    travellers: days,
    memberDiscountPercent: member ? MEMBER_DISCOUNT_PERCENT : 0,
  });
  const daysOff = member ? THREE_DAY_OFF_MEMBER : THREE_DAY_OFF;
  const daysDiscount = days === 3 ? Math.min(daysOff, base.commission) : 0;

  return {
    gross: base.gross,
    memberDiscount: base.discount,
    daysDiscount,
    discount: base.discount + daysDiscount,
    commission: base.commission - daysDiscount,
    operator: base.operator,
    tip,
    total: base.total - daysDiscount + tip,
  };
}

/// [days] after [day], minus one: the last day of a booking.
function lastDayOf(day, days) {
  return addDays(day, Math.max(1, days) - 1);
}

/// Refunds a guide booking in full and frees the slot. The guide's held
/// share comes back from his linked account with the refund
/// (reverse_all), which is why it is held until after the trip.
async function refundGuideBooking({ db, razorpay, booking, by, reason }) {
  if (!booking.payment_id) throw new Error("no payment on this booking");

  const refund = await razorpay.payments.refund(booking.payment_id, {
    amount: Math.round(Number(booking.total_amount) * 100),
    speed: "normal",
    reverse_all: 1,
    notes: { guideBookingId: String(booking.id), by, reason: String(reason ?? "").slice(0, 200) },
  });

  const { error } = await db.rpc("guide_release", {
    p_booking_id: booking.id,
    p_status: "refunded",
    p_by: by,
    p_reason: reason,
    p_refund_id: refund?.id ?? null,
  });

  if (error) throw error;

  if (booking.booking_id) {
    await db.from("bookings").update({ status: "refunded" }).eq("id", booking.booking_id);
  }

  return refund?.id ?? null;
}

function registerGuides(app, { razorpay, alertOwner = async () => {} }) {
  const ordersLimited = memoryLimiter(10 * 60 * 1000, 20);
  const cancelLimited = memoryLimiter(10 * 60 * 1000, 20);

  // ----------------------------------------------------------
  // CREATE ORDER
  // ----------------------------------------------------------

  app.post("/api/guides/create-order", async (req, res) => {
    if (ordersLimited(clientIp(req))) {
      return res.status(429).json({ success: false, message: "Too many tries. Please wait a few minutes." });
    }

    const { accessToken, guideId, day, slot, groupSize } = req.body ?? {};
    const group = Number(groupSize);
    // Older apps send neither: one day, no tip.
    const days = req.body?.days == null ? 1 : Number(req.body.days);
    const tip = req.body?.tip == null ? 0 : Number(req.body.tip);

    if (!accessToken || !guideId || !Number.isInteger(group) || group < 1 || group > 50) {
      return res.status(400).json({ success: false, message: "accessToken, guideId and groupSize are required." });
    }

    if (typeof guideId !== "string" || !/^[0-9a-f-]{36}$/i.test(guideId)) {
      return res.status(404).json({ success: false, message: "Guide not found." });
    }

    if (!SLOTS.includes(slot)) {
      return res.status(400).json({ success: false, message: "Choose a full day or a half day." });
    }

    if (!Number.isInteger(days) || days < 1 || days > MAX_DAYS) {
      return res.status(400).json({ success: false, message: "Choose half a day, or 1 to 3 days." });
    }

    if (slot !== "full" && days !== 1) {
      return res.status(400).json({ success: false, message: "A half day is one day. Choose full days for more." });
    }

    if (!Number.isInteger(tip) || tip < 0 || tip > MAX_TIP) {
      return res.status(400).json({ success: false, message: "A tip can be up to ₹5,000, in whole rupees." });
    }

    const problem = dayProblem(day);
    if (problem) return res.status(400).json({ success: false, message: problem });

    const lastDay = lastDayOf(day, days);
    if (dayProblem(lastDay)) {
      return res.status(400).json({ success: false, message: "Choose days within the next six months." });
    }

    if (!process.env.SUPABASE_URL || !process.env.SUPABASE_SERVICE_ROLE_KEY) {
      return res.status(500).json({ success: false, message: "Server is not configured." });
    }

    const db = admin();

    let userId = null;
    try {
      const { data, error } = await db.auth.getUser(accessToken);
      if (error || !data?.user?.id) return res.status(401).json({ success: false, message: "Sign in first." });
      userId = data.user.id;
    } catch {
      return res.status(401).json({ success: false, message: "Sign in first." });
    }

    const { data: guide, error: guideErr } = await db
      .from("guides")
      .select(
        "id, full_name, places, status, approved_at, max_group, price_full_day, price_half_day, " +
          "commission_percent, partner_id, partners!inner(status, category, razorpay_account_id)"
      )
      .eq("id", guideId)
      .maybeSingle();

    if (guideErr || !guide) {
      return res.status(404).json({ success: false, message: "Guide not found." });
    }

    if (
      guide.status !== "live" ||
      !guide.approved_at ||
      guide.partners?.status !== "approved" ||
      !["guide", "activity"].includes(guide.partners?.category)
    ) {
      return res.status(409).json({ success: false, message: "This guide can't be booked right now." });
    }

    const account = guide.partners?.razorpay_account_id;
    if (!account) {
      console.error("live guide with no payout account:", guide.id);
      return res.status(409).json({ success: false, message: "This guide can't be booked right now." });
    }

    if (group > guide.max_group) {
      return res.status(400).json({ success: false, message: `This guide takes up to ${guide.max_group} people.` });
    }

    const price = priceFor(guide, slot);
    if (price == null) {
      return res.status(400).json({ success: false, message: "This guide only takes full days." });
    }

    let member = false;
    try {
      const { data: tier } = await db.rpc("user_tier", { uid: userId });
      member = tier === "premium";
    } catch {
      member = false;
    }

    // One price for the whole group, for each day.
    const split = guideSplit({
      price,
      days,
      commissionPercent: guide.commission_percent,
      member,
      tip,
    });

    // Hold every day first, so two people can't both reach the payment.
    const { data: holdId, error: holdErr } = await db.rpc("guide_hold", {
      p_guide_id: guide.id,
      p_user_id: userId,
      p_day: day,
      p_slot: slot,
      p_group: group,
      p_guide_name: guide.full_name,
      p_price: price,
      p_total: split.total,
      p_commission: split.commission,
      p_operator: split.operator,
      p_discount: split.discount,
      p_minutes: HOLD_MINUTES,
      p_days: days,
      p_days_discount: split.daysDiscount,
      p_tip: split.tip,
    });

    if (holdErr || !holdId) {
      const message = /already booked|not free/.test(holdErr?.message ?? "")
        ? holdErr.message
        : "Could not hold this time. Please try again.";
      return res.status(409).json({ success: false, message });
    }

    try {
      const order = await razorpay.orders.create({
        amount: split.total * 100,
        currency: "INR",
        receipt: `guide_${Date.now()}`,
        transfers: [
          {
            account,
            // His share and the whole tip.
            amount: (split.operator + split.tip) * 100,
            currency: "INR",
            notes: { guideBookingId: String(holdId), day, days: String(days), slot, tip: String(split.tip) },
            // Paid to the guide the day after the last day (see the top).
            on_hold: true,
            on_hold_until: payoutAt(lastDay),
          },
        ],
        // Razorpay takes at most 15 notes; the first day is tripDate.
        notes: {
          kind: "guide",
          guideBookingId: String(holdId),
          guideId: String(guide.id),
          userId,
          days: String(days),
          slot,
          groupSize: String(group),
          total: String(split.total),
          commission: String(split.commission),
          operator: String(split.operator),
          tip: String(split.tip),
          discount: String(split.discount),
          // What fulfillPayment files on the bookings row.
          travellers: String(group),
          tripDate: day,
          destination: String((guide.places ?? [])[0] ?? "Guide").slice(0, 80),
        },
      });

      await db.rpc("guide_set_order", { p_booking_id: holdId, p_order_id: order.id });

      return res.status(201).json({
        success: true,
        orderId: order.id,
        keyId: process.env.RAZORPAY_KEY_ID,
        amount: order.amount,
        total: split.total,
        discount: split.discount,
        memberDiscount: split.memberDiscount,
        daysDiscount: split.daysDiscount,
        tip: split.tip,
        day,
        days,
        lastDay,
        slot,
        groupSize: group,
        guideName: String(guide.full_name).trim().split(/\s+/)[0],
        freeCancelUntil: freeCancelUntil(day, slot).toISOString(),
      });
    } catch (error) {
      console.error("guide order failed:", error?.error?.description ?? error.message);

      await db.rpc("guide_release", {
        p_booking_id: holdId,
        p_status: "cancelled",
        p_by: "system",
        p_reason: "The payment could not start.",
      });

      return res.status(502).json({ success: false, message: "Could not start the payment. Please try again." });
    }
  });

  // ----------------------------------------------------------
  // CANCEL
  // ----------------------------------------------------------
  // A traveller, up to 24 hours before the start; the guide (his owner
  // or manager) or Batasari's team, any time. Always a full refund.

  app.post("/api/guides/cancel", async (req, res) => {
    if (cancelLimited(clientIp(req))) {
      return res.status(429).json({ success: false, message: "Too many tries. Please wait a few minutes." });
    }

    const { accessToken, bookingId, reason } = req.body ?? {};

    if (!accessToken || typeof bookingId !== "string" || !/^[0-9a-f-]{36}$/i.test(bookingId)) {
      return res.status(400).json({ success: false, message: "accessToken and bookingId are required." });
    }

    if (!process.env.SUPABASE_URL || !process.env.SUPABASE_SERVICE_ROLE_KEY) {
      return res.status(500).json({ success: false, message: "Server is not configured." });
    }

    // Who is asking, decided by the database with their own sign-in.
    let role = null;
    try {
      const { data, error } = await asUser(accessToken).rpc("guide_cancel_role", { p_booking_id: bookingId });
      if (!error) role = data;
    } catch {
      role = null;
    }

    if (!role) return res.status(403).json({ success: false, message: "You can't cancel this booking." });

    const db = admin();
    const { data: booking } = await db
      .from("guide_bookings")
      .select("id, day, slot, status, total_amount, payment_id, booking_id")
      .eq("id", bookingId)
      .maybeSingle();

    if (!booking) return res.status(404).json({ success: false, message: "Booking not found." });

    if (booking.status !== "paid") {
      return res.status(409).json({ success: false, message: "This booking is not active." });
    }

    if (booking.day < indiaToday()) {
      return res.status(409).json({ success: false, message: "This trip has already happened." });
    }

    if (role === "traveller" && !travellerMayCancel(booking.day, booking.slot)) {
      return res.status(409).json({
        success: false,
        message: "Free cancellation ended 24 hours before the start. Call the guide if your plans changed.",
      });
    }

    const why = String(reason ?? "").trim().slice(0, 300) ||
      (role === "traveller" ? "Cancelled by the traveller." : "Cancelled by the guide.");

    try {
      const refundId = await refundGuideBooking({ db, razorpay, booking, by: role, reason: why });
      return res.json({ success: true, refunded: Number(booking.total_amount), refundId });
    } catch (error) {
      console.error("guide refund failed:", error?.error?.description ?? error.message, booking.id);

      await alertOwner({
        summary: "A guide booking could not be refunded",
        detail: `Booking: ${booking.id}\nPayment: ${booking.payment_id}\nAsked by: ${role}\nError: ${error?.error?.description ?? error.message}`,
        area: "payments",
        severity: "critical",
      });

      return res.status(502).json({
        success: false,
        message: "The refund could not start. Our team has been told and will sort it out.",
      });
    }
  });
}

/// Marks a guide booking paid after the payment is verified. Called
/// from fulfillPayment next to recordPackageBooking, inside its
/// try/catch: the money has moved, so a filing problem is never
/// reported as a failed payment. If the hold ran out and someone else
/// took the slot meanwhile, the traveller is refunded in full at once.
async function recordGuideBooking({ db, razorpay, order, paymentId, bookingRowId, alertOwner = async () => {} }) {
  const notes = order?.notes ?? {};
  if (notes.kind !== "guide") return null;

  const { data: result, error } = await db.rpc("guide_confirm", {
    p_order_id: order.id,
    p_payment_id: paymentId,
    p_booking_row: bookingRowId,
  });

  if (error) throw error;

  if (result === "paid" || result === "already") {
    console.log("GUIDE BOOKING RECORDED", notes.guideBookingId, paymentId, result);
    return result;
  }

  if (result === "conflict") {
    const { data: booking } = await db
      .from("guide_bookings")
      .select("id, total_amount, payment_id, booking_id")
      .eq("razorpay_order_id", order.id)
      .maybeSingle();

    try {
      await refundGuideBooking({
        db,
        razorpay,
        booking,
        by: "system",
        reason: "Someone else booked this time while you were paying. Full refund.",
      });
    } catch (e) {
      await alertOwner({
        summary: "A guide booking clashed and could not be refunded automatically",
        detail: `Order: ${order.id}\nPayment: ${paymentId}\nError: ${e?.error?.description ?? e.message}`,
        area: "payments",
        severity: "critical",
      });
    }

    return result;
  }

  throw new Error(`guide booking for order ${order.id}: ${result}`);
}

module.exports = {
  registerGuides,
  recordGuideBooking,
  refundGuideBooking,
  dayProblem,
  priceFor,
  guideSplit,
  lastDayOf,
  MAX_DAYS,
  THREE_DAY_OFF,
  THREE_DAY_OFF_MEMBER,
  MAX_TIP,
  startOf,
  freeCancelUntil,
  travellerMayCancel,
  payoutAt,
  START_HOUR,
};
