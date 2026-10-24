// ============================================================
// FAMOUS TEMPLES THE FREE MAPS DON'T HAVE YET
// ============================================================
//
// Lokesh, 24 Oct 2026: "you missed the famous temples swarnagiri and
// still more". Swarnagiri, on the Manepally hills at Bhongir, is on none
// of the free sources the app reads - OpenStreetMap, Wikidata, Wikipedia
// (checked that day) - so no list could show it. The temples here are
// added to Temples and to Sights wherever they're within reach, marked
// famous, so they lead the list.
//
// Each needs its real position, from the temple's Google Maps pin - never
// a guess: a day plan's stop ticks itself when someone gets within 200 m
// of its place, and directions go to exactly this point.

const FAMOUS_TEMPLES = [
  // Pin from its Google Maps page, the link Lokesh sent on 24 Oct 2026
  // ("Swarnagiri Sree Venkateswara Swamy Devasthanam").
  {
    name: "Swarnagiri Temple",
    town: "Bhongir",
    about: "Sri Venkateswara's temple on the Manepally hills, Bhongir",
    lat: 17.49381,
    lng: 78.85106,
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

/// The famous temples within [radius] metres of [lat], [lng], as Nearby's
/// places, nearest first.
function famousTemplesNear(lat, lng, radius) {
  return FAMOUS_TEMPLES.map((t) => ({
    id: `famous/${t.name.toLowerCase().replace(/[^a-z0-9]+/g, "-")}`,
    name: t.name,
    kind: "Temple",
    town: t.town || null,
    lat: t.lat,
    lng: t.lng,
    distanceM: metresBetween(lat, lng, t.lat, t.lng),
    notable: true,
    description: t.about || (t.town ? `Famous temple at ${t.town}` : "Famous temple"),
    openingHours: null,
    phone: null,
    website: null,
    whatsapp: null,
  }))
    .filter((p) => p.distanceM <= radius)
    .sort((a, b) => a.distanceM - b.distanceM);
}

module.exports = { FAMOUS_TEMPLES, famousTemplesNear };
