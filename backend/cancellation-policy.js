// ============================================================
// CANCELLATION
// ============================================================
//
// Two stages, and the split matters:
//
//   1. BEFORE the traveller decides - built entirely from data already
//      in hand. The operator's cancellationPolicy and
//      partialCancellationAllowed arrive with every bus in searchBus,
//      cost nothing to read, and touch no network.
//
//   2. AT the moment they confirm - one call to ZuelPay's cancelTicket,
//      whose response carries the only refund figure anyone may treat
//      as real.
//
// WHY THE SPLIT IS BUILT THIS WAY
// -------------------------------
// The material supplied documents exactly one cancellation call:
//
//   GET /travel/bus/cancelTicket  { etsTicketNo, seatNbrsToCancel }
//
//   -> { totalTicketFare, totalRefundAmount, cancelChargesPercentage,
//        cancellationCharges, apiStatus, cancellable,
//        partiallyCancellable }
//
// Whether that previews or performs the cancellation is not stated
// anywhere supplied. The response says `cancellable: true` - a
// capability - rather than `cancelled: true`, and carries no
// cancellation reference or status change, which leans towards a
// quote. It is not proof.
//
// So this module never calls it to answer "what would cancelling
// cost?". That question is answered from stage 1. cancelTicket is
// called once, after the traveller has confirmed they want to cancel.
// That ordering is correct whichever way the endpoint behaves:
//
//   if it quotes   - nothing is lost; its figures are then shown as
//                    the confirmed outcome
//   if it cancels  - it was only ever called by someone who had
//                    already said yes
//
// NO INVENTED MONEY
// -----------------
// Stage 1 shows the operator's own percentages applied to a fare
// actually paid, labelled indicative throughout. Stage 2 shows only
// what ZuelPay returned. A figure that came from neither is never
// displayed.

// The unit of cutoffTime is not stated in anything supplied. Hours is
// the only reading consistent with the values seen, and it is recorded
// here as an assumption rather than buried in a calculation.
// Confirm with ZuelPay.
const CUTOFF_UNIT = "hours";

// ------------------------------------------------------------
// STAGE 1 - THE OPERATOR'S PUBLISHED TERMS
// ------------------------------------------------------------

/// Parses the JSON-encoded policy string that ships with each bus.
///
/// Keeps the operator's own wording alongside any numbers extracted, so
/// a display can always fall back to showing exactly what was written.
function parsePolicy(raw) {
  if (!raw) return { ok: false, reason: "no policy supplied", bands: [] };

  let parsed;

  try {
    parsed = typeof raw === "string" ? JSON.parse(raw) : raw;
  } catch {
    return { ok: false, reason: "policy was not valid JSON", bands: [], raw };
  }

  if (!Array.isArray(parsed) || !parsed.length) {
    return { ok: false, reason: "policy was empty", bands: [], raw };
  }

  return {
    ok: true,
    raw,
    unit: CUTOFF_UNIT,
    bands: parsed.map((entry) => {
      const label = String(entry.cutoffTime ?? "").trim();
      const percent = Number(entry.refundInPercentage);

      const range = /^(\d+(?:\.\d+)?)\s*-\s*(\d+(?:\.\d+)?)$/.exec(label);
      const single = /^(\d+(?:\.\d+)?)$/.exec(label);

      return {
        label,
        refundPercent: Number.isFinite(percent) ? percent : null,
        fromHours: range ? Number(range[1]) : single ? Number(single[1]) : null,
        toHours: range ? Number(range[2]) : null,
        // A bare number states no direction - "5" does not say whether
        // it means before or after. Flagged so nothing treats it as a
        // bound it was never declared to be.
        openEnded: Boolean(single),
      };
    }),
  };
}

function hoursUntil(departureAt, now = new Date()) {
  const departure =
    departureAt instanceof Date ? departureAt : new Date(departureAt);

  if (Number.isNaN(departure.getTime())) return null;

  return (departure.getTime() - now.getTime()) / 3600000;
}

/// Which band covers this moment, or why none does.
///
/// Reports gaps and conflicts rather than resolving them. Both are
/// real in ZuelPay's own test data: IntrCity's bands cover 0-24h and
/// 72h+ with nothing between, and its "72-72" (50%) contradicts its
/// bare "72" (100%). A traveller two days out is in a hole the
/// operator left, and inventing a number to fill it would be the one
/// thing this file must not do.
function bandFor(bands, hours) {
  if (hours === null) return { band: null, reason: "departure time unknown" };

  const matches = bands.filter(
    (b) =>
      b.fromHours !== null &&
      b.toHours !== null &&
      hours >= b.fromHours &&
      hours <= b.toHours
  );

  if (matches.length === 1) return { band: matches[0], reason: null };

  if (matches.length > 1) {
    return {
      band: null,
      reason:
        "the operator's terms give more than one refund for this time: " +
        matches.map((b) => `${b.label} -> ${b.refundPercent}%`).join(", "),
    };
  }

  const open = bands.filter((b) => b.openEnded);

  if (open.length) {
    return {
      band: null,
      reason:
        "the operator states a cutoff of " +
        open.map((b) => `${b.label} (${b.refundPercent}%)`).join(", ") +
        " without saying whether that is before or after departure",
    };
  }

  return {
    band: null,
    reason: "the operator's terms do not cover this point before departure",
  };
}

