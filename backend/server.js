const crypto = require("crypto");
const express = require("express");
const cors = require("cors");
const Razorpay = require ("razorpay")

// validatePaymentVerification is NOT exposed as a static on the
// Razorpay class (only validateWebhookSignature is) - it lives in
// the utils module. Calling Razorpay.validatePaymentVerification
// throws "is not a function".
const {
  validatePaymentVerification,
} = require("razorpay/dist/utils/razorpay-utils");

require("dotenv").config();
const app = express();

const { resolveLocation } = require("./providers/locationCodes");
const { hubFor, hubHeader, point } = require("./providers/transportHubs");
const railradar = require("./providers/railradar");
const flightProvider = require("./providers/flight");
const zuelpay = require("./providers/bus/zuelpay");
const { memoryLimiter, clientIp, overSharedLimit } = require("./rate-limit");

// A fresh train or flight lookup spends a free provider's small monthly
// allowance. One address may start 40 in 10 minutes; saved answers never
// count (as Near you, security review 24 Oct 2026).
const fareLookupLimited = memoryLimiter(10 * 60 * 1000, 40);

// RailRadar's own allowance, shared by every server copy and every
// traveller: asked before each call. Batasari is on its free plan
// (Lokesh, 25 Oct 2026): 10 a minute, 100 a month - so 8 and 3 a day.
// The paid plan would be 25 and 900. Over it, trains still list when
// their timetable is kept; fares wait, and the app offers the train
// sites (ixigo, ConfirmTkt, RailYatri, erail) instead.
const RAILRADAR_PER_MINUTE = Number(process.env.RAILRADAR_PER_MINUTE) || 8;
const RAILRADAR_PER_DAY = Number(process.env.RAILRADAR_PER_DAY) || 3;

// A route's train timetable changes rarely: kept a week. A train's fare
// for a class: three days.
const TRAIN_LIST_KEEP_MS = 7 * 24 * 60 * 60 * 1000;
const TRAIN_FARE_KEEP_MS = 3 * 24 * 60 * 60 * 1000;

const WEEKDAYS = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"];

/// The trains that run on [date] ("2026-11-06"): those whose days
/// include its weekday, and any whose days aren't known.
function runningOn(trains, date) {
  const day = WEEKDAYS[new Date(`${date}T12:00:00Z`).getUTCDay()];

  return trains.filter((t) => !Array.isArray(t.runDays) || !t.runDays.length || t.runDays.includes(day));
}

async function railradarBudget() {
  return (
    !(await overSharedLimit(supabaseAdmin, "railradar:minute", RAILRADAR_PER_MINUTE, 60)) &&
    !(await overSharedLimit(supabaseAdmin, "railradar:day", RAILRADAR_PER_DAY, 24 * 60 * 60))
  );
}
// ============================================================
// RAZORPAY
// ============================================================

// Keys pasted into a dashboard or piped into a CLI can pick up a stray
// newline or space - invisible, and enough for Razorpay to answer
// every request with "Authentication failed". Key ids and secrets
// never contain whitespace, so it is stripped once, here.
for (const name of ["RAZORPAY_KEY_ID", "RAZORPAY_KEY_SECRET"]) {
  if (process.env[name]) {
    process.env[name] = process.env[name].replace(/\s+/g, "");
  }
}

// Which mode only - never the keys, nor anything about the secret - so
// a test key left in production shows up in the logs.
{
  const keyId = String(process.env.RAZORPAY_KEY_ID || "");
  const mode = keyId.startsWith("rzp_live_") ? "live"
    : keyId.startsWith("rzp_test_") ? "test"
    : keyId ? "unrecognised key" : "no key";

  console.log("Razorpay mode:", mode);
}

// Fail fast with a clear message. Without this, the Razorpay
// constructor throws "`key_id` or `oauthToken` is mandatory",
// which never mentions the missing .env file.
if (!process.env.RAZORPAY_KEY_ID || !process.env.RAZORPAY_KEY_SECRET) {
  console.error("");
  console.error("==============================================");
  console.error("MISSING RAZORPAY CREDENTIALS");
  console.error("Set RAZORPAY_KEY_ID and RAZORPAY_KEY_SECRET");
  console.error("in backend/.env before starting the server.");
  console.error("==============================================");
  process.exit(1);
}

const razorpay = new Razorpay({
  key_id: process.env.RAZORPAY_KEY_ID,
  key_secret: process.env.RAZORPAY_KEY_SECRET,
});

// ============================================================
// SUPABASE (server-side tier resolution, for pricing only)
// ============================================================
//
// Used for one thing: given an access token from the app,
// authoritatively resolve who sent it and what tier they are, so the
// booking service fee (pricing.js) can never be spoofed by a client
// claiming "isPremium: true". service_role bypasses RLS - safe here
// because this client only ever runs on this server, and only ever
// reads (auth.getUser, then the user_tier RPC), never writes.
if (!process.env.SUPABASE_URL || !process.env.SUPABASE_SERVICE_ROLE_KEY) {
  console.error("");
  console.error("==============================================");
  console.error("MISSING SUPABASE CREDENTIALS");
  console.error("Set SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY");
  console.error("in backend/.env before starting the server.");
  console.error("Without these, booking amounts cannot be priced");
  console.error("correctly - there is no safe fallback amount.");
  console.error("==============================================");
  process.exit(1);
}

const { createClient } = require("@supabase/supabase-js");
const pricing = require("./pricing.js");

const supabaseAdmin = createClient(
  process.env.SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

// Resolves an access token to a user id and tier. Fails closed to
// {userId: null, tier: "free"} on anything short of a clean answer -
// missing token, invalid/expired token, RPC error, or an unexpected
// exception. Must NEVER fail closed to "premium" (lets anyone
// underpay by omitting or corrupting a token) and must NEVER throw
// (a Supabase hiccup must not block a payment - it just prices at
// the free rate, which is always a safe amount to charge). Mirrors
// AuthService.tier()'s own "fails closed" philosophy on the Flutter
// side. userId is needed (not just tier) so a membership purchase
// can be attributed to someone at verify time - see the Razorpay
// order notes handling in create-order/verify below.
async function resolveUser(accessToken) {
  if (!accessToken || typeof accessToken !== "string") {
    return { userId: null, tier: "free", email: null };
  }

  try {
    const { data: userData, error: userErr } =
      await supabaseAdmin.auth.getUser(accessToken);

    if (userErr || !userData?.user?.id) {
      return { userId: null, tier: "free", email: null };
    }

    const email = userData.user.email || null;

    const { data: tier, error: tierErr } = await supabaseAdmin.rpc(
      "user_tier",
      { uid: userData.user.id }
    );

    if (tierErr) {
      return { userId: userData.user.id, tier: "free", email };
    }

    return {
      userId: userData.user.id,
      tier: tier === "premium" ? "premium" : "free",
      email,
    };
  } catch (err) {
    console.warn("resolveUser failed, defaulting to free/null:", err.message);
    return { userId: null, tier: "free", email: null };
  }
}

// How many people have ever held a membership.
//
// It used to decide the founding price (the first 200 paid the intro
// rate). Since 12 Dec 2026 the founding price is on until Lokesh ends
// it (FOUNDING_PRICE_ON in pricing.js), so this count no longer
// changes any price; it's only passed along.
//
// Cached briefly because this runs on every quote and order: the
// count changes rarely (only on a real purchase) and a stale read for
// a few seconds cannot mis-price anyone except exactly at the
// boundary, where either price is defensible.
let _memberCountCache = { value: null, at: 0 };

// Test keys (rzp_test_...) simulate payments: they report success
// with no money moved. True until live keys are set in the environment.
const PAYMENTS_IN_TEST_MODE = String(process.env.RAZORPAY_KEY_ID || "")
  .startsWith("rzp_test_");

// The account given to Razorpay's reviewers (password sign-in), which
// may use the test checkout while everyone else is blocked.
const REVIEWER_EMAILS = new Set(["reviewer@batasariapp.com"]);

function isReviewer(email) {
  return Boolean(email) && REVIEWER_EMAILS.has(String(email).toLowerCase());
}

// How long Premium keeps working after it ends - must match the
// interval in the user_tier() database function.
const PREMIUM_GRACE_MS = 2 * 24 * 60 * 60 * 1000;

// The same day of the month, [months] later - 17 Oct becomes 17 Nov.
// When that day does not exist, the last day of the month instead:
// plain setMonth turned 31 Jan + 1 month into 3 March.
function addMonthsClamped(date, months) {
  const d = new Date(date);
  const day = d.getUTCDate();

  d.setUTCDate(1);
  d.setUTCMonth(d.getUTCMonth() + months);

  const lastDay = new Date(
    Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 0)
  ).getUTCDate();

  d.setUTCDate(Math.min(day, lastDay));

  return d;
}

const MEMBER_COUNT_TTL_MS = 30_000;

async function membershipMemberCount() {
  const now = Date.now();

  if (
    _memberCountCache.value !== null &&
    now - _memberCountCache.at < MEMBER_COUNT_TTL_MS
  ) {
    return _memberCountCache.value;
  }

  try {
    const { count, error } = await supabaseAdmin
      .from("subscriptions")
      .select("user_id", { count: "exact", head: true });

    if (error) {
      throw error;
    }

    _memberCountCache = { value: count || 0, at: now };

    return _memberCountCache.value;
  } catch (err) {
    console.warn("member count lookup failed:", err.message);

    // Fails to intro pricing (the cheaper rate). Charging the lower
    // price on a lookup failure is the safe direction: it can cost
    // Batasari a little revenue, where failing the other way would
    // overcharge a customer.
    return _memberCountCache.value ?? 0;
  }
}

