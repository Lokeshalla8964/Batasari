// ============================================================
// COUPONS AND MEMBERSHIP
// ============================================================
//
// All of this lives on the server on purpose. If the app worked out
// the discount and sent a final amount, anyone could apply "100% off"
// by editing one number in a request - a coupon system that trusts the
// client is not a coupon system.
//
// The app may ASK what a code is worth. Only this file decides.

// ============================================================
// MEMBERSHIP PRICING
// ============================================================
//
// Founding-member pricing: Rs 9 for 1 month and Rs 24 for 3 months,
// until Lokesh decides to end it - then set FOUNDING_PRICE_ON to false
// and everyone pays the standard rate.
//
// It used to end by itself once 200 people had ever had Premium, and
// free months (getting verified, friend codes) counted towards the 200.
// Lokesh, 12 Dec 2026: "not 200, I will tell you when to change it -
// up to then Rs 9 only is the offer", and the 3 months too.
//
// The app says "for early members" and shows no count. It never shows
// a number of spots, real or otherwise: a made-up count is false
// urgency, which India's dark-pattern guidelines (2023) prohibit.
//
// Both rates are per MONTH. Multi-month plans multiply these, then
// apply the plan's own discount.
const MEMBERSHIP_INTRO_PRICE = 9;
const MEMBERSHIP_STANDARD_PRICE = 29;

/// The founding price is on. Only Lokesh turns it off.
const FOUNDING_PRICE_ON = true;

/// No longer ends the founding price (see above); kept so the API's
/// shape doesn't change.
const INTRO_MEMBER_LIMIT = null;

// Kept as the old name so existing callers that just want "the
// current headline monthly price" keep working.
const MEMBERSHIP_PRICE = MEMBERSHIP_INTRO_PRICE;

const MEMBERSHIP_LABEL = "Batasari membership - 1 month";

// Plans a member can buy: one month, or three.
//
// Two choices rather than four. Six- and twelve-month plans asked a
// traveller to commit a year to an app they met a week ago, and a
// menu of four made the decision harder than the price did. One month
// is the "try it" plan; three months is the one worth recommending,
// and its discount is the reason.
//
// `discountPercent` is the saving versus paying the current monthly
// rate that many times, and is shown to the user as the reason to pick
// it. The founding price applies to both plans: while it runs, three
// months is Rs 27 less 10% = Rs 24; after it, Rs 87 less 10% = Rs 78.
// (Three months used to stay at Rs 78 during the offer - nearly three
// times the cost of three Rs 9 months, under a "SAVE 10%" label.)
const MEMBERSHIP_PLANS = [
  { id: "1m", months: 1, label: "1 month", discountPercent: 0 },
  { id: "3m", months: 3, label: "3 months", discountPercent: 10 },
];

/// Works out the current monthly rate and which plans are on offer.
///
/// memberCount is only reported back now: the founding price is on or
/// off by FOUNDING_PRICE_ON, not by how many members there are. It
/// still never comes from the client.
function membershipPricing(memberCount, foundingOn = FOUNDING_PRICE_ON) {
  const count = Number.isFinite(Number(memberCount)) ? Number(memberCount) : 0;

  const isIntro = foundingOn === true;

  const monthlyPrice = isIntro ? MEMBERSHIP_INTRO_PRICE : MEMBERSHIP_STANDARD_PRICE;

  const plans = MEMBERSHIP_PLANS
    .filter((plan) => isIntro || !plan.introOnly)
    .map((plan) => {
      const rate = isIntro ? MEMBERSHIP_INTRO_PRICE : MEMBERSHIP_STANDARD_PRICE;

      const undiscounted = rate * plan.months;

      const discountPercent = plan.discountPercent;

      const price = Math.round(undiscounted * (1 - discountPercent / 100));

      return {
        id: plan.id,
        months: plan.months,
        label: plan.label,
        price,
        undiscounted,
        discountPercent,
        // What one month effectively costs on this plan - the number
        // that actually tells a user whether the longer plan is worth
        // it. Kept to one decimal so "24.2/month" reads honestly
        // rather than rounding into a claim that isn't quite true.
        perMonth: Math.round((price / plan.months) * 10) / 10,
        savings: undiscounted - price,
      };
    });

  return {
    isIntro,
    monthlyPrice,
    memberCount: count,
    introLimit: INTRO_MEMBER_LIMIT,
    // No count of places: the offer doesn't end at a number any more.
    introSeatsLeft: 0,
    standardPrice: MEMBERSHIP_STANDARD_PRICE,
    plans,
  };
}

