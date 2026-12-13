// ============================================================
// PACKAGE BOOKING
// ============================================================
//
// A traveller pays the full package price in the app. Batasari keeps a
// commission, the operator gets the rest, and the operator's share
// never passes through a Batasari account.
//
// AUTOMATIC, WITH NO STAFF STEP
// -----------------------------
// The split is declared when the Razorpay order is created, as a
// `transfers` array naming the operator's linked account. Razorpay
// executes it when the payment is captured. Nobody approves anything,
// nobody moves money afterwards, and there is no queue for a person to
// forget about.
//
// That is also the compliant shape. Collecting money on an operator's
// behalf and remitting it later is payment-aggregator activity that RBI
// licenses; Razorpay is licensed and Batasari is not, so the split
// belongs to Razorpay at settlement rather than to a payout job here.
//
// THE OPERATOR'S SHARE IS HELD UNTIL 2 DAYS AFTER THE TRIP
// --------------------------------------------------------
// Lokesh, 13 Dec 2026: an operator could take the money and not run the
// trip. So Razorpay holds the operator's share (on_hold_until) until
// noon, India time, 2 days after the trip's last day, and releases it on
// its own - still no payout step here. A traveller who reports a problem
// before then keeps it held until the team has heard both sides and
// decided (package-problems.js). The money stays with Razorpay
// throughout, never in a Batasari account.
//
// WHAT THE CLIENT IS NOT TRUSTED WITH
// -----------------------------------
// The price, the commission and therefore the amount charged are all
// read from the packages table here. The app sends a package id and a
// number of travellers and nothing else that touches money. An app
// that could name its own price could pay Rs 1 for a Rs 20,000 trip
// and unlock the operator's phone number.

const { createClient } = require("@supabase/supabase-js");

const { memoryLimiter, clientIp } = require("./rate-limit");

function admin() {
  return createClient(
    process.env.SUPABASE_URL,
    process.env.SUPABASE_SERVICE_ROLE_KEY
  );
}

/// Works out what a booking costs and how it divides.
///
/// Rupees in, paise out for Razorpay. Commission is rounded to the
/// rupee and the operator takes the remainder, so the two always sum
/// to the total exactly - the database has a constraint saying so, and
/// a rounding drift of one rupee would trip it on a real booking.
///
/// A Premium member pays [memberDiscountPercent] less. It comes out of
/// Batasari's commission - never the operator's share - so it is
/// capped at the commission: the operator gets the same either way.
/// `total` is what the traveller is charged; `gross` is the price
/// before the member discount.
function splitFor({ price, commissionPercent, travellers, memberDiscountPercent = 0 }) {
  const gross = Math.round(Number(price) * Number(travellers));
  const fullCommission = Math.round((gross * Number(commissionPercent)) / 100);
  const discount = Math.min(
    Math.round((gross * Number(memberDiscountPercent)) / 100),
    fullCommission
  );

  return {
    gross,
    discount,
    total: gross - discount,
    commission: fullCommission - discount,
    operator: gross - fullCommission,
  };
}

/// What Premium members get off a private package (Lokesh, 1 Nov 2026).
const MEMBER_DISCOUNT_PERCENT = 2;

/// Today's date in India, as YYYY-MM-DD.
function indiaToday(now = new Date()) {
  return new Date(now.getTime() + 5.5 * 60 * 60 * 1000).toISOString().slice(0, 10);
}

/// The date [days] after a YYYY-MM-DD date.
function addDays(isoDate, days) {
  const d = new Date(`${isoDate}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

/// Why a start date can't be booked, or null when it can. From
/// tomorrow (an operator needs at least a day to arrange a trip) to a
/// year ahead, and inside the package's own dates when it has them.
function travelDateProblem(travelDate, pkg, now = new Date()) {
  if (typeof travelDate !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(travelDate)) {
    return "Choose the day you want to start.";
  }

  const parsed = new Date(`${travelDate}T00:00:00Z`);

  if (Number.isNaN(parsed.getTime()) || parsed.toISOString().slice(0, 10) !== travelDate) {
    return "Choose the day you want to start.";
  }

  const today = indiaToday(now);

  if (travelDate <= today) return "Choose a day from tomorrow onwards.";
  if (travelDate > addDays(today, 365)) return "Choose a day within the next year.";

  if (pkg.available_from && travelDate < pkg.available_from) {
    return `This package runs from ${pkg.available_from}.`;
  }

  if (pkg.available_to && travelDate > pkg.available_to) {
    return `This package runs until ${pkg.available_to}.`;
  }

  return null;
}

/// When Razorpay releases the operator's share: noon, India time, 2 days
/// after the trip's last day. A trip of [days] days starting on
/// [travelDate] ends on travelDate + days - 1.
function payoutAt(travelDate, days) {
  const d = new Date(`${travelDate}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + Math.max(1, Number(days) || 1) + 1);
  const day = d.toISOString().slice(0, 10);
  return Math.floor(new Date(`${day}T12:00:00+05:30`).getTime() / 1000);
}