// Shared by create-order and the quote endpoint so there is exactly
// one code path that turns (baseAmount, accessToken, options) into a
// priced total - never two implementations that could drift apart.
async function priceOrder(
  baseAmount,
  accessToken,
  { addMembership = false, standalone = false, planId = "1m" } = {}
) {
  const { userId, tier, email } = await resolveUser(accessToken);

  // Only looked up when a membership is actually being priced.
  const memberCount =
    addMembership || standalone ? await membershipMemberCount() : 0;

  const quote = pricing.priceCheckout({
    baseAmount: Number(baseAmount),
    isPremium: tier === "premium",
    addMembership,
    standalone,
    planId,
    memberCount,
  });

  return { userId, tier, email, quote };
}

// ============================================================
// MIDDLEWARE
// ============================================================

// X-Fare-Status tells the app whether train/flight fares are live, came
// from a recent saved lookup, are genuinely none, or couldn't be checked.
// X-Fare-From / X-Fare-To name the station or airport used at each end,
// and how far it is from the place, when that's known.
app.use(cors({ exposedHeaders: ["X-Fare-Status", "X-Fare-From", "X-Fare-To"] }));

// Standard headers for an API. No guessing a response's type, never
// shown inside another page, and the framework is not announced.
// Nothing here changes what the app, portals or partners receive.
app.disable("x-powered-by");
app.use((req, res, next) => {
  res.set({
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "strict-origin-when-cross-origin",
  });
  next();
});

// IMPORTANT: any webhook route must be mounted with
// express.raw() BEFORE the global JSON parser below. HMAC
// verification needs the exact raw bytes Razorpay signed - once
// express.json() has parsed and re-serialised the body, the
// signature will never match. Subscription webhooks go here.
app.use("/api/webhook", express.raw({ type: "application/json" }));

app.use(express.json());

// ============================================================
// SUPPORT ASSISTANT
// ============================================================
// Mounted after the JSON parser: this route reads a normal JSON body,
// unlike the webhook above which needs the raw bytes.
const { registerSupportBot } = require("./support-bot.js");
registerSupportBot(app);

// The AI trip planner was removed (October 2026 security audit): the
// app dropped it, and an unused public endpoint that spends AI credits
// is only a cost to be abused. It is in git history if ever needed.

// Staff reply drafting. Verifies the caller is staff itself, and files
// any defect it spots into bug_reports without telling the portal.
const { registerStaffAssist } = require("./staff-assist.js");
registerStaffAssist(app);

const { registerSupportAuto } = require("./support-auto.js");
registerSupportAuto(app);

// The AI agents (12 Dec 2026): website messages and partner call-back
// requests answered by email, and partner documents checked before a
// person verifies them. Both run from the database every 15 minutes
// (supabase/ai_agents.sql).
const { registerMessagesAgent } = require("./messages-agent.js");
registerMessagesAgent(app);
const { registerDocumentsAgent } = require("./documents-agent.js");
registerDocumentsAgent(app);

// Private packages from approved tour operators (v17, 1 Nov 2026): the
// order route prices from the packages table and splits the payment to
// the operator through Razorpay Route; fulfillPayment files the booking.
// It was off until v17 created the tables (security review 17 Oct, L10).
const { registerPackages, recordPackageBooking } = require("./packages.js");
registerPackages(app, { razorpay });

// A traveller reports a problem with a package; the operator gives
// their side; an admin decides (13 Dec 2026).
const { registerPackageProblems } = require("./package-problems.js");
registerPackageProblems(app, { razorpay });

// Guides (12 Dec 2026): booked for a full or half day, paid in the app,
// the guide's share held until the day after the trip. See guides.js.
const { registerGuides, recordGuideBooking } = require("./guides.js");

// Outbound booking links for what Batasari does not sell itself -
// hotels, trains, routes with no operator. /go/:slug, see affiliate.js.
const { registerAffiliate } = require("./affiliate.js");
registerAffiliate(app);

// Live nearby places from OpenStreetMap. /api/nearby, see nearby.js.
const { registerNearby } = require("./nearby.js");
registerNearby(app);

// The best-known sights around the traveller, anywhere in India.
// /api/places/famous, see famous-places.js.
const { registerFamousPlaces } = require("./famous-places.js");
registerFamousPlaces(app);

// Tirumala's live status from TTD's own pages - SSD tokens, today's
// queue, yesterday's totals. /api/tirumala/live, see tirumala-live.js.
const { registerTirumalaLive } = require("./tirumala-live.js");
registerTirumalaLive(app);

// A photo from Google Maps for a place Wikimedia has none of - only once
// GOOGLE_PLACES_API_KEY is set. /api/places/photo, see google-photos.js.
const { registerGooglePhotos } = require("./google-photos.js");
registerGooglePhotos(app);

const { registerContact } = require("./contact.js");
registerContact(app);

// Problems reach the owner: saved for the staff portal's Problems tab
// and emailed to the admins (see alerts.js).
const { alertOwner, registerProblemReports } = require("./alerts.js");

// After alertOwner, which it uses when a refund fails.
registerGuides(app, { razorpay, alertOwner });
registerProblemReports(app);

// A signed staff agreement, emailed to the person who signed it, with
// a PDF copy (see staff-agreement.js).
const { registerStaffAgreement } = require("./staff-agreement.js");
registerStaffAgreement(app);

// Staff remove reported posts (moderation.js).
const { registerModeration } = require("./moderation.js");
registerModeration(app);

// Staff approve or reject "Get verified" selfies; the photos are then
// deleted. See verifications.js.
const { registerVerifications } = require("./verifications.js");
registerVerifications(app);

// Get verified requests check themselves within a minute: approved when
// everything is clearly right, rejected with the reason when it clearly
// isn't, otherwise left for staff. See auto-verify.js.
const { registerAutoVerify } = require("./auto-verify.js");
registerAutoVerify(app);

const { registerOwnerNotify } = require("./owner-notify.js");
registerOwnerNotify(app);

// The assistant's 9 PM email: what was done automatically today, and
// what is waiting for a person. See assistant-report.js.
const { registerAssistantReport } = require("./assistant-report.js");
registerAssistantReport(app);

// Welcome and Premium emails to travellers, and their unsubscribe page.
const { registerUserEmails } = require("./user-emails.js");
registerUserEmails(app);

// Find a traveller by the Batasari ID on their profile. See travellers.js.
const { registerTravellers } = require("./travellers.js");
registerTravellers(app);

// Staff carry out account deletion requests (admin + two-step only).
const { registerAccountDeletion } = require("./account-deletion.js");
registerAccountDeletion(app);

// Rider help: what the database tells riders goes to their phones as a
// push (Firebase). See rider-help.js and supabase/rider_help.sql.
const { registerRiderHelp } = require("./rider-help.js");
registerRiderHelp(app);

// ============================================================
// SEAT MAP
// ============================================================
// Served separately from /api/transport so the seat map is only built
// for the one bus a user actually opens, rather than for every option
// in the list.

// The bus seat map (/api/transport/:busId/seats) was removed in the
// security review of 17 Oct 2026 (L10): Batasari doesn't sell bus
// tickets and nothing in the app opens a seat map any more.

// ============================================================
// HOME
// ============================================================

app.get("/", (req, res) => {
  res.json({
    success: true,
    message: "Batasari backend is running",
  });
});

// ============================================================
// HELPER FUNCTIONS
// ============================================================

function normalize(value) {
  if (!value) return "";

  return value
    .toString()
    .trim()
    .toLowerCase()
    .replace(/\s+/g, " ");
}

function isValidDate(dateString) {
  if (!dateString) return false;

  const date = new Date(dateString);

  return !Number.isNaN(date.getTime());
}

// ============================================================
// RAZORPAY PAYMENT API
// ============================================================

