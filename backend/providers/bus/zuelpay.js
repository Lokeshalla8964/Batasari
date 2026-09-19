// ============================================================
// ZUELPAY BUS PROVIDER
// ============================================================
//
// Real bus inventory: private operators and state RTCs, with live seat
// maps and a real PNR. Replaces the hand-written demo catalogue in
// server.js for any route it covers.
//
// Shaped like providers/railradar.js and providers/flight/*: every
// function returns null when the provider is not configured or the call
// fails, and the caller falls back to demo data rather than showing an
// error. A traveller should never see "provider unavailable" - they
// should see the app working, with fares labelled for what they are.
//
// STATUS: not yet reachable from this server.
// -------------------------------------------
// Every documented path returns Laravel's route-not-found 404 from our
// IP, with and without credentials, and identical byte-for-byte to an
// unauthenticated request - so the credentials are never even
// evaluated. The API root answers 200 and echoes back
// {"your ip": ...}, which is what an IP-allowlisted B2B API does.
// Almost certainly our egress IP needs allowlisting by ZuelPay, or the
// account is issued a different base URL. Ask them for both.
//
// Until then ZUELPAY_TOKEN stays unset, this file returns null, and
// nothing changes for users.
//
// ------------------------------------------------------------
// WHAT THEIR TEST DATA ALREADY SHOWS
// ------------------------------------------------------------
// Handled below, because each one is a real trap:
//
//   fare: "1216,1152"   A comma-joined list of fare classes, not a
//                       number. Also seen as "0.0".
//   availableSeats: 0   Returned alongside a fare of 0.0 - a service
//                       that exists but cannot be sold.
//   droppingPoints:null Present on some services, null on others.
//   cancellationPolicy  A JSON-encoded string, not an object.
//   times               "11:00 PM", "08:00:00 PM" and "07:00PM" all
//                       appear, sometimes within one service.
//   totalFareWithTaxes  What the passenger actually pays. `fare` is
//                       the pre-tax figure and must never be charged.

const BASE_URL = process.env.ZUELPAY_BASE_URL || "https://api.zuelpay.in";
const TOKEN = process.env.ZUELPAY_TOKEN;
const CHECKSUM = process.env.ZUELPAY_CHECKSUM;

const TIMEOUT_MS = 15000;

function isConfigured() {
  return Boolean(TOKEN && CHECKSUM);
}

// ------------------------------------------------------------
// TRANSPORT
// ------------------------------------------------------------

async function call(path, body) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), TIMEOUT_MS);

  try {
    // Their documented examples use GET with a JSON body, which is
    // unusual but is what the API expects - fetch permits it.
    const response = await fetch(`${BASE_URL}${path}`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Token: TOKEN,
        checkSum: CHECKSUM,
      },
      body: JSON.stringify(body),
      signal: controller.signal,
    });

    if (!response.ok) {
      console.error(`[zuelpay] ${path} HTTP ${response.status}`);
      return null;
    }

    const data = await response.json();

    if (data?.apiStatus?.success !== true) {
      console.error(
        `[zuelpay] ${path} refused:`,
        data?.apiStatus?.message ?? "no message"
      );
      return null;
    }

    return data;
  } catch (error) {
    console.error(`[zuelpay] ${path} failed:`, error.message);
    return null;
  } finally {
    clearTimeout(timer);
  }
}

// ------------------------------------------------------------
// NORMALISERS
// ------------------------------------------------------------

/// "1216,1152" -> 1152. "0.0" -> null. 1280 -> 1280.
///
/// The lowest class is what gets shown, because that is the number the
/// traveller is comparing against every other bus in the list; the seat
/// map then prices each berth individually. Zero means the operator
/// published no sellable fare, which is not the same as free.
function lowestFare(fare) {
  if (fare === null || fare === undefined) return null;

  const numbers = String(fare)
    .split(",")
    .map((part) => Number(String(part).trim()))
    .filter((n) => Number.isFinite(n) && n > 0);

  return numbers.length ? Math.min(...numbers) : null;
}

/// "08:00:00 PM" / "07:00PM" / "11:00 PM" -> "8:00 PM".
///
/// All three shapes appear in one response. Left untouched if it does
/// not parse - a time we do not recognise is better shown as the
/// operator wrote it than silently blanked.
function normaliseTime(value) {
  if (!value) return "";

  const match = /^(\d{1,2}):(\d{2})(?::\d{2})?\s*([AP]M)$/i.exec(
    String(value).trim()
  );

  if (!match) return String(value).trim();

  const hour = Number(match[1]);

  return `${hour}:${match[2]} ${match[3].toUpperCase()}`;
}

/// 795 -> "13h 15m"
function formatDuration(minutes) {
  const total = Number(minutes);

  if (!Number.isFinite(total) || total <= 0) return "";

  const hours = Math.floor(total / 60);
  const mins = total % 60;

  return mins ? `${hours}h ${mins}m` : `${hours}h`;
}