function registerPackages(app, { razorpay }) {
  // Each order is a Razorpay call; 20 in ten minutes is more than anyone
  // booking a trip needs.
  const ordersLimited = memoryLimiter(10 * 60 * 1000, 20);

  // ----------------------------------------------------------
  // CREATE ORDER
  // ----------------------------------------------------------

  app.post("/api/packages/create-order", async (req, res) => {
    if (ordersLimited(clientIp(req))) {
      return res.status(429).json({
        success: false,
        message: "Too many tries. Please wait a few minutes.",
      });
    }

    const { accessToken, packageId, travellers, travelDate } = req.body ?? {};

    const count = Number(travellers);

    // A whole number of people: 1.5 travellers would charge a fraction of
    // a seat and leave a booking the database can't record.
    if (!accessToken || !packageId || !Number.isInteger(count) || count < 1 || count > 100) {
      return res.status(400).json({
        success: false,
        message: "accessToken, packageId and travellers are required.",
      });
    }

    if (typeof packageId !== "string" || !/^[0-9a-f-]{36}$/i.test(packageId)) {
      return res.status(400).json({ success: false, message: "Package not found." });
    }

    if (!process.env.SUPABASE_URL || !process.env.SUPABASE_SERVICE_ROLE_KEY) {
      return res.status(500).json({
        success: false,
        message: "Server is not configured.",
      });
    }

    const db = admin();

    // Who is buying. Verified against Supabase, never taken from the
    // request body.
    let userId = null;

    try {
      const { data, error } = await db.auth.getUser(accessToken);

      if (error || !data?.user?.id) {
        return res.status(401).json({ success: false, message: "Sign in first." });
      }

      userId = data.user.id;
    } catch {
      return res.status(401).json({ success: false, message: "Sign in first." });
    }

    // The package, and the operator's payout account. Read with
    // service_role so the price comes from the table rather than
    // from anything the client said.
    const { data: pkg, error: pkgErr } = await db
      .from("packages")
      .select(
        "id, title, destination, price, commission_percent, status, max_travellers, days, " +
          "available_from, available_to, public_at, " +
          "partner_id, partners!inner(status, category, razorpay_account_id)"
      )
      .eq("id", packageId)
      .maybeSingle();

    if (pkgErr || !pkg) {
      return res.status(404).json({ success: false, message: "Package not found." });
    }

    if (
      pkg.status !== "live" ||
      pkg.partners?.status !== "approved" ||
      pkg.partners?.category !== "package"
    ) {
      return res.status(409).json({
        success: false,
        message: "This package is not available for booking.",
      });
    }

    const dateProblem = travelDateProblem(travelDate, pkg);

    if (dateProblem) {
      return res.status(400).json({ success: false, message: dateProblem });
    }

    if (pkg.max_travellers && count > pkg.max_travellers) {
      return res.status(400).json({
        success: false,
        message: `This package takes at most ${pkg.max_travellers} travellers.`,
      });
    }

    const operatorAccount = pkg.partners?.razorpay_account_id;

    // The database trigger should already prevent a live package
    // without a payout account, so reaching here means something got
    // past it. Refusing is the only safe answer: taking the money
    // would leave Batasari holding the operator's share with no
    // compliant way to pass it on.
    if (!operatorAccount) {
      console.error("live package with no payout account:", pkg.id);

      return res.status(409).json({
        success: false,
        message: "This package cannot be booked right now.",
      });
    }

    // Premium, from the subscriptions table - the same rule as everywhere
    // else (user_tier, with its 2 days to renew). A failed lookup is
    // treated as free: the traveller pays the listed price.
    let member = false;

    try {
      const { data: tier } = await db.rpc("user_tier", { uid: userId });
      member = tier === "premium";
    } catch {
      member = false;
    }

    // A new package's first day is members-only (browse_packages hides it
    // from everyone else; this stops a direct order).
    if (pkg.public_at && new Date(pkg.public_at) > new Date() && !member) {
      return res.status(409).json({
        success: false,
        message: "Premium members get this package first. It opens to everyone soon.",
      });
    }

    const split = splitFor({
      price: pkg.price,
      commissionPercent: pkg.commission_percent,
      travellers: count,
      memberDiscountPercent: member ? MEMBER_DISCOUNT_PERCENT : 0,
    });

    try {
      const order = await razorpay.orders.create({
        amount: split.total * 100,
        currency: "INR",
        receipt: `pkg_${Date.now()}`,

        // Razorpay Route. The operator's share is moved to their own
        // linked account when this payment is captured - automatically,
        // with no payout step on our side - and held there until 2 days
        // after the trip (see the top of this file).
        transfers: [
          {
            account: operatorAccount,
            amount: split.operator * 100,
            currency: "INR",
            notes: { packageId: String(pkg.id), travellers: String(count) },
            // Released by Razorpay on its own, 2 days after the trip.
            on_hold: true,
            on_hold_until: payoutAt(travelDate, pkg.days),
          },
        ],

        // Read back at verify time. Stamped by Razorpay at creation and
        // unrewritable afterwards, so the booking is built from these
        // rather than from whatever the verify request carries.
        notes: {
          kind: "package",
          packageId: String(pkg.id),
          userId,
          travellers: String(count),
          total: String(split.total),
          commission: String(split.commission),
          operator: String(split.operator),
          discount: String(split.discount),
          packageTitle: String(pkg.title ?? "").slice(0, 60),
          priceAtBooking: String(pkg.price),
          travelDate,
          // What fulfillPayment files on the bookings row.
          tripDate: travelDate,
          destination: String(pkg.destination ?? "").slice(0, 80),
        },
      });

      return res.status(201).json({
        success: true,
        orderId: order.id,
        keyId: process.env.RAZORPAY_KEY_ID,
        amount: order.amount,
        // Shown to the traveller. The commission is deliberately not
        // here - they pay one price, and the division is between
        // Batasari and the operator.
        total: split.total,
        // What Premium took off (0 for everyone else).
        discount: split.discount,
        travellers: count,
        travelDate,
        packageTitle: pkg.title,
      });
    } catch (error) {
      console.error("package order failed:", error?.error?.description ?? error.message);

      return res.status(502).json({
        success: false,
        message: "Could not start the payment. Please try again.",
      });
    }
  });
}