// ------------------------------------------------------------
// CREATE RAZORPAY ORDER
// ------------------------------------------------------------
app.post("/api/payment/create-order", async (req, res) => {
  try {
    const {
      baseAmount,
      accessToken,
      addMembership,
      standalone,
      planId,
      // Descriptive only - what was bought, for the booking record and
      // for support to read back. Never used to price anything, so the
      // client supplying it is fine; the amount still comes from
      // priceOrder below.
      fromCity,
      destination,
      tripDate,
      travellers,
    } = req.body;


    // Batasari sells only Premium (security review 17 Oct 2026, M3).
    // Trips are booked on the operator's own site, so an order for a
    // trip - whose price would come from the app - is refused here.
    if (standalone !== true) {
      return res.status(400).json({
        success: false,
        message: "Batasari sells only Premium. Book trips on the operator's own site.",
      });
    }

    const isStandalone = standalone === true;
    const wantsMembership = addMembership === true || isStandalone;


    // baseAmount is what the transport/hotel provider charges, in
    // RUPEES, BEFORE Batasari's service fee. Not required for a
    // standalone membership purchase, which ignores it entirely.
    // Number.isFinite rejects NaN/Infinity, which a plain "<= 0"
    // check lets through (Number("abc") is NaN, and NaN <= 0 is
    // false).
    const baseAmountInRupees = Number(baseAmount);

    if (!isStandalone && (!Number.isFinite(baseAmountInRupees) || baseAmountInRupees <= 0)) {
      return res.status(400).json({
        success: false,
        message: "A valid baseAmount is required.",
      });
    }

    const { userId, tier, email, quote } = await priceOrder(
      baseAmountInRupees,
      accessToken,
      {
        addMembership: addMembership === true,
        standalone: isStandalone,
        planId,
      }
    );

    // With test keys every payment "succeeds" without money moving,
    // so selling Premium would hand it out free - and use up founding
    // places. Refused until live keys are set, except for the account
    // Razorpay's reviewers use to check the checkout before approving.
    if (wantsMembership && PAYMENTS_IN_TEST_MODE && !isReviewer(email)) {
      return res.status(400).json({
        success: false,
        message:
          "Premium payments open soon - we're finishing payment setup.",
      });
    }

    if (!quote.ok) {
      return res.status(400).json({ success: false, message: quote.message });
    }

    // A membership grant must always be attributable to someone - a
    // signed-out request can still book a plain trip (unchanged), but
    // can never buy or bundle premium.
    if (wantsMembership && !userId) {
      return res.status(400).json({
        success: false,
        message: "Sign in required to purchase membership.",
      });
    }

    // Convert rupees to paise.
    // Example: ₹100 → 10000 paise.
    const amountInPaise = Math.round(quote.total * 100);

    // Razorpay rejects anything under 100 paise (₹1). Caught here so
    // the caller gets a clear 400 rather than a generic gateway 500
    // from the orders API. Only reachable on a sub-rupee base amount,
    // which no real fare is, but the check costs nothing.
    if (amountInPaise < 100) {
      return res.status(400).json({
        success: false,
        message: "Payment amount must be at least ₹1.",
      });
    }

    const options = {
      amount: amountInPaise,
      currency: "INR",
      receipt: `batasari_${Date.now()}`,
      // Read back at verify time to decide whether to grant premium -
      // authoritative because Razorpay stores this at order creation
      // and it cannot be rewritten afterward, unlike anything the
      // client could send fresh in the verify request.
      notes: {
        addMembership: wantsMembership ? "true" : "false",
        userId: userId || "",
        // The plan actually paid for, so verify grants exactly the
        // duration bought. Read back from Razorpay at verify time
        // rather than trusted from the client, same as the flag above.
        membershipMonths: wantsMembership
          ? String(quote.membershipPlan?.months ?? 1)
          : "0",
        membershipPlanId: wantsMembership
          ? String(quote.membershipPlan?.id ?? "1m")
          : "",

        // Lets a reviewer's test-mode payment turn Premium on (see
        // verify). Stamped here, server-side, never taken from the app.
        reviewer: isReviewer(email) ? "true" : "false",

        // Read back at verify time to write the booking. Stored by
        // Razorpay at creation and unrewritable afterwards, which is
        // why the booking is built from these rather than from
        // whatever the verify request happens to carry.
        //
        // Trimmed hard: Razorpay caps notes at 15 keys and limits
        // value length, and a truncated destination in a support
        // record is worse than a short one.
        fromCity: String(fromCity ?? "").slice(0, 60),
        destination: String(destination ?? "").slice(0, 60),
        tripDate: String(tripDate ?? "").slice(0, 10),
        travellers: String(travellers ?? ""),
      },
    };

    // Create Razorpay order
    const order = await razorpay.orders.create(options);

    console.log("");
    console.log("==============================================");
    console.log("RAZORPAY ORDER CREATED");
    console.log("Order ID:", order.id);
    console.log(
      `Base: ${quote.base}  Fee: ${quote.fee} (${quote.feePercent}%)  ` +
        `Membership: ${quote.membership}  Total: ${quote.total}`
    );
    console.log("Tier used for pricing:", tier);
    console.log("Currency:", order.currency);
    console.log("==============================================");

    return res.status(201).json({
      success: true,
      orderId: order.id,
      amount: order.amount,
      currency: order.currency,
      keyId: process.env.RAZORPAY_KEY_ID,
      base: quote.base,
      feePercent: quote.feePercent,
      fee: quote.fee,
      membership: quote.membership,
      membershipLabel: quote.membershipLabel,
      standalone: isStandalone,
      total: quote.total,
    });

  } catch (error) {
    // The Razorpay SDK nests API failures as error.error, so
    // error.message / error.description are undefined for them.
    // Reading only the top level turned "Authentication failed"
    // into an unhelpful "Unknown Razorpay error".
    const apiError = error.error || {};

    const reason =
      apiError.description || error.message || "Unknown Razorpay error";

    console.error("");
    console.error("==============================================");
    console.error("RAZORPAY ORDER CREATION ERROR");
    console.error("Reason:", reason);
    console.error("Code:", apiError.code || null);
    console.error("Status Code:", error.statusCode);
    console.error("Full Error:", error);
    console.error("==============================================");

    await alertOwner({
      summary:
        error.statusCode === 401
          ? "Payments are down: Razorpay rejected the API keys"
          : "Payments: Razorpay could not create an order",
      detail: `Reason: ${reason}\nCode: ${apiError.code || "-"}\nHTTP status: ${error.statusCode || "-"}`,
      area: "payments",
      severity: error.statusCode === 401 ? "critical" : "high",
    });

    // The reason stays in the log and the owner's alert, not the reply
    // (security review 17 Oct 2026, L8).
    return res.status(500).json({
      success: false,
      message: "Failed to create the payment. Please try again.",
    });
  }
});

// ------------------------------------------------------------
// QUOTE (pre-checkout preview - NOT what gets charged)
// ------------------------------------------------------------
// Same formula, same inputs as create-order (see priceOrder above),
// so the number shown here and the number charged moments later
// come from the exact same code, not two hand-synced copies.
app.post("/api/payment/quote", async (req, res) => {
  try {
    const { baseAmount, accessToken, addMembership, standalone, planId } =
      req.body;

    // Batasari sells only Premium (security review 17 Oct 2026, M3).
    // Trips are booked on the operator's own site, so an order for a
    // trip - whose price would come from the app - is refused here.
    if (standalone !== true) {
      return res.status(400).json({
        success: false,
        message: "Batasari sells only Premium. Book trips on the operator's own site.",
      });
    }

    const isStandalone = standalone === true;
    const baseAmountInRupees = Number(baseAmount);

    if (!isStandalone && (!Number.isFinite(baseAmountInRupees) || baseAmountInRupees <= 0)) {
      return res.status(400).json({
        success: false,
        message: "A valid baseAmount is required.",
      });
    }

    const { quote } = await priceOrder(baseAmountInRupees, accessToken, {
      addMembership: addMembership === true,
      standalone: isStandalone,
      planId,
    });

    if (!quote.ok) {
      return res.status(400).json({ success: false, message: quote.message });
    }

    return res.json({
      success: true,
      base: quote.base,
      feePercent: quote.feePercent,
      fee: quote.fee,
      membership: quote.membership,
      membershipLabel: quote.membershipLabel,
      membershipPlan: quote.membershipPlan || null,
      total: quote.total,
    });
  } catch (error) {
    console.error("Quote error:", error);

    return res.status(500).json({
      success: false,
      message: "Could not calculate a quote.",
    });
  }
});

// ------------------------------------------------------------
// MEMBERSHIP PLANS
// ------------------------------------------------------------
// What premium costs right now and which plans are on offer. The app
// renders whatever this returns rather than hardcoding prices, so
// the founding-member switch (and any future price change) needs no
// app release to take effect.
app.get("/api/membership/plans", async (req, res) => {
  try {
    const memberCount = await membershipMemberCount();

    const offer = pricing.membershipPricing(memberCount);

    return res.json({
      success: true,
      isIntro: offer.isIntro,
      monthlyPrice: offer.monthlyPrice,
      standardPrice: offer.standardPrice,
      introSeatsLeft: offer.introSeatsLeft,
      plans: offer.plans,
    });
  } catch (error) {
    console.error("Membership plans error:", error);

    return res.status(500).json({
      success: false,
      message: "Could not load membership plans.",
    });
  }
});