/// Resolves a plan id to its priced entry for the current member
/// count. Returns null for an unknown id, or for an intro-only plan
/// once intro pricing has ended - so a client can't keep buying the
/// founding offer by remembering its id.
function resolveMembershipPlan(planId, memberCount) {
  const pricing = membershipPricing(memberCount);

  const wanted = planId || "1m";

  return pricing.plans.find((plan) => plan.id === wanted) || null;
}

// ============================================================
// BOOKING SERVICE FEE (Batasari's commission)
// ============================================================
//
// Every booking - any transport type, or a hotel - costs the base
// price shown by the provider PLUS this fee. This is NOT the same
// number as MEMBERSHIP_PRICE above (that is what buying premium
// itself costs). This is the difference a booking costs depending
// on whether the payer already has premium.
//
// Percentage, not a flat rupee amount: a flat fee doesn't scale
// across this app's fare range (₹180 local bus to ₹4000+ flights),
// where a flat add-on would be negligible on one and punishing on
// the other. Percentage is what RedBus/MakeMyTrip/other OTAs do.
//
// Change these two numbers to change the fee everywhere - nothing
// else should ever hardcode a fee percentage or amount.
const SERVICE_FEE_FREE_PERCENT = 12;
const SERVICE_FEE_PREMIUM_PERCENT = 10;

/// Adds Batasari's service fee to a base booking amount. Uniform
/// across transport types and hotels - baseAmount is just "what the
/// provider charges," the caller decides what that number represents.
///
/// isPremium must already be resolved server-side by the caller -
/// this function trusts its input completely, so nothing may call it
/// with a client-asserted tier. See server.js's resolveTier().
///
/// Fee is rounded to the nearest rupee so the number shown to the
/// user and the number actually charged to Razorpay are always the
/// same integer - no fractional-paise drift between a display and a
/// charge.
function applyServiceFee({ baseAmount, isPremium }) {
  const base = Number(baseAmount);

  if (!Number.isFinite(base) || base <= 0) {
    return { ok: false, message: "A valid booking amount is required." };
  }

  const feePercent =
    isPremium === true ? SERVICE_FEE_PREMIUM_PERCENT : SERVICE_FEE_FREE_PERCENT;

  const fee = Math.round((base * feePercent) / 100);

  return { ok: true, base, feePercent, fee, total: base + fee };
}

/// Combines the booking service fee with an optional membership
/// purchase into one payable total. The one place a checkout total -
/// trip alone, trip+membership, or membership alone - is decided.
///
/// standalone=true means "membership only, no booking attached": the
/// service fee exists to price transport/hotel bookings, not to
/// price buying membership itself, so it is deliberately NOT applied
/// here - baseAmount is ignored entirely in this branch.
/// planId picks which membership plan is being bought (see
/// MEMBERSHIP_PLANS). memberCount must come from the database - it
/// decides whether intro or standard pricing applies, so a
/// client-supplied value would let anyone buy at the founding rate
/// forever. Both default safely: an unknown plan falls back to 1
/// month, and a missing count is treated as 0 (intro pricing), which
/// is only reachable if the count lookup itself failed.
function priceCheckout({
  baseAmount,
  isPremium,
  addMembership,
  standalone,
  planId,
  memberCount,
}) {
  const plan = resolveMembershipPlan(planId, memberCount)
    || resolveMembershipPlan("1m", memberCount);

  const membershipLabel = `Batasari membership - ${plan.label}`;

  if (standalone === true) {
    return {
      ok: true,
      base: 0,
      feePercent: 0,
      fee: 0,
      membership: plan.price,
      membershipLabel,
      membershipPlan: plan,
      total: plan.price,
    };
  }

  // Buying membership in THIS checkout earns the member rate on THIS
  // booking. Previously only an already-premium payer got 10%, so
  // ticking "Add Batasari Premium" charged the ₹29 and still billed
  // the 12% fee - the upsell promised "10% booking fee instead of
  // 12%" and the very transaction that bought it did not honour it.
  const paysMemberRate = isPremium === true || addMembership === true;

  const feeResult = applyServiceFee({
    baseAmount,
    isPremium: paysMemberRate,
  });

  if (!feeResult.ok) {
    return feeResult;
  }

  const membership = addMembership === true ? plan.price : 0;

  // What this same booking's fee would have cost at the non-member
  // rate, so the app can show the saving without hardcoding either
  // percentage. Null when there is nothing to compare against: an
  // existing member is already on the member rate, and an unticked
  // box is the non-member rate.
  const feeWithoutMembership =
    addMembership === true && isPremium !== true
      ? applyServiceFee({ baseAmount, isPremium: false }).fee
      : null;

  return {
    ok: true,
    base: feeResult.base,
    feePercent: feeResult.feePercent,
    fee: feeResult.fee,
    feeWithoutMembership,
    membership,
    membershipLabel: membership > 0 ? membershipLabel : null,
    membershipPlan: membership > 0 ? plan : null,
    total: feeResult.total + membership,
  };
}