/// Writes the package booking after a payment is verified.
///
/// Called from the payment verify route, inside its own try/catch, for
/// the same reason the bus booking write is: by this point the money
/// has moved. A failure to file the paperwork must never be reported
/// as a failed payment, because that invites a second attempt and a
/// second charge.
///
/// Everything comes from the Razorpay order's notes, stamped at
/// creation - not from the verify request.
async function recordPackageBooking({ db, order, paymentId, bookingRowId }) {
  const notes = order?.notes ?? {};

  if (notes.kind !== "package") return null;

  // Idempotent: Razorpay's client callback can fire more than once, and
  // two rows would mean two bookings for one payment.
  const { data: existing } = await db
    .from("package_bookings")
    .select("id")
    .eq("booking_id", bookingRowId)
    .maybeSingle();

  if (existing) return existing.id;

  const { data: inserted, error } = await db
    .from("package_bookings")
    .insert({
      package_id: notes.packageId,
      user_id: notes.userId,
      travellers: Number(notes.travellers),

      package_title: notes.packageTitle || "Package",
      price_at_booking: Number(notes.priceAtBooking),
      travel_date: /^\d{4}-\d{2}-\d{2}$/.test(notes.travelDate || "") ? notes.travelDate : null,

      total_amount: Number(notes.total),
      commission_amount: Number(notes.commission),
      operator_amount: Number(notes.operator),
      discount_amount: Number(notes.discount || 0),

      // Paid, so the operator's contact details unlock immediately -
      // that is what the traveller just bought.
      status: "paid",

      booking_id: bookingRowId,
    })
    .select("id")
    .single();

  if (error) throw error;

  console.log("PACKAGE BOOKING RECORDED", inserted.id, paymentId);

  return inserted.id;
}

module.exports = {
  registerPackages,
  payoutAt,
  recordPackageBooking,
  splitFor,
  travelDateProblem,
  indiaToday,
  MEMBER_DISCOUNT_PERCENT,
};