// ============================================================
// FULFIL A PAYMENT
// ============================================================
//
// Records a captured payment and grants what it bought (Premium, a
// package). Everything is read from the Razorpay order - its amount and
// the notes stamped at creation - never from the caller.
//
// Called from two places: /api/payment/verify, when the app reports a
// payment, and /api/webhook/razorpay, when Razorpay reports it directly.
// Whichever arrives first does the work; the other finds it done
// (bookings.provider_payment_id and subscriptions.razorpay_subscription_id
// both key on the payment id). Without the webhook, a customer whose
// app closed after paying was charged and got nothing.
async function fulfillPayment(razorpay_order_id, razorpay_payment_id) {
  // ----------------------------------------------------------
  // RECORD THE BOOKING
  // ----------------------------------------------------------
  //
  // Everything here comes from the Razorpay order, not the request
  // body: the amount Razorpay actually charged, and the notes
  // stamped at creation. A client that could influence this could
  // book itself a free ticket.
  //
  // Isolated like the membership grant below, and for the same
  // reason: the payment is already real and verified by this point.
  // A failure to file the paperwork must never be reported to the
  // customer as a failed payment - that invites a second attempt and
  // a second charge.
  let bookingReference = null;

  try {
    const order = await razorpay.orders.fetch(razorpay_order_id);
    const notes = order.notes || {};
    const payerId = notes.userId;

    // A signed-out payer has no user_id to attach a booking to. That
    // is a real gap - see the note in the response below - but it is
    // not a reason to fail a verified payment.
    if (!payerId) {
      console.warn(
        "Verified payment with no userId in order notes - no booking row:",
        razorpay_order_id
      );
    } else {
      // Idempotent. Razorpay's client callback can fire more than
      // once, and provider_payment_id is unique - so check first and
      // reuse the existing reference rather than colliding.
      const { data: existing } = await supabaseAdmin
        .from("bookings")
        .select("reference")
        .eq("provider_payment_id", razorpay_payment_id)
        .maybeSingle();

      if (existing) {
        bookingReference = existing.reference;
      } else {
        const { data: ref, error: refErr } = await supabaseAdmin
          .rpc("generate_booking_reference");

        if (refErr) throw refErr;

        const travellers = Number(notes.travellers);

        const { data: inserted, error: insertErr } = await supabaseAdmin
          .from("bookings")
          .insert({
            reference: ref,
            user_id: payerId,
            provider: "razorpay",
            provider_order_id: razorpay_order_id,
            provider_payment_id: razorpay_payment_id,
            // Razorpay works in paise; bookings.amount is rupees.
            amount: (order.amount ?? 0) / 100,
            currency: order.currency ?? "INR",
            status: "paid",
            from_city: notes.fromCity || null,
            destination: notes.destination || null,
            trip_date: notes.tripDate || null,
            travellers: Number.isFinite(travellers) && travellers > 0
              ? Math.floor(travellers)
              : null,
            items: {
              addMembership: notes.addMembership === "true",
              membershipPlanId: notes.membershipPlanId || null,
              receipt: order.receipt ?? null,
            },
          })
          .select("id, reference")
          .single();

        // The app's verify call and Razorpay's webhook often arrive
        // together: both find no row above, both insert, and the
        // second hits the unique payment id. The payment IS recorded -
        // by the other call, which also files any package booking - so
        // use its reference. This raised false "could not be saved"
        // alerts (Oct 2026, and pay_UAplNKZnLWUtxS on 11 Dec 2026).
        const raced = insertErr?.code === "23505";
        let other = null;

        if (raced) {
          ({ data: other } = await supabaseAdmin
            .from("bookings")
            .select("reference")
            .eq("provider_payment_id", razorpay_payment_id)
            .maybeSingle());
        }

        if (insertErr && !other) throw insertErr;

        if (other) {
          bookingReference = other.reference;
          console.log("BOOKING ALREADY RECORDED by the other call", bookingReference, razorpay_payment_id);
        } else {
          bookingReference = inserted.reference;

          console.log("BOOKING RECORDED", bookingReference, razorpay_payment_id);

          // A package booking, if this order was one. Razorpay has
          // already moved the operator's share by now - the transfer
          // was declared when the order was created - so this only
          // records what happened and unlocks the contact details the
          // traveller paid for.
          //
          // Inside the same try/catch deliberately: the money has
          // moved, and a failure to file must never be reported as a
          // failed payment.
          await recordPackageBooking({
            db: supabaseAdmin,
            order,
            paymentId: razorpay_payment_id,
            bookingRowId: inserted.id,
          });

          // A guide booking, if this order was one: the held slot becomes
          // the traveller's (or, if it was lost while they paid, they are
          // refunded in full at once).
          await recordGuideBooking({
            db: supabaseAdmin,
            razorpay,
            order,
            paymentId: razorpay_payment_id,
            bookingRowId: inserted.id,
            alertOwner,
          });
        }
      }
    }
  } catch (bookingErr) {
    // Loud, because this is money taken with no record of what for.
    console.error(
      "BOOKING WRITE FAILED after a verified payment:",
      bookingErr.message,
      razorpay_order_id,
      razorpay_payment_id
    );

    await alertOwner({
      summary: "Payment received but its record could not be saved",
      detail: `Order: ${razorpay_order_id}\nPayment: ${razorpay_payment_id}\nError: ${bookingErr.message}`,
      area: "payments",
      severity: "critical",
    });
  }

  // Grant membership if this order was stamped for it at creation
  // time (see create-order's notes) - never from anything the
  // client asserts in this request, since that would let a real
  // booking payment be relabeled as a membership purchase after
  // the fact. A failure here must not undo a real, already-verified
  // payment, so it's isolated in its own try/catch and never flips
  // verified to false.
  let membershipGranted = false;

  try {
    const order = await razorpay.orders.fetch(razorpay_order_id);
    const notes = order.notes || {};
    const userId = notes.userId;

    // A test-mode payment moved no money, so it grants nothing -
    // except to the reviewer account, so a reviewer sees the flow
    // through to Premium turning on.
    if (
      PAYMENTS_IN_TEST_MODE &&
      notes.addMembership === "true" &&
      notes.reviewer !== "true"
    ) {
      console.warn(
        "Test-mode payment - membership not granted:",
        razorpay_payment_id
      );
    } else if (notes.addMembership === "true" && userId) {
      const { data: existing } = await supabaseAdmin
        .from("subscriptions")
        .select("razorpay_subscription_id, started_at, expires_at")
        .eq("user_id", userId)
        .maybeSingle();

      // Idempotent: a retried verify() call for the same
      // already-granted payment must not push expires_at another
      // month out.
      if (existing?.razorpay_subscription_id === razorpay_payment_id) {
        membershipGranted = true;
      } else {
        // Duration comes from the order's own notes (stamped at
        // creation, unrewritable afterwards), so a 3-month purchase
        // grants 3 months rather than always defaulting to one.
        const months = Number(notes.membershipMonths);

        const grantMonths =
          Number.isFinite(months) && months > 0 ? Math.floor(months) : 1;

        // A renewal continues from the current end date while the
        // membership is still running or inside its 2-day grace
        // window (see user_tier), so renewing early loses no days
        // and renewing in the grace window leaves no gap. After
        // that, a new period starts today.
        const now = new Date();
        const currentEnd = existing?.expires_at
          ? new Date(existing.expires_at)
          : null;
        const renewing =
          currentEnd !== null &&
          currentEnd.getTime() + PREMIUM_GRACE_MS > now.getTime();

        const startedAt =
          renewing && existing.started_at
            ? new Date(existing.started_at)
            : now;
        // From the day it was bought (or the current end date, when
        // renewing) - never lined up to the 1st of a month.
        const expiresAt = addMonthsClamped(
          renewing ? currentEnd : now,
          grantMonths
        );

        const { error: upsertErr } = await supabaseAdmin
          .from("subscriptions")
          .upsert(
            {
              user_id: userId,
              tier: "premium",
              status: "active",
              started_at: startedAt.toISOString(),
              expires_at: expiresAt.toISOString(),
              // A one-time Orders-API payment, not Razorpay's real
              // recurring Subscriptions API (unused here). Kept
              // populated with the payment id, not left null,
              // purely for support/audit traceability of which
              // charge granted this period.
              razorpay_subscription_id: razorpay_payment_id,
            },
            { onConflict: "user_id" }
          );

        if (upsertErr) {
          console.error(
            "Membership grant failed after a verified payment:",
            upsertErr.message,
            razorpay_order_id
          );

          await alertOwner({
            summary: "Paid for Premium but Premium was not turned on",
            detail: `Order: ${razorpay_order_id}\nPayment: ${razorpay_payment_id}\nError: ${upsertErr.message}\n\nTurn on their Premium by hand, or refund in Razorpay.`,
            area: "payments",
            severity: "critical",
          });
        } else {
          membershipGranted = true;
        }
      }
    }
  } catch (notesErr) {
    console.error(
      "Could not fetch order notes / grant membership:",
      notesErr.message
    );

    await alertOwner({
      summary: "Payment received but Premium could not be checked or granted",
      detail: `Order: ${razorpay_order_id}\nPayment: ${razorpay_payment_id}\nError: ${notesErr.message}`,
      area: "payments",
      severity: "critical",
    });
  }

  return { bookingReference, membershipGranted };
}

// ------------------------------------------------------------
// VERIFY RAZORPAY PAYMENT
// ------------------------------------------------------------
//
// Until now the app treated Razorpay's client-side success
// callback as proof of payment. That callback is just JavaScript
// running on the user's device - anyone could call it with made
// up values and get a free booking.
//
// The signature is an HMAC of "order_id|payment_id" using the key
// secret, which only the server knows. If it matches, the payment
// is real.
app.post("/api/payment/verify", async (req, res) => {
  try {
    const { razorpay_order_id, razorpay_payment_id, razorpay_signature } =
      req.body;

    if (!razorpay_order_id || !razorpay_payment_id || !razorpay_signature) {
      return res.status(400).json({
        success: false,
        verified: false,
        message:
          "razorpay_order_id, razorpay_payment_id and " +
          "razorpay_signature are all required.",
      });
    }

    const isValid = validatePaymentVerification(
      {
        order_id: razorpay_order_id,
        payment_id: razorpay_payment_id,
      },
      razorpay_signature,
      process.env.RAZORPAY_KEY_SECRET
    );

    if (!isValid) {
      console.error("");
      console.error("==============================================");
      console.error("PAYMENT SIGNATURE REJECTED");
      console.error("Order ID:", razorpay_order_id);
      console.error("Payment ID:", razorpay_payment_id);
      console.error("==============================================");

      return res.status(400).json({
        success: false,
        verified: false,
        message: "Payment could not be verified.",
      });
    }

    console.log("");
    console.log("==============================================");
    console.log("PAYMENT VERIFIED");
    console.log("Order ID:", razorpay_order_id);
    console.log("Payment ID:", razorpay_payment_id);
    console.log("==============================================");

    // Record the payment and grant anything it bought. Shared with the
    // Razorpay webhook, which calls the same function when the app
    // never confirms (closed, lost signal) - both are idempotent.
    const { bookingReference, membershipGranted } = await fulfillPayment(
      razorpay_order_id,
      razorpay_payment_id
    );

    return res.json({
      success: true,
      verified: true,
      orderId: razorpay_order_id,
      paymentId: razorpay_payment_id,
      membershipGranted,
      // Null when the payer was signed out (no user to attach the
      // booking to) or when the write failed. The app shows the
      // confirmation either way - the payment really did succeed - but
      // without a reference there is nothing for support to look up,
      // which is why the failure above is logged loudly.
      bookingReference,
    });
  } catch (error) {
    console.error("Payment verification error:", error);

    await alertOwner({
      summary: "Payment verification failed with an error",
      detail: String(error?.stack || error),
      area: "payments",
      severity: "high",
    });

    return res.status(500).json({
      success: false,
      verified: false,
      message: "Could not verify the payment.",
    });
  }
});

