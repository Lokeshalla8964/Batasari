// Server-side mirror of lib/data/destination_data.dart's nearbyPlaces.
//
// The AI trip planner needs this list so it can build an itinerary out
// of real places instead of inventing ones - the backend has no access
// to the Dart data file, so this is kept in sync by hand. Only the
// fields the planner actually needs (name/type/description/isPaid/
// price) are mirrored; images and icons stay Flutter-side.
//
// Only destinations with real nearbyPlaces data are listed here -
// Vijayawada has bus routes in server.js's demo catalogue but no
// activities data, so AI planning is not offered for it (see
// trip-planner.js, which declines rather than inventing places).

const DESTINATION_ACTIVITIES = {
  "ananthagiri hills": [
    { name: "Ananthagiri View Point", type: "View Point", description: "The best sunrise spot on the hills. Arrive before 6 AM for the mist rolling over the valley.", isPaid: false },
    { name: "Anantha Padmanabha Swamy Temple", type: "Temple", description: "An ancient cave temple believed to date back centuries, set among the trees at the top of the hill.", isPaid: false },
    { name: "Kotepally Reservoir", type: "Lake", description: "A quiet reservoir with boating. Good for an afternoon break between treks.", isPaid: true, price: 150 },
    { name: "Coffee Plantation", type: "Nature", description: "Walk through working coffee plantations. Best right after the rains when everything is green.", isPaid: false },
    { name: "Forest Trail", type: "Nature Trail", description: "A marked walking trail through dense forest. Carry water and start early.", isPaid: false },
  ],
  "tirupati": [
    { name: "Tirumala Temple", type: "Temple", description: "One of the most visited places of worship in the world. Book a darshan slot online well in advance.", isPaid: false },
    { name: "Akasa Ganga", type: "Waterfall", description: "A sacred waterfall a short drive from the main temple, traditionally visited before darshan.", isPaid: false },
    { name: "Papavinasam", type: "Sacred Place", description: "A pilgrimage waterfall in the hills above Tirumala, reached by a short bus ride.", isPaid: false },
    { name: "Srivari Museum", type: "Museum", description: "Temple history, artefacts and a short film on the Tirumala shrine.", isPaid: true, price: 50 },
  ],
  "araku valley": [
    { name: "Borra Caves", type: "Caves", description: "One of India's largest limestone cave systems, lit up inside. Steps are steep and can be slippery.", isPaid: true, price: 100 },
    { name: "Coffee Museum", type: "Museum", description: "The story of Araku coffee from plantation to cup, with a tasting counter at the end.", isPaid: true, price: 60 },
    { name: "Chaparai Waterfalls", type: "Waterfall", description: "A wide natural rock stream rather than a tall fall - shallow enough to walk into.", isPaid: false },
    { name: "Galikonda View Point", type: "View Point", description: "The highest viewpoint in the valley. Often above the cloud line.", isPaid: false },
    { name: "Tribal Museum", type: "Museum", description: "Dwellings, tools and dress of the valley's tribal communities, with occasional live Dhimsa performances.", isPaid: true, price: 40 },
  ],
};

function normalize(value) {
  return (value || "").toString().trim().toLowerCase().replace(/\s+/g, " ");
}

/// Matches the same loose/prefix convention server.js's transport
/// catalogue already uses, so "Ananthagiri" or "Tirumala" both resolve.
function activitiesFor(destinationName) {
  const key = normalize(destinationName);

  for (const [name, activities] of Object.entries(DESTINATION_ACTIVITIES)) {
    if (key === name || key.startsWith(name) || name.startsWith(key)) {
      return activities;
    }
  }

  return null;
}

module.exports = { activitiesFor };