function mapPoints(points) {
  if (!Array.isArray(points)) return [];

  return points.map((p) => ({
    id: String(p.id ?? ""),
    // Their `location` runs address, landmark and phone numbers
    // together with commas. The first segment is the recognisable place
    // name, which is what belongs in a list; the rest stays available
    // as `address` for the confirmation screen.
    name: String(p.location ?? "").split(",")[0].trim(),
    address: String(p.location ?? "").trim(),
    time: normaliseTime(p.time),
  }));
}

/// The cancellation policy arrives as a JSON-encoded string.
function parseCancellation(raw) {
  if (!raw) return [];

  try {
    const parsed = typeof raw === "string" ? JSON.parse(raw) : raw;
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

// ------------------------------------------------------------
// SEARCH
// ------------------------------------------------------------

/// Buses on a route, in the app's TransportModel shape.
///
/// Returns null when unconfigured or on failure, so the caller falls
/// back to demo data. An empty array is different and meaningful: the
/// provider answered and has nothing on this route.
async function searchBuses({ fromCity, destination, departureDate }) {
  if (!isConfigured()) return null;

  const data = await call("/travel/bus/searchBus", {
    sourceCity: fromCity,
    destinationCity: destination,
    doj: departureDate,
  });

  if (!data) return null;

  const buses = Array.isArray(data.apiAvailableBuses)
    ? data.apiAvailableBuses
    : [];

  return buses
    .map((bus) => {
      const price = lowestFare(bus.fare);
      const seats = Number(bus.availableSeats);

      // A service with no sellable fare or no free seat is not an
      // option, whatever the provider chose to return. Showing it means
      // a traveller taps it and finds nothing to book.
      if (price === null || !Number.isFinite(seats) || seats <= 0) {
        return null;
      }

      return {
        // routeScheduleId and inventoryType are both required to fetch
        // a seat map, so the id has to carry both.
        id: `zuel_${bus.inventoryType}_${bus.routeScheduleId}`,
        routeScheduleId: String(bus.routeScheduleId ?? ""),
        inventoryType: Number(bus.inventoryType ?? 0),

        provider: "ZuelPay",
        operatorName: String(bus.operatorName ?? "Bus operator"),
        transportType: "Bus",
        vehicleType: String(bus.busType ?? "Bus"),

        departure: normaliseTime(bus.departureTime),
        arrival: normaliseTime(bus.arrivalTime),
        duration: formatDuration(bus.durationInMins),

        price,
        availableSeats: seats,

        isGovernment: bus.isRTC === true,

        // Real inventory, so the app stops labelling it demo data.
        isLive: true,

        // What Batasari earns on this booking, as the provider reports
        // it. Not shown to travellers; it is here so the booking record
        // can say what the margin actually was rather than assuming a
        // flat rate - the test data alone ranges from 0% to 9%.
        commissionPercent: Number(bus.commPCT ?? 0),

        boardingPoints: mapPoints(bus.boardingPoints),
        droppingPoints: mapPoints(bus.droppingPoints),

        cancellationPolicy: parseCancellation(bus.cancellationPolicy),
        amenities: Array.isArray(bus.busAmenities) ? bus.busAmenities : [],

        mTicketAllowed: bus.mTicketAllowed === true,
        idProofRequired: bus.idProofRequired === true,

        // Whether single seats can be given up, or it is the whole
        // ticket or nothing. Operator-set and varies by service, so it
        // has to travel with the bus rather than be assumed - offering
        // a per-seat cancel the operator forbids means a refund the
        // traveller was promised and will not get.
        partialCancellationAllowed: bus.partialCancellationAllowed === true,
      };
    })
    .filter(Boolean);
}

// ------------------------------------------------------------
// SEAT MAP
// ------------------------------------------------------------

/// The seat layout for one service.
///
/// zIndex is the deck: 0 lower, 1 upper. The app's own seat model calls
/// that `deck`, so it is translated here rather than leaking a provider
/// field name into the UI.
async function seatLayout({
  fromCity,
  destination,
  departureDate,
  routeScheduleId,
  inventoryType,
}) {
  if (!isConfigured()) return null;

  const data = await call("/travel/bus/seatLayout", {
    sourceCity: fromCity,
    destinationCity: destination,
    doj: departureDate,
    routeScheduleId: String(routeScheduleId),
    inventoryType: String(inventoryType ?? 0),
  });

  if (!data) return null;

  const seats = Array.isArray(data.seats) ? data.seats : [];

  return {
    serviceTaxApplicable: data.serviceTaxApplicable === true,

    seats: seats.map((seat) => ({
      id: String(seat.id ?? ""),
      label: String(seat.id ?? ""),

      deck: Number(seat.zIndex ?? 0) === 1 ? "upper" : "lower",
      row: Number(seat.row ?? 0),
      column: Number(seat.column ?? 0),

      // length 2 is a berth, length 1 a seat. The provider also sends
      // `sleeper`, but their test data has it false on every seat of a
      // bus whose type is "AC Sleeper", so the geometry is the more
      // reliable signal.
      kind: Number(seat.length ?? 1) >= 2 ? "sleeper" : "seater",

      // What the passenger pays. `fare` excludes service tax and must
      // never be the number charged - the two differ by ~5% here.
      price: Number(seat.totalFareWithTaxes ?? seat.fare ?? 0),
      baseFare: Number(seat.fare ?? 0),
      taxAmount: Number(seat.serviceTaxAmount ?? 0),

      available: seat.available === true,
      ladiesOnly: seat.ladiesSeat === true,
      ac: seat.ac === true,
    })),
  };
}

// ------------------------------------------------------------
// BLOCK
// ------------------------------------------------------------

/// Holds seats while payment is taken. Returns the provider's response
/// untouched - the caller decides what to do with a failed block, and
/// swallowing the reason would make that impossible.
///
/// Called only after Batasari has the passenger details it needs. Note
/// their API wants a full boarding point object, not just its id.
async function blockSeat(payload) {
  if (!isConfigured()) return null;

  return call("/travel/bus/blockSeat", payload);
}

// ------------------------------------------------------------
// BOOK
// ------------------------------------------------------------

/// Turns a held block into a real ticket. This is the call that issues
/// the PNR, and the point of no return.
///
/// The order matters and is not negotiable:
///
///   blockSeat  -> holds the seats, returns blockTicketKey
///   Razorpay   -> take the money
///   bookSeat   -> issue the ticket
///
/// Booking before payment means issuing tickets nobody paid for.
/// Charging before blocking means taking money for a seat that may
/// already be gone by the time we ask for it. The block is what makes
/// the window safe, and it expires - so nothing may sit between the
/// payment succeeding and this call.
///
/// blockTicketKey goes in the query string while the same body is
/// resent, which is their design, not a mistake in ours.
///
/// Returns the provider response untouched. A failure here is the worst
/// case in the whole system - money taken, no ticket - and the caller
/// needs the real reason to refund against, not a flattened null.
async function bookSeat({ blockTicketKey, ...payload }) {
  if (!isConfigured()) return null;

  if (!blockTicketKey) {
    console.error("[zuelpay] bookSeat called without a blockTicketKey");
    return null;
  }

  return call(
    `/travel/bus/bookSeat?blockTicketKey=${encodeURIComponent(blockTicketKey)}`,
    payload
  );
}

// ------------------------------------------------------------
// CANCEL
// ------------------------------------------------------------

/// Calls ZuelPay's one documented cancellation endpoint.
///
/// Named as they name it. Whether it previews or executes is not
/// established by the material supplied - see normaliseCancellation -
/// so this function neither claims nor assumes either.
///
/// Keyed on etsTicketNo - the `etstnumber` from the booking response,
/// NOT the PNR the passenger sees. Those are different strings and only
/// this one works here, so it has to be stored at booking time or the
/// ticket becomes uncancellable through the API. See the note in
/// normaliseBooking below.
///
/// seatNbrsToCancel is a list, which is how partial cancellation works:
/// send the berths being given up, not the whole ticket.
async function cancelTicket({
  etsTicketNo,
  seatNbrsToCancel,
  bookedSeats,
  partialCancellationAllowed,
}) {
  if (!isConfigured()) return null;

  if (!etsTicketNo || !Array.isArray(seatNbrsToCancel) || !seatNbrsToCancel.length) {
    console.error("[zuelpay] cancelTicket needs etsTicketNo and seats");
    return null;
  }

  // Cancellation is not available on every ticket, and where it is, it
  // is not always available seat by seat. Both are the operator's
  // decision, not ours.
  //
  // Enforced here rather than trusted to the UI: this is the last point
  // before the request leaves, and a partial cancel sent against a
  // service that forbids it is the kind of call that either fails
  // confusingly or - worse - succeeds as a full cancellation and takes
  // seats the traveller meant to keep.
  if (partialCancellationAllowed === false && Array.isArray(bookedSeats)) {
    const givingUpEverything =
      seatNbrsToCancel.length === bookedSeats.length &&
      bookedSeats.every((seat) => seatNbrsToCancel.includes(seat));

    if (!givingUpEverything) {
      console.error(
        "[zuelpay] refused a partial cancel on a ticket that does not allow it:",
        etsTicketNo
      );

      // Refused here, before the request left. Marked as ours so it is
      // never mistaken for something ZuelPay said, and carries no
      // refund figures - we have not asked them and do not know.
      return {
        apiStatus: { success: false, message: "PARTIAL_CANCELLATION_NOT_ALLOWED" },
        cancellable: true,
        partiallyCancellable: false,
        refusedLocally: true,
      };
    }
  }

  return call("/travel/bus/cancelTicket", { etsTicketNo, seatNbrsToCancel });
}

// ------------------------------------------------------------
// BOOKING RESULT
// ------------------------------------------------------------

/// Flattens a bookSeat response into what the bookings row needs.
///
/// Three different identifiers come back and they are not
/// interchangeable, which is exactly the kind of thing that is obvious
/// today and expensive in six months:
///
///   buspnr / opPNR   what the passenger shows the driver
///   etstnumber       what cancelTicket needs - and ONLY this works
///   tlid             ZuelPay's own transaction id, for disputes
///
/// All three are stored. Keeping only the PNR - the one that looks like
/// the important one - would leave every ticket uncancellable.
function normaliseBooking(response) {
  if (!response) return null;

  const detail = response.BookingDetail ?? {};

  return {
    ok: response.status === "success" && detail?.apiStatus?.success === true,
    message: response.message ?? "",

    pnr: response.buspnr ?? detail.opPNR ?? null,
    etsTicketNo: detail.etstnumber ?? null,
    providerTxnId: response.tlid ?? null,

    totalFare: Number(detail.totalFare ?? 0),
    commissionPercent: Number(detail.commPCT ?? 0),

    // TEST or LIVE. Worth recording: a booking made against the
    // sandbox must never be mistaken for one someone can travel on.
    apiMode: response.api_mode ?? null,
  };
}

/// Flattens a cancelTicket response.
///
/// WHAT IS DOCUMENTED, AND WHAT IS NOT
/// -----------------------------------
/// The ZuelPay material supplied for this integration contains exactly
/// one cancellation endpoint - GET /travel/bus/cancelTicket, taking
/// etsTicketNo and seatNbrsToCancel - and one example response:
///
///   totalTicketFare, totalRefundAmount, cancelChargesPercentage,
///   cancellationCharges, apiStatus, cancellable, partiallyCancellable
///
/// There is NO separate quote, preview, cancellationCharges or
/// getRefund endpoint in it. So this code does not offer a preview
/// step, because there is no documented call that would perform one.
///
/// Whether cancelTicket previews or actually cancels is UNVERIFIED.
/// The response carries refund figures, which would suit either
/// reading, and nothing supplied settles it. That question must be put
/// to ZuelPay before any cancel action is wired to a button - see
/// CANCEL_BEHAVIOUR_UNVERIFIED below, which callers are expected to
/// surface rather than quietly ignore.
///
/// Every figure here comes from the provider. Absent fields stay null
/// rather than becoming 0: a refund of "nothing" and a refund of
/// "they did not say" are different answers, and showing the first
/// when the second is true tells a traveller they are owed nothing.
/// The untouched response is kept on `raw` so support can read exactly
/// what came back rather than what this function made of it.
function normaliseCancellation(response) {
  if (!response) return null;

  // Number("") is 0 and Number(null) is 0, which is precisely the
  // fabrication to avoid. Only a value that is actually present and
  // actually numeric survives.
  const money = (value) => {
    if (value === null || value === undefined || value === "") return null;

    const n = Number(value);

    return Number.isFinite(n) ? n : null;
  };

  return {
    ok: response.apiStatus?.success === true,
    message: response.apiStatus?.message ?? null,

    // Whether this ticket may be cancelled at all, and whether seats
    // may be given up individually. Both are the operator's decision.
    cancellable: response.cancellable === true,
    partiallyCancellable: response.partiallyCancellable === true,

    ticketFare: money(response.totalTicketFare),
    refundAmount: money(response.totalRefundAmount),
    charges: money(response.cancellationCharges),

    // Arrives as "25 %". Kept verbatim - it is shown to the traveller
    // and their string is already the sentence we would write.
    chargesLabel:
      response.cancelChargesPercentage === undefined ||
      response.cancelChargesPercentage === null
        ? null
        : String(response.cancelChargesPercentage).trim(),

    // TEST or LIVE, when present.
    apiMode: response.api_mode ?? null,

    // Whether this call previewed or executed is not established by
    // anything ZuelPay supplied. Carried on every result so a caller
    // cannot present the outcome as either without having decided.
    CANCEL_BEHAVIOUR_UNVERIFIED: true,

    // The provider's response exactly as received.
    raw: response,
  };
}

module.exports = {
  isConfigured,
  searchBuses,
  seatLayout,
  blockSeat,
  bookSeat,
  cancelTicket,
  normaliseBooking,
  normaliseCancellation,
  // exported for tests
  lowestFare,
  normaliseTime,
  formatDuration,
};