// ============================================================
// RAZORPAY WEBHOOK
// ============================================================
//
// Razorpay calls this when a payment is captured, so a payment is
// fulfilled even if the app never reported it (closed, killed, lost
// signal between paying and confirming). Set up in the Razorpay
// dashboard -> Settings -> Webhooks, for payment.captured and
// order.paid, with RAZORPAY_WEBHOOK_SECRET as its secret.
//
// The body arrives raw (see the express.raw mount above) because the
// signature is over the exact bytes Razorpay sent.
app.post("/api/webhook/razorpay", async (req, res) => {
  const secret = String(process.env.RAZORPAY_WEBHOOK_SECRET || "").replace(
    /\s+/g,
    ""
  );

  if (!secret) {
    console.error("RAZORPAY_WEBHOOK_SECRET is not set - webhook ignored");

    await alertOwner({
      summary: "Razorpay webhook secret is missing on the server",
      detail: "Set RAZORPAY_WEBHOOK_SECRET in Vercel (backend project). Until then, payments rely on the app's own confirmation only.",
      area: "payments",
      severity: "high",
    });
    return res.status(503).json({ ok: false });
  }

  const raw = Buffer.isBuffer(req.body) ? req.body : Buffer.from("");
  const given = String(req.headers["x-razorpay-signature"] || "");
  const expected = crypto
    .createHmac("sha256", secret)
    .update(raw)
    .digest("hex");

  const valid =
    given.length === expected.length &&
    crypto.timingSafeEqual(Buffer.from(given), Buffer.from(expected));

  if (!valid) {
    console.error("WEBHOOK SIGNATURE REJECTED");
    return res.status(400).json({ ok: false });
  }

  let event;

  try {
    event = JSON.parse(raw.toString("utf8"));
  } catch (_) {
    return res.status(400).json({ ok: false });
  }

  const payment = event?.payload?.payment?.entity;

  if (
    (event.event === "payment.captured" || event.event === "order.paid") &&
    payment?.id &&
    payment?.order_id
  ) {
    try {
      const result = await fulfillPayment(payment.order_id, payment.id);

      console.log(
        "WEBHOOK FULFILLED",
        event.event,
        payment.id,
        JSON.stringify(result)
      );
    } catch (err) {
      // 500 makes Razorpay retry later, which is what we want.
      console.error("WEBHOOK FULFIL FAILED", payment.id, err.message);

      await alertOwner({
        summary: "Razorpay webhook: a paid payment could not be processed",
        detail: `Payment: ${payment.id}\nError: ${err.message}\n\nRazorpay will retry automatically.`,
        area: "payments",
        severity: "critical",
      });
      return res.status(500).json({ ok: false });
    }
  }

  return res.json({ ok: true });
});

// (The old in-memory /api/trips endpoints were removed: nothing used
// them, and anyone could post to them and list what others posted.)

// ============================================================
// TRANSPORT API
// ============================================================

// Wraps a live-provider call so a slow/hung RailRadar or flight API
// can't stall the request past Flutter's client timeout or the
// serverless function's own limit - aborts and lets the caller fall
// back to demo data instead of hanging.
function withTimeout(promiseFactory, ms) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), ms);

  return promiseFactory(controller.signal).finally(() => clearTimeout(timer));
}

// Train and flight resolve through a station/airport code lookup, so
// they share the dispatch below. Bus does not - ZuelPay takes plain
// city names - so it is handled separately, just above that block.
//
// Car and cab still have no live provider and always use the demo
// catalogue: every option in this market requires a business
// partnership and none is in place.
const LIVE_PROVIDERS = {
  train: railradar,
  flight: flightProvider,
};

// Saved train/flight answers (table fare_cache, server-only).
const FARE_CACHE_FRESH_MS = 6 * 60 * 60 * 1000;
const FARE_CACHE_STALE_MS = 24 * 60 * 60 * 1000;

async function readFareCache(key, maxAgeMs) {
  try {
    const { data } = await supabaseAdmin
      .from("fare_cache")
      .select("payload, fetched_at")
      .eq("key", key)
      .maybeSingle();

    if (!data) return null;
    if (Date.now() - new Date(data.fetched_at).getTime() > maxAgeMs) return null;

    return Array.isArray(data.payload) ? data.payload : null;
  } catch {
    return null;
  }
}

async function writeFareCache(key, payload) {
  try {
    await supabaseAdmin
      .from("fare_cache")
      .upsert({ key, payload, fetched_at: new Date().toISOString() });
  } catch {
    // A failed save only costs a fresh lookup next time.
  }
}