/// What to show BEFORE asking the traveller to confirm.
///
/// Touches no network. Every rupee figure is the operator's own
/// percentage applied to a fare actually paid, and every one of them is
/// indicative.
function previewCancellation({
  cancellationPolicy,
  partialCancellationAllowed,
  ticketFare,
  serviceFee = 0,
  departureAt,
  now = new Date(),
}) {
  const policy = parsePolicy(cancellationPolicy);
  const hours = hoursUntil(departureAt, now);

  const fare = Number(ticketFare);
  const fareKnown = Number.isFinite(fare) && fare > 0;

  const bands = policy.bands.map((band) => ({
    ...band,
    refundAmount:
      fareKnown && band.refundPercent !== null
        ? Math.round((fare * band.refundPercent) / 100)
        : null,
  }));

  const { band, reason } = policy.ok
    ? bandFor(policy.bands, hours)
    : { band: null, reason: policy.reason };

  const indicativeRefund =
    band && fareKnown && band.refundPercent !== null
      ? Math.round((fare * band.refundPercent) / 100)
      : null;

  return {
    stage: "preview",

    ticketFare: fareKnown ? fare : null,

    // Batasari's fee, which the operator's percentage has nothing to do
    // with. Stated separately and as non-refundable rather than folded
    // into a refund figure where it would quietly inflate it.
    serviceFee: {
      amount: Number.isFinite(Number(serviceFee)) ? Number(serviceFee) : 0,
      refundable: false,
      note: "Batasari's booking fee is not refunded on cancellation.",
    },

    policyAvailable: policy.ok,
    policyProblem: policy.ok ? null : policy.reason,
    cutoffUnit: CUTOFF_UNIT,
    cutoffUnitAssumed: true,
    bands,

    hoursUntilDeparture: hours === null ? null : Math.round(hours * 10) / 10,
    departed: hours !== null && hours < 0,

    applicableBand: band
      ? { label: band.label, refundPercent: band.refundPercent }
      : null,
    applicableBandUnknown: band ? null : reason,

    indicativeRefund,
    indicativeCancellationCharge:
      indicativeRefund !== null && fareKnown ? fare - indicativeRefund : null,

    partialCancellationAllowed: partialCancellationAllowed === true,

    refundConfirmed: false,
    disclaimer:
      "These are the operator's published terms. The refund is decided " +
      "by the operator when the cancellation is made and may differ " +
      "from the figures shown here.",
  };
}

// ------------------------------------------------------------
// STAGE 2 - WHAT ZUELPAY ACTUALLY RETURNED
// ------------------------------------------------------------

/// Reads a cancelTicket response.
///
/// Only the seven fields ZuelPay documents are read. Absent values stay
/// null rather than becoming 0 - Number("") and Number(null) are both
/// 0, and reporting a refund of nothing that the provider never sent is
/// the exact failure this whole file is arranged to avoid.
function readCancellationResponse(response) {
  if (!response) return null;

  const money = (value) => {
    if (value === null || value === undefined || value === "") return null;

    const n = Number(value);

    return Number.isFinite(n) ? n : null;
  };

  return {
    stage: "provider",

    ok: response.apiStatus?.success === true,
    message: response.apiStatus?.message ?? null,

    cancellable: response.cancellable === true,
    partiallyCancellable: response.partiallyCancellable === true,

    ticketFare: money(response.totalTicketFare),
    refundAmount: money(response.totalRefundAmount),
    charges: money(response.cancellationCharges),

    // "25 %" - kept verbatim, it is already the sentence we would show.
    chargesLabel:
      response.cancelChargesPercentage === null ||
      response.cancelChargesPercentage === undefined
        ? null
        : String(response.cancelChargesPercentage).trim(),

    apiMode: response.api_mode ?? null,

    // These figures came from the provider, so they are the ones that
    // may be shown as the outcome.
    refundConfirmed: response.apiStatus?.success === true,

    // Whether the call previewed or performed the cancellation is not
    // established by anything ZuelPay supplied. Carried through so a
    // caller states what it knows rather than what it assumes.
    behaviourUnverified: true,

    raw: response,
  };
}

module.exports = {
  parsePolicy,
  hoursUntil,
  bandFor,
  previewCancellation,
  readCancellationResponse,
  CUTOFF_UNIT,
};