// ------------------------------------------------------------
// COUPONS
// ------------------------------------------------------------
// Hardcoded for now. These move to a database table when one exists,
// so codes can be added without a deploy and usage can be capped per
// person. The shape below is deliberately the shape that table will
// have.

const COUPONS = [
  {
    code: "WELCOME100",
    type: "flat",
    value: 100,
    minAmount: 1000,
    description: "₹100 off your first trip",
    active: true,
  },
  {
    code: "FIRST10",
    type: "percent",
    value: 10,
    maxDiscount: 300,
    minAmount: 500,
    description: "10% off, up to ₹300",
    active: true,
  },
  {
    code: "ARAKU50",
    type: "flat",
    value: 50,
    minAmount: 500,
    description: "₹50 off",
    active: true,
  },
];

/// Works out what a code is worth against a given amount.
///
/// Returns a result object rather than throwing, because "this code is
/// expired" is a normal answer the user needs to read, not an error.
function applyCoupon(code, amountInRupees) {
  const cleaned = String(code ?? "").trim().toUpperCase();

  if (!cleaned) {
    return { valid: false, discount: 0, message: "Enter a coupon code." };
  }

  const coupon = COUPONS.find((c) => c.code === cleaned);

  if (!coupon || !coupon.active) {
    return {
      valid: false,
      discount: 0,
      message: "That code is not valid.",
    };
  }

  if (coupon.minAmount && amountInRupees < coupon.minAmount) {
    return {
      valid: false,
      discount: 0,
      message: `This code needs a minimum of ₹${coupon.minAmount}.`,
    };
  }

  let discount =
    coupon.type === "percent"
      ? Math.floor((amountInRupees * coupon.value) / 100)
      : coupon.value;

  if (coupon.maxDiscount) {
    discount = Math.min(discount, coupon.maxDiscount);
  }

  // Never discount below zero, and never let a coupon make a trip free
  // unless it was free already.
  discount = Math.max(0, Math.min(discount, amountInRupees));

  return {
    valid: true,
    discount,
    code: coupon.code,
    description: coupon.description,
    message: `₹${discount} off applied.`,
  };
}

/// The single place a payable total is decided.
///
/// The trip amount still arrives from the app, which is a known
/// weakness - see the note in server.js. The discount and the
/// membership add-on are decided here and cannot be influenced by the
/// request beyond choosing a code and a yes/no.
function quote({ amount, couponCode, addMembership }) {
  const base = Number(amount);

  if (!Number.isFinite(base) || base <= 0) {
    return { ok: false, message: "A valid payment amount is required." };
  }

  const coupon = couponCode
    ? applyCoupon(couponCode, base)
    : { valid: false, discount: 0 };

  const membership = addMembership === true ? MEMBERSHIP_PRICE : 0;

  const total = Math.max(0, base - coupon.discount + membership);

  return {
    ok: true,
    base,
    discount: coupon.discount,
    couponCode: coupon.valid ? coupon.code : null,
    couponMessage: couponCode ? coupon.message : null,
    couponValid: coupon.valid,
    membership,
    membershipLabel: membership > 0 ? MEMBERSHIP_LABEL : null,
    total,
  };
}

module.exports = {
  applyCoupon,
  quote,
  applyServiceFee,
  priceCheckout,
  membershipPricing,
  resolveMembershipPlan,
  MEMBERSHIP_PRICE,
  MEMBERSHIP_LABEL,
  MEMBERSHIP_INTRO_PRICE,
  MEMBERSHIP_STANDARD_PRICE,
  INTRO_MEMBER_LIMIT,
  FOUNDING_PRICE_ON,
  MEMBERSHIP_PLANS,
  SERVICE_FEE_FREE_PERCENT,
  SERVICE_FEE_PREMIUM_PERCENT,
};