app.get("/api/transport", async (req, res) => {
  const {
    fromCity,
    destination,
    departureDate,
    transportType,
  } = req.query;

  console.log("");
  console.log("==============================================");
  console.log("TRANSPORT REQUEST");
  console.log("==============================================");
  console.log("From:", fromCity);
  console.log("Destination:", destination);
  console.log("Departure Date:", departureDate);
  console.log("Transport Type:", transportType);
  console.log("==============================================");

  // ----------------------------------------------------------
  // VALIDATION
  // ----------------------------------------------------------

  if (!fromCity || !destination || !transportType) {
    return res.status(400).json({
      success: false,
      message:
        "fromCity, destination and transportType are required.",
    });
  }

  if (departureDate && !isValidDate(departureDate)) {
    return res.status(400).json({
      success: false,
      message: "Invalid departureDate.",
    });
  }

  // ----------------------------------------------------------
  // NORMALIZE INPUT
  // ----------------------------------------------------------

  const from = normalize(fromCity);
  const to = normalize(destination);
  const type = normalize(transportType);

  // ----------------------------------------------------------
  // LIVE PROVIDER (train/flight only)
  // ----------------------------------------------------------
  // Falls back to the demo catalogue below on a missing/disabled
  // key, an unresolvable city, no departureDate, or any live-call
  // failure (network, timeout, unexpected response). A genuinely
  // empty live result is returned as-is, not overridden by demo -
  // a real "no trains today" answer must not be replaced by
  // misleading demo fares for that specific date.

  // ----------------------------------------------------------
  // BUS - ZuelPay
  // ----------------------------------------------------------
  //
  // Handled before the block below rather than inside it, because bus
  // needs no station or airport code: ZuelPay takes the city names as
  // typed. Folding it into LIVE_PROVIDERS would mean giving it fake
  // codes to satisfy a lookup it does not use.
  //
  // Unconfigured is the normal state today, and the demo catalogue
  // carries on exactly as before.
  if (type === "bus" && zuelpay.isConfigured() && departureDate) {
    try {
      const liveBuses = await zuelpay.searchBuses({
        fromCity: from,
        destination: to,
        departureDate,
      });

      // null means the call failed - fall through to demo.
      //
      // An empty array does not. That is the provider answering "no
      // buses on this route that day", and replacing a real sold-out
      // answer with demo fares would send someone to a bus stand for a
      // service that is not running. Same rule the train and flight
      // path already follows.
      if (Array.isArray(liveBuses)) {
        console.log(`[bus] ZuelPay returned ${liveBuses.length} services`);
        return res.json(liveBuses);
      }
    } catch (err) {
      console.warn("[bus] ZuelPay lookup failed, falling back to demo:", err.message);
    }
  }

  const provider = LIVE_PROVIDERS[type];

  if (provider && departureDate) {
    // A place locationCodes.js doesn't know uses the station or airport
    // nearest to its position, when the app sends one (fromLat/fromLng,
    // toLat/toLng). Without a position it's as before: known places only.
    const originHub = hubFor(
      type,
      resolveLocation(from),
      point(req.query.fromLat, req.query.fromLng)
    );
    const destHub = hubFor(
      type,
      resolveLocation(to),
      point(req.query.toLat, req.query.toLng)
    );

    if (originHub) res.set("X-Fare-From", hubHeader(originHub));
    if (destHub) res.set("X-Fare-To", hubHeader(destHub));

    const originCode = originHub?.code;
    const destCode = destHub?.code;

    // Both ends share one station/airport (Hyderabad -> Ananthagiri
    // Hills by air, say): there is genuinely nothing to look up.
    if (originCode && destCode && originCode === destCode) {
      res.set("X-Fare-Status", "none");
      return res.json([]);
    }

    if (originCode && destCode && provider.isEnabled) {
      // A train list is kept per route, a week, and each day's trains picked
      // from it - unless fares come with it (the paid plan), which are a day's.
      const routeList = type === "train" && !railradar.LIST_FARES;
      const cacheKey = routeList
        ? `train:${originCode}:${destCode}`
        : `${type}:${originCode}:${destCode}:${departureDate}`;
      const keep = routeList ? TRAIN_LIST_KEEP_MS : FARE_CACHE_FRESH_MS;
      const keepStale = routeList ? 2 * TRAIN_LIST_KEEP_MS : FARE_CACHE_STALE_MS;

      // A recent answer for the same route and day is reused: the
      // providers' free allowances are tiny (RailRadar refuses after a
      // couple of lookups in quick succession), and fares don't change
      // much within a few hours.
      // RailRadar's timetable is incomplete - it lists no trains on
      // routes that have several a day (Hyderabad -> Chennai) - so an
      // empty train answer means "couldn't find", never "there are none".
      const emptyStatus = type === "train" ? "unavailable" : "none";

      // Trains come with every one listed, some not yet priced. The
      // compare screen (all=1) shows those with "tap for the fare";
      // older apps can't, so they get the priced ones - and "couldn't
      // check" rather than "no trains" when none is priced.
      const send = (list, status) => {
        if (type !== "train") {
          res.set("X-Fare-Status", list.length ? status : emptyStatus);
          return res.json(list);
        }

        // The day's trains; and for older apps, the priced ones only.
        const running = runningOn(list, departureDate);
        const shown = req.query.all === "1" ? running : running.filter((o) => o.price > 0);

        res.set(
          "X-Fare-Status",
          shown.length ? status : list.length && !running.length ? "none" : "unavailable"
        );
        return res.json(shown);
      };

      const fresh = await readFareCache(cacheKey, keep);
      if (fresh) {
        return send(fresh, "cached");
      }

      // Too many fresh lookups from one address: a day-old answer if
      // there is one, otherwise "couldn't check" like any failed lookup.
      if (fareLookupLimited(clientIp(req))) {
        const stale = await readFareCache(cacheKey, keepStale);

        if (stale && stale.length) return send(stale, "cached");

        res.set("X-Fare-Status", "unavailable");
        return res.json([]);
      }

      try {
        const searchFn =
          type === "train" ? provider.searchTrains : provider.searchFlights;

        const liveOptions = await withTimeout(
          (signal) =>
            searchFn({
              originCode,
              destCode,
              date: departureDate,
              signal,
              canCall: railradarBudget,
            }),
          // SkyFare (flights) measured at ~5.2s for a real request on
          // its own - a meta-search aggregator querying multiple
          // upstream providers is inherently slower than RailRadar's
          // direct lookup. 12s leaves real headroom above that,
          // within the Flutter client's 20s budget (see
          // transport_service.dart).
          12000
        );

        // A train list whose first trains went unpriced (RailRadar's
        // minute was full) isn't kept: the next look prices them.
        const unpriced =
          type === "train" &&
          railradar.LIST_FARES > 0 &&
          liveOptions
            .slice(0, railradar.LIST_FARES)
            .some((t) => (t.classes || []).length && !t.classes.some((c) => c.fare != null));

        if (!unpriced) await writeFareCache(cacheKey, liveOptions);

        return send(liveOptions, "live");
      } catch (err) {
        console.warn(`[${type}] live lookup failed:`, err.message);

        // Better a few hours old than nothing.
        const stale = await readFareCache(cacheKey, keepStale);
        if (stale && stale.length) {
          return send(stale, "cached");
        }
      }
    }

    // No code for one end, the provider is off, or the lookup failed:
    // we couldn't check - which is not the same as "no trains".
    res.set("X-Fare-Status", "unavailable");
    return res.json([]);
  }

  // Buses return nothing rather than invented fares.
  //
  // There is no live bus provider: ZuelPay is unreachable from this
  // server and charges for API access, and every other Indian
  // aggregator (TripJack, TBO, eTravos, redBus Seat Seller) is gated
  // behind a registered travel business. TGSRTC's open GTFS feed was
  // checked and covers Hyderabad city services only - 1,501 numbered
  // city routes, no intercity stops, no fares - so it cannot fill this
  // either.
  //
  // The demo catalogue that used to answer here listed operators,
  // departure times and fares that were made up. On a screen a
  // traveller uses to decide which bus to take, that is worse than an
  // empty list: the app told them a 21:30 Garuda costs Rs 450 and
  // nothing anywhere said otherwise until they tried to board it.
  //
  // An empty list is honest, and the app answers it with the real
  // booking sites - see BookBusSheet.
  if (type === "bus") {
    return res.json([]);
  }

  return res.json(getDemoOptions(from, to, type));
});

// GET /api/transport/train-fares?train=12735&from=SC&to=YPR&date=2026-11-06&classes=3A,CC
//
// One train's classes priced, when someone taps "tap for the fare" on
// the compare screen: [{ code, fare, live }] for each class it has,
// { code, missing: true } for each it doesn't, { code, fare: null }
// when RailRadar can't be asked right now. Each answer is kept six
// hours, so the next traveller costs nothing.
app.get("/api/transport/train-fares", async (req, res) => {
  const train = String(req.query.train || "");
  const from = String(req.query.from || "").toUpperCase();
  const to = String(req.query.to || "").toUpperCase();
  const date = String(req.query.date || "");
  const classes = [...new Set(String(req.query.classes || "").toUpperCase().split(","))]
    .filter((c) => railradar.CLASS_CODES.has(c))
    .slice(0, 6);

  if (!/^\d{5}$/.test(train) || !/^[A-Z]{1,5}$/.test(from) || !/^[A-Z]{1,5}$/.test(to) ||
      !isValidDate(date) || !classes.length) {
    return res.status(400).json({ success: false, message: "train, from, to, date and classes are required." });
  }

  if (!railradar.isEnabled) {
    return res.json(classes.map((code) => ({ code, fare: null })));
  }

  const key = (code) => `tfare:${train}:${from}:${to}:${date}:${code}`;
  const kept = new Map();

  for (const code of classes) {
    const hit = await readFareCache(key(code), TRAIN_FARE_KEEP_MS);

    if (hit && hit.length) kept.set(code, hit[0]);
  }

  const ask = classes.filter((code) => !kept.has(code));

  if (ask.length && fareLookupLimited(clientIp(req))) {
    return res.json(classes.map((code) => kept.get(code) || { code, fare: null }));
  }

  try {
    const fresh = ask.length
      ? await withTimeout(
          (signal) =>
            railradar.trainFares({
              trainNumber: train,
              originCode: from,
              destCode: to,
              date,
              classes: ask,
              signal,
              canCall: railradarBudget,
            }),
          12000
        )
      : [];

    for (const answer of fresh) {
      if (answer.fare != null || answer.missing) {
        kept.set(answer.code, answer);
        await writeFareCache(key(answer.code), [answer]);
      }
    }
  } catch (err) {
    console.warn("[train] class fares failed:", err.message);
  }

  return res.json(classes.map((code) => kept.get(code) || { code, fare: null }));
});

// GET /api/transport/days?fromCity=Hyderabad&destination=Bengaluru&month=2026-11
//
// Each day's cheapest flight in a month, for the strip of days above the
// flights (Lokesh, 25 Oct 2026, from a flight-search app's screen):
// [{ "date": "2026-11-06", "price": 3120 }]. Travelpayouts only - an
// empty list, with X-Fare-Status "unavailable", until its token is set.
app.get("/api/transport/days", async (req, res) => {
  const { fromCity, destination, month } = req.query;

  if (!fromCity || !destination || !/^\d{4}-(0[1-9]|1[0-2])$/.test(String(month || ""))) {
    return res.status(400).json({ success: false, message: "fromCity, destination and month (YYYY-MM) are required." });
  }

  if (!flightProvider.pricesByDay) {
    res.set("X-Fare-Status", "unavailable");
    return res.json([]);
  }

  const originHub = hubFor("flight", resolveLocation(normalize(fromCity)), point(req.query.fromLat, req.query.fromLng));
  const destHub = hubFor("flight", resolveLocation(normalize(destination)), point(req.query.toLat, req.query.toLng));

  if (!originHub?.code || !destHub?.code || originHub.code === destHub.code) {
    res.set("X-Fare-Status", "none");
    return res.json([]);
  }

  const cacheKey = `days:${originHub.code}:${destHub.code}:${month}`;
  const fresh = await readFareCache(cacheKey, FARE_CACHE_FRESH_MS);

  if (fresh) {
    res.set("X-Fare-Status", "cached");
    return res.json(fresh);
  }

  if (fareLookupLimited(clientIp(req))) {
    const stale = await readFareCache(cacheKey, FARE_CACHE_STALE_MS);

    res.set("X-Fare-Status", stale ? "cached" : "unavailable");
    return res.json(stale || []);
  }

  try {
    const days = await withTimeout(
      (signal) => flightProvider.pricesByDay({ originCode: originHub.code, destCode: destHub.code, month, signal }),
      12000
    );

    await writeFareCache(cacheKey, days);
    res.set("X-Fare-Status", "live");
    return res.json(days);
  } catch (err) {
    console.warn("[flight] days lookup failed:", err.message);

    const stale = await readFareCache(cacheKey, FARE_CACHE_STALE_MS);

    res.set("X-Fare-Status", stale ? "cached" : "unavailable");
    return res.json(stale || []);
  }
});

