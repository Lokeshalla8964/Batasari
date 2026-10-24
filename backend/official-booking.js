// ============================================================
// OFFICIAL BOOKING PAGES
// ============================================================
//
// A place's own booking page, as "Book tickets" wherever the place shows:
// Near you, Plan a day out's "Pick a place", a day plan's stops and the
// place's page (Lokesh, 24 Oct 2026, with a photo of the QR code on the
// board at Kothwalguda Eco Park: "with the online booking").
//
// Only pages checked by hand, run by whoever runs the place:
//
// - HMDA's park passes, bpp.hmda.gov.in/book: the address in that QR
//   code, on HMDA's own government domain. On 24 Oct 2026 it sold tickets
//   for the seven parks below. Each is matched by its name AND where it
//   is - the map's spot, checked against Google Maps - so a "Lake View
//   Park" in another city never gets HMDA's page.

const HMDA = { url: "https://bpp.hmda.gov.in/book", by: "HMDA" };

const PAGES = [
  // Around Hussain Sagar.
  { name: /^sanjeevaiah park\b/i, lat: 17.432, lng: 78.4758, ...HMDA },
  { name: /^lumbini park\b/i, lat: 17.4097, lng: 78.4728, ...HMDA },
  { name: /^n\.?\s?t\.?\s?r\.?\s+gardens?\b/i, lat: 17.4125, lng: 78.4688, ...HMDA },
  { name: /^lake\s?view park\b/i, lat: 17.4145, lng: 78.4638, ...HMDA },
  // Not on the map by this name (it says "bio conversation"): added
  // in added-places.js, at Google Maps' spot.
  { name: /^lake\s?front park\b/i, lat: 17.435, lng: 78.4661, ...HMDA },
  // "Gandipet Lake park" on the map, "Gandipet Landscape Park" on Google.
  { name: /\bgandipet\b.*\b(park|garden)\b/i, lat: 17.3817, lng: 78.3169, ...HMDA },
  // Himayatsagar Eco Hill Park at Kothwalguda: "Eco Park Hyderabad" on
  // the map, 40 m from Google Maps' pin.
  { name: /\beco\s(hill\s)?park\b|\bkothwalguda\b/i, lat: 17.3159, lng: 78.3731, ...HMDA },
];

// A park is big: its spot on the map can be its middle or its gate.
const WITHIN_M = 1500;

// The park itself - not the metro station, bus stop or restaurant named
// after it. A place without a kind (a day plan's stop) is matched on its
// name and spot alone.
const PLACE_KINDS = new Set([
  "Park", "Garden", "Nature reserve", "Attraction", "Lake", "Boating",
  "Amusement park", "Water park", "Viewpoint", "Picnic spot", "Place",
  "Heritage site", "Monument",
]);

function metresBetween(lat1, lng1, lat2, lng2) {
  const toRad = (d) => (d * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;

  return Math.round(2 * 6371000 * Math.asin(Math.sqrt(a)));
}

/// The official booking page of [place] ({ name, lat, lng, kind? }) as
/// { booking, bookingBy }, or null.
function bookingFor(place) {
  const name = String(place?.name || "").trim();
  const lat = Number(place?.lat);
  const lng = Number(place?.lng);

  if (!name || !Number.isFinite(lat) || !Number.isFinite(lng)) return null;
  if (place.kind && !PLACE_KINDS.has(place.kind)) return null;

  const page = PAGES.find(
    (p) => p.name.test(name) && metresBetween(lat, lng, p.lat, p.lng) <= WITHIN_M
  );

  return page ? { booking: page.url, bookingBy: page.by } : null;
}

/// [places] with each one's official booking page, where it has one.
function withBooking(places) {
  return (places || []).map((p) => {
    const found = bookingFor(p);
    return found ? { ...p, ...found } : p;
  });
}

module.exports = { bookingFor, withBooking, _pages: PAGES };
