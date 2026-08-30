// Adapter for FlightAPI.io (https://flightapi.io) - the clearest
// self-serve, no-sales-call flight search API found during research.
// NOT chosen because Indian domestic carrier coverage is confirmed -
// it isn't, per their own docs. Swap FLIGHT_PROVIDER (see ./index.js)
// to a different adapter if this doesn't pan out.
//
// IMPORTANT: FlightAPI.io's public docs confirm the itineraries/legs/
// segments shape verbatim (request path, price field, leg timing/
// duration/stop_count) but do NOT publish the "carriers"/"places"
// lookup-table schema used to resolve airline names and airport names
// from the ids referenced in legs - resolveCarrier()/resolvePlace()
// below are a best-effort guess at their likely field names. THE
// FIRST THING TO DO once a real API key exists is log one raw
// response and fix these if the guessed field names are wrong.

const API_KEY = process.env.FLIGHTAPI_KEY;

const isEnabled = Boolean(API_KEY);

if (!isEnabled) {
  console.warn(
    "[flightapi] FLIGHTAPI_KEY not set - flight search will use demo data only."
  );
}

function resolveCarrier(carriers, id) {
  if (id === undefined || id === null) return null;

  const match = (carriers || []).find(
    (c) => c.id === id || c.carrier_id === id || c.Id === id
  );

  return match?.name || match?.Name || null;
}

function resolvePlace(places, id) {
  if (id === undefined || id === null) return { name: null };

  const match = (places || []).find(
    (p) => p.id === id || p.place_id === id || p.Id === id
  );

  return { name: match?.name || match?.Name || null };
}

function formatTime(isoString) {
  if (!isoString) return "";

  const date = new Date(isoString);

  if (Number.isNaN(date.getTime())) return "";

  return date.toLocaleTimeString("en-IN", {
    hour: "numeric",
    minute: "2-digit",
    hour12: true,
  });
}

function formatDuration(minutes) {
  if (!Number.isFinite(minutes)) return "";

  const hours = Math.floor(minutes / 60);
  const mins = minutes % 60;

  return `${hours}h ${String(mins).padStart(2, "0")}m`;
}

async function searchFlights({ originCode, destCode, date, signal }) {
  const url =
    `https://api.flightapi.io/onewaytrip/${API_KEY}/${originCode}/${destCode}` +
    `/${date}/1/0/0/Economy/INR`;

  const response = await fetch(url, { signal });
  const body = await response.json().catch(() => null);

  if (!response.ok || !body) {
    throw new Error(`FlightAPI request failed (${response.status})`);
  }

  const itineraries = body.itineraries || [];
  const legs = body.legs || [];
  const carriers = body.carriers || [];
  const places = body.places || [];

  const legById = new Map(legs.map((leg) => [leg.id, leg]));

  return itineraries
    .map((itinerary) => {
      const leg = legById.get(itinerary.leg_ids?.[0]);

      if (!leg) return null;

      const price = itinerary.pricing_options?.[0]?.price?.amount;

      // Don't show a flight with a fabricated or missing price.
      if (!Number.isFinite(price)) return null;

      const carrierName = resolveCarrier(carriers, leg.marketing_carrier_ids?.[0]);
      const originPlace = resolvePlace(places, leg.origin_place_id);
      const destPlace = resolvePlace(places, leg.destination_place_id);
      const stopCount = leg.stop_count || 0;

      return {
        id: `flightapi_${itinerary.id}`,
        provider: carrierName || "Airline",
        operatorName: carrierName || "Flight",
        transportType: "Flight",
        vehicleType: "Economy",
        departure: formatTime(leg.departure),
        arrival: formatTime(leg.arrival),
        duration: formatDuration(leg.duration),
        price,
        isGovernment: false,
        isLive: true,
        boardingPoints: originPlace.name
          ? [{ id: `${originCode}_dep`, name: originPlace.name, time: formatTime(leg.departure) }]
          : [],
        droppingPoints: destPlace.name
          ? [{ id: `${destCode}_arr`, name: destPlace.name, time: formatTime(leg.arrival) }]
          : [],
        providerBookingUrl: null,
        routeNote:
          stopCount > 0 ? `${stopCount} stop${stopCount > 1 ? "s" : ""}.` : "Nonstop.",
      };
    })
    .filter(Boolean);
}

module.exports = { isEnabled, searchFlights };