// ==============================================================
// DEMO TRANSPORT CATALOGUE
// ==============================================================
// The app offers three destinations but only Ananthagiri had any
// transport, so Tirupati and Araku returned an empty list and the
// planner dead-ended with "unable to load transport options" - two
// thirds of the catalogue unbookable.
//
// Kept as data rather than more if-blocks so another destination is
// a few lines, not another 150.
//
// Origins are matched loosely: the old exact-string check on
// "hyderabad" meant "Secunderabad" or "Hyd" returned nothing.
//
// Used as the sole source for Bus/Car (no live provider exists for
// those) and as the fallback for Train/Flight - see the live-provider
// block in the route above.
function getDemoOptions(from, to, type) {
  const HYDERABAD = [
    "hyderabad", "hyderabad, telangana", "hyd",
    "secunderabad", "hitech city", "gachibowli",
  ];

  const CATALOGUE = [
    {
      origins: HYDERABAD,
      destinations: ["tirupati", "tirumala", "tirupati, andhra pradesh"],
      bus: [
        {
          id: "bus_hyd_tpt_001",
          provider: "APSRTC",
          operatorName: "APSRTC Garuda Plus",
          transportType: "Bus",
          vehicleType: "AC Sleeper",
          departure: "6:00 PM",
          arrival: "6:30 AM",
          duration: "12h 30m",
          price: 1250,
          isGovernment: true,
          boardingPoints: [
            { id: "hyd_b1", name: "MGBS Hyderabad", time: "6:00 PM" },
            { id: "hyd_b2", name: "LB Nagar", time: "6:40 PM" },
          ],
          droppingPoints: [
            { id: "tpt_d1", name: "Tirupati Bus Stand", time: "6:30 AM" },
          ],
          routeNote:
            "Overnight journey. Tirumala is a further 22 km uphill by APSRTC ghat bus or taxi.",
        },
        {
          id: "bus_hyd_tpt_002",
          provider: "TGSRTC",
          operatorName: "TGSRTC Rajadhani",
          transportType: "Bus",
          vehicleType: "AC Semi-Sleeper",
          departure: "8:30 PM",
          arrival: "8:45 AM",
          duration: "12h 15m",
          price: 980,
          isGovernment: true,
          boardingPoints: [
            { id: "hyd_b3", name: "MGBS Hyderabad", time: "8:30 PM" },
            { id: "hyd_b4", name: "Dilsukhnagar", time: "9:00 PM" },
          ],
          droppingPoints: [
            { id: "tpt_d2", name: "Tirupati Bus Stand", time: "8:45 AM" },
          ],
          routeNote: "Overnight journey. Carry a light blanket - AC runs cold.",
        },
      ],
      train: [
        {
          id: "train_hyd_tpt_001",
          provider: "Indian Railways",
          operatorName: "Narayanadri Express (12734)",
          transportType: "Train",
          vehicleType: "Sleeper / 3A",
          departure: "6:05 PM",
          arrival: "6:20 AM",
          duration: "12h 15m",
          price: 545,
          isGovernment: true,
          boardingPoints: [
            { id: "hyd_t1", name: "Secunderabad Junction", time: "6:05 PM" },
            { id: "hyd_t2", name: "Kacheguda", time: "6:35 PM" },
          ],
          droppingPoints: [
            { id: "tpt_t1", name: "Tirupati Main", time: "6:20 AM" },
          ],
          routeNote:
            "Book well ahead - this route fills fast during festival weeks.",
        },
      ],
      flight: [
        {
          id: "flight_hyd_tpt_001",
          provider: "IndiGo",
          operatorName: "IndiGo 6E-7431",
          transportType: "Flight",
          vehicleType: "Economy",
          departure: "7:20 AM",
          arrival: "8:35 AM",
          duration: "1h 15m",
          price: 4100,
          isGovernment: false,
          boardingPoints: [
            { id: "hyd_f1", name: "Rajiv Gandhi Intl (HYD)", time: "5:50 AM" },
          ],
          droppingPoints: [
            { id: "tpt_f1", name: "Tirupati Airport (TIR)", time: "8:35 AM" },
          ],
          routeNote: "Airport is 15 km from Tirupati town.",
        },
      ],
    },
    {
      origins: HYDERABAD,
      destinations: ["araku", "araku valley", "araku valley, andhra pradesh"],
      bus: [
        {
          id: "bus_hyd_araku_001",
          provider: "APSRTC",
          operatorName: "APSRTC Indra AC",
          transportType: "Bus",
          vehicleType: "AC Sleeper",
          departure: "5:30 PM",
          arrival: "7:00 AM",
          duration: "13h 30m",
          price: 1400,
          isGovernment: true,
          boardingPoints: [
            { id: "hyd_ab1", name: "MGBS Hyderabad", time: "5:30 PM" },
            { id: "hyd_ab2", name: "Uppal", time: "6:10 PM" },
          ],
          droppingPoints: [
            { id: "vtz_d1", name: "Visakhapatnam RTC Complex", time: "7:00 AM" },
          ],
          routeNote:
            "Bus reaches Visakhapatnam. Araku is a further 115 km - the hill train or a taxi covers it in about 3 hours.",
        },
      ],
      train: [
        {
          id: "train_hyd_araku_001",
          provider: "Indian Railways",
          operatorName: "Godavari Express (12728) + Kirandul Passenger",
          transportType: "Train",
          vehicleType: "Sleeper",
          departure: "5:15 PM",
          arrival: "1:30 PM",
          duration: "20h 15m",
          price: 610,
          isGovernment: true,
          boardingPoints: [
            { id: "hyd_at1", name: "Secunderabad Junction", time: "5:15 PM" },
          ],
          droppingPoints: [
            { id: "araku_t1", name: "Araku Station", time: "1:30 PM" },
          ],
          routeNote:
            "Change at Visakhapatnam for the Kirandul Passenger - 58 tunnels and 84 bridges through the Eastern Ghats. Sit on the left for the best views.",
        },
      ],
      flight: [
        {
          id: "flight_hyd_araku_001",
          provider: "IndiGo",
          operatorName: "IndiGo 6E-267",
          transportType: "Flight",
          vehicleType: "Economy",
          departure: "9:10 AM",
          arrival: "10:25 AM",
          duration: "1h 15m",
          price: 3850,
          isGovernment: false,
          boardingPoints: [
            { id: "hyd_af1", name: "Rajiv Gandhi Intl (HYD)", time: "7:40 AM" },
          ],
          droppingPoints: [
            { id: "vtz_f1", name: "Visakhapatnam Airport (VTZ)", time: "10:25 AM" },
          ],
          routeNote:
            "Flight lands at Visakhapatnam. Araku is a further 115 km by road, roughly 3 hours.",
        },
      ],
    },
  ];

  for (const route of CATALOGUE) {
    const originMatches = route.origins.some((o) => from === o || from.startsWith(o));
    const destMatches = route.destinations.some((d) => to === d || to.startsWith(d));

    if (originMatches && destMatches) {
      const options = route[type];

      if (options && options.length) {
        return options;
      }

      // The pair is known but not by this mode - say so rather than
      // returning an empty list the app reads as a failure.
      return [];
    }
  }

  // ==========================================================
  // HYDERABAD → ANANTHAGIRI HILLS
  // ==========================================================

  const isHyderabadToAnanthagiri =
    (from === "hyderabad" || from === "hyderabad, telangana") &&
    (
      to === "ananthagiri hills" ||
      to === "ananthagiri" ||
      to === "ananthagiri hills, telangana"
    );

  // ----------------------------------------------------------
  // BUS
  // ----------------------------------------------------------

  if (isHyderabadToAnanthagiri && type === "bus") {
    return [
      {
        id: "bus_hyd_vikarabad_001",
        provider: "TGSRTC",
        operatorName: "TGSRTC Express",
        transportType: "Bus",
        vehicleType: "Express",

        departure: "6:30 AM",
        arrival: "8:30 AM",
        duration: "2h 00m",

        price: 180,

        isGovernment: true,

        boardingPoints: [
          {
            id: "hyd_board_001",
            name: "MGBS Hyderabad",
            time: "6:00 AM",
          },
          {
            id: "hyd_board_002",
            name: "Mehdipatnam",
            time: "6:15 AM",
          },
          {
            id: "hyd_board_003",
            name: "Shamshabad",
            time: "6:45 AM",
          },
        ],

        droppingPoints: [
          {
            id: "vikarabad_drop_001",
            name: "Vikarabad Bus Stand",
            time: "8:30 AM",
          },
        ],

        routeNote:
          "Bus reaches Vikarabad. An additional local taxi/cab may be required to reach Ananthagiri Hills.",
      },

      {
        id: "bus_hyd_vikarabad_002",
        provider: "TGSRTC",
        operatorName: "TGSRTC Super Luxury",
        transportType: "Bus",
        vehicleType: "Super Luxury",

        departure: "8:00 AM",
        arrival: "10:00 AM",
        duration: "2h 00m",

        price: 220,

        isGovernment: true,

        boardingPoints: [
          {
            id: "hyd_board_004",
            name: "MGBS Hyderabad",
            time: "7:30 AM",
          },
          {
            id: "hyd_board_005",
            name: "Mehdipatnam",
            time: "7:45 AM",
          },
        ],

        droppingPoints: [
          {
            id: "vikarabad_drop_002",
            name: "Vikarabad Bus Stand",
            time: "10:00 AM",
          },
        ],

        routeNote:
          "Bus reaches Vikarabad. An additional local taxi/cab may be required to reach Ananthagiri Hills.",
      },

      {
        id: "bus_hyd_vikarabad_003",
        provider: "Private Bus",
        operatorName: "Vikarabad Express",
        transportType: "Bus",
        vehicleType: "AC Seater",

        departure: "10:30 AM",
        arrival: "12:30 PM",
        duration: "2h 00m",

        price: 250,

        isGovernment: false,

        boardingPoints: [
          {
            id: "hyd_board_006",
            name: "Mehdipatnam",
            time: "10:00 AM",
          },
          {
            id: "hyd_board_007",
            name: "Tolichowki",
            time: "10:15 AM",
          },
        ],

        droppingPoints: [
          {
            id: "vikarabad_drop_003",
            name: "Vikarabad Bus Stand",
            time: "12:30 PM",
          },
        ],

        routeNote:
          "Bus reaches Vikarabad. An additional local taxi/cab may be required to reach Ananthagiri Hills.",
      },
    ];
  }

  // ==========================================================
  // HYDERABAD → ANANTHAGIRI HILLS
  // TRAIN
  // ==========================================================

  if (isHyderabadToAnanthagiri && type === "train") {
    return [
      {
        id: "train_hyd_vikarabad_001",

        provider: "Indian Railways",
        operatorName: "Hyderabad → Vikarabad",

        transportType: "Train",
        vehicleType: "General / Second Sitting",

        departure: "7:00 AM",
        arrival: "8:30 AM",
        duration: "1h 30m",

        price: 120,

        isGovernment: true,

        boardingPoints: [
          {
            id: "train_board_001",
            name: "Secunderabad",
            time: "7:00 AM",
          },
        ],

        droppingPoints: [
          {
            id: "train_drop_001",
            name: "Vikarabad Junction",
            time: "8:30 AM",
          },
        ],

        routeNote:
          "From Vikarabad Junction, local transport may be required to reach Ananthagiri Hills.",
      },
    ];
  }

  // ==========================================================
  // HYDERABAD → ANANTHAGIRI HILLS
  // FLIGHT
  // ==========================================================

  if (isHyderabadToAnanthagiri && type === "flight") {
    return [];
  }

  // ==========================================================
  // HYDERABAD → ANANTHAGIRI HILLS
  // CAR / CAB
  // ==========================================================

  if (
    isHyderabadToAnanthagiri &&
    (type === "car/cab" || type === "cab" || type === "car")
  ) {
    return [
      {
        id: "cab_hyd_ananthagiri_001",

        provider: "Batasari",
        operatorName: "Batasari Cab",

        transportType: "Car/Cab",
        vehicleType: "Sedan",

        departure: "Flexible",
        arrival: "Flexible",
        duration: "Approximately 2h 30m",

        price: 2500,

        isGovernment: false,

        boardingPoints: [],
        droppingPoints: [],

        routeNote:
          "Private cab from Hyderabad to Ananthagiri Hills.",
      },

      {
        id: "cab_hyd_ananthagiri_002",

        provider: "Batasari",
        operatorName: "Batasari SUV",

        transportType: "Car/Cab",
        vehicleType: "SUV",

        departure: "Flexible",
        arrival: "Flexible",
        duration: "Approximately 2h 30m",

        price: 3500,

        isGovernment: false,

        boardingPoints: [],
        droppingPoints: [],

        routeNote:
          "Private SUV from Hyderabad to Ananthagiri Hills.",
      },
    ];
  }

  // ==========================================================
  // HYDERABAD → VIJAYAWADA
  // ==========================================================

  const isHyderabadToVijayawada =
    (from === "hyderabad" || from === "hyderabad, telangana") &&
    (
      to === "vijayawada" ||
      to === "vijayawada, andhra pradesh"
    );

  // ----------------------------------------------------------
  // BUS
  // ----------------------------------------------------------

  if (isHyderabadToVijayawada && type === "bus") {
    return [
      {
        id: "apsrtc_hyd_vij_001",

        provider: "APSRTC",
        operatorName: "APSRTC Super Luxury",

        transportType: "Bus",
        vehicleType: "Super Luxury",

        departure: "8:00 AM",
        arrival: "1:00 PM",
        duration: "5h 00m",

        price: 450,

        isGovernment: true,

        boardingPoints: [
          {
            id: "apsrtc_board_001",
            name: "Hyderabad MGBS",
            time: "7:30 AM",
          },
          {
            id: "apsrtc_board_002",
            name: "LB Nagar",
            time: "7:45 AM",
          },
          {
            id: "apsrtc_board_003",
            name: "Hayathnagar",
            time: "8:00 AM",
          },
        ],

        droppingPoints: [
          {
            id: "apsrtc_drop_001",
            name: "Vijayawada Bus Station",
            time: "1:00 PM",
          },
          {
            id: "apsrtc_drop_002",
            name: "Benz Circle",
            time: "1:15 PM",
          },
        ],
      },

      {
        id: "tgsrtc_hyd_vij_001",

        provider: "TGSRTC",
        operatorName: "TGSRTC Express",

        transportType: "Bus",
        vehicleType: "Express",

        departure: "9:00 AM",
        arrival: "2:30 PM",
        duration: "5h 30m",

        price: 500,

        isGovernment: true,

        boardingPoints: [
          {
            id: "tgsrtc_board_001",
            name: "MGBS Hyderabad",
            time: "8:30 AM",
          },
          {
            id: "tgsrtc_board_002",
            name: "Kukatpally",
            time: "8:50 AM",
          },
        ],

        droppingPoints: [
          {
            id: "tgsrtc_drop_001",
            name: "Vijayawada Bus Station",
            time: "2:30 PM",
          },
          {
            id: "tgsrtc_drop_002",
            name: "Benz Circle",
            time: "2:45 PM",
          },
        ],
      },

      {
        id: "orange_hyd_vij_001",

        provider: "Orange Travels",
        operatorName: "Orange Travels",

        transportType: "Bus",
        vehicleType: "AC Sleeper",

        departure: "8:30 PM",
        arrival: "7:00 AM",
        duration: "10h 30m",

        price: 850,

        isGovernment: false,

        boardingPoints: [
          {
            id: "orange_board_001",
            name: "Kukatpally",
            time: "7:45 PM",
          },
          {
            id: "orange_board_002",
            name: "Lakdikapul",
            time: "8:15 PM",
          },
          {
            id: "orange_board_003",
            name: "MGBS Hyderabad",
            time: "8:30 PM",
          },
        ],

        droppingPoints: [
          {
            id: "orange_drop_001",
            name: "Vijayawada Bus Station",
            time: "7:00 AM",
          },
          {
            id: "orange_drop_002",
            name: "Benz Circle",
            time: "7:15 AM",
          },
        ],
      },

      {
        id: "vrl_hyd_vij_001",

        provider: "VRL Travels",
        operatorName: "VRL Travels",

        transportType: "Bus",
        vehicleType: "AC Seater",

        departure: "7:00 PM",
        arrival: "6:30 AM",
        duration: "11h 30m",

        price: 780,

        isGovernment: false,

        boardingPoints: [
          {
            id: "vrl_board_001",
            name: "Kukatpally",
            time: "6:15 PM",
          },
          {
            id: "vrl_board_002",
            name: "Lakdikapul",
            time: "6:45 PM",
          },
        ],

        droppingPoints: [
          {
            id: "vrl_drop_001",
            name: "Vijayawada Bus Station",
            time: "6:30 AM",
          },
          {
            id: "vrl_drop_002",
            name: "Benz Circle",
            time: "6:45 AM",
          },
        ],
      },
    ];
  }

  // ==========================================================
  // UNSUPPORTED ROUTE
  // ==========================================================

  console.log(
    `No demo transport available for ${from} → ${to} (${type})`
  );

  return [];
}

