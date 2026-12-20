// ============================================================
// PLACES THE FREE MAPS DON'T HAVE YET
// ============================================================
//
// Famous places that none of the free sources the app reads - OpenStreet-
// Map, Wikidata, Wikipedia - list properly, added by hand so the lists
// that should show them do:
//
// - Swarnagiri Temple, on the Manepally hills at Bhongir (Lokesh, 24 Oct
//   2026: "you missed the famous temples swarnagiri"). On none of them.
// - Lake Front Park, one of HMDA's seven ticketed parks (bpp.hmda.gov.in),
//   on the map only as "bio conversation".
//
// Temples join Temples and Sights; parks join Sights. Each is found by
// name in "Where to meet" too.
//
// Each needs its real position, from the place's Google Maps pin - never
// a guess: a day plan's stop ticks itself when someone gets within 200 m
// of its place, and directions go to exactly this point.

const ADDED_PLACES = [
  // Pin from its Google Maps page, the link Lokesh sent on 24 Oct 2026
  // ("Swarnagiri Sree Venkateswara Swamy Devasthanam").
  {
    name: "Swarnagiri Temple",
    kind: "Temple",
    town: "Bhongir",
    state: "Telangana",
    about: "Sri Venkateswara's temple on the Manepally hills, Bhongir",
    lat: 17.49381,
    lng: 78.85106,
  },
  // Pin from Google Maps ("Lake Front Park"), 24 Oct 2026.
  {
    name: "Lake Front Park",
    kind: "Park",
    town: "Hyderabad",
    state: "Telangana",
    about: "HMDA's park by Hussain Sagar",
    lat: 17.435044,
    lng: 78.466085,
  },
];

function metresBetween(lat1, lng1, lat2, lng2) {
  const toRad = (d) => (d * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;

  return Math.round(2 * 6371000 * Math.asin(Math.sqrt(a)));
}

/// The added places within [radius] metres of [lat], [lng] - only
/// [kinds] when given - as Nearby's places, nearest first.
function addedPlacesNear(lat, lng, radius, { kinds = null } = {}) {
  return ADDED_PLACES.filter((p) => !kinds || kinds.includes(p.kind))
    .map((p) => ({
      id: `added/${p.name.toLowerCase().replace(/[^a-z0-9]+/g, "-")}`,
      name: p.name,
      kind: p.kind,
      town: p.town || null,
      lat: p.lat,
      lng: p.lng,
      distanceM: metresBetween(lat, lng, p.lat, p.lng),
      notable: true,
      description: p.about || (p.town ? `In ${p.town}` : null),
      openingHours: null,
      phone: null,
      website: null,
      whatsapp: null,
    }))
    .filter((p) => p.distanceM <= radius)
    .sort((a, b) => a.distanceM - b.distanceM);
}

/// The added places whose names have [typed] in them, anywhere in
/// India - for Home's search, which looks across the whole country
/// ("swarnagiri" typed in Chennai still finds the temple at Bhongir).
function addedPlacesNamed(typed) {
  const t = String(typed || "").toLowerCase().replace(/\s+/g, " ").trim();

  if (t.length < 2) return [];

  return ADDED_PLACES.filter((p) => p.name.toLowerCase().includes(t)).map((p) => ({
    id: `added/${p.name.toLowerCase().replace(/[^a-z0-9]+/g, "-")}`,
    name: p.name,
    kind: p.kind,
    area: p.town || null,
    state: p.state || null,
    lat: p.lat,
    lng: p.lng,
  }));
}

module.exports = { ADDED_PLACES, addedPlacesNear, addedPlacesNamed };