// ============================================================
// 404 HANDLER
// ============================================================

app.use((req, res) => {
  res.status(404).json({
    success: false,
    message: "API endpoint not found.",
  });
});

// ============================================================
// ERROR HANDLER
// ============================================================

app.use(async (err, req, res, next) => {
  // A bad request (malformed JSON, a body too large) is the caller's
  // mistake, not a failure worth waking the owner for.
  const status = Number(err?.status || err?.statusCode) || 500;

  if (status < 500) {
    return res.status(status).json({
      success: false,
      message: "Bad request.",
    });
  }

  console.error("Backend error:", err);

  await alertOwner({
    summary: `Server error on ${req.method} ${req.path}`,
    detail: String(err?.stack || err).slice(0, 3000),
    area: "backend",
    severity: "high",
  });

  res.status(500).json({
    success: false,
    message: "Internal server error.",
  });
});

// ============================================================
// SERVER
// ============================================================

const PORT = process.env.PORT || 3000;

// On Vercel the platform owns the listener: the app is exported and
// invoked per request. Calling listen() there would bind a port nobody
// is listening to. Locally, `node server.js` still starts a server.
if (require.main === module) {
  app.listen(PORT, () => {
    console.log("");
    console.log("==============================================");
    console.log("Batasari backend is running");
    console.log(`http://localhost:${PORT}`);
    console.log("==============================================");
  });
}

module.exports = app;