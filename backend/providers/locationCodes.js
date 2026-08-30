// Station/airport code lookup for the cities Batasari actually
// supports today (see lib/data/destination_data.dart). RailRadar and
// flight APIs need station/IATA codes, not the free-text city names
// the app collects from users - this bridges that gap.
//
// Codes below are typed from general knowledge, not yet confirmed
// against RailRadar's own station-list endpoint - verify once
// RAILRADAR_API_KEY is available and fix any that are wrong.
//
// aliases reuse the same normalized strings server.js already matches
// on elsewhere (see the HYDERABAD array in the /api/transport route).

const LOCATIONS = [
  {
    aliases: [
      "hyderabad",
      "hyderabad, telangana",
      "hyd",
      "secunderabad",
      "hitech city",
      "gachibowli",
    ],
    displayName: "Hyderabad",
    stationCode: "SC", // Secunderabad Junction
    airportCode: "HYD", // Rajiv Gandhi International
  },
  {
    aliases: ["tirupati", "tirumala", "tirupati, andhra pradesh"],
    displayName: "Tirupati",
    stationCode: "TPTY",
    airportCode: "TIR",
  },
  {
    aliases: ["araku", "araku valley", "araku valley, andhra pradesh"],
    displayName: "Araku Valley",
    stationCode: "ARV", // Araku station
    airportCode: "VTZ", // nearest airport is Visakhapatnam, ~115km away
  },
  {
    aliases: [
      "ananthagiri hills",
      "ananthagiri",
      "ananthagiri hills, telangana",
    ],
    displayName: "Ananthagiri Hills",
    stationCode: "VKB", // nearest station is Vikarabad Junction
    airportCode: null, // no airport nearby - flight search always skipped
  },
  {
    aliases: ["vijayawada", "vijayawada, andhra pradesh"],
    displayName: "Vijayawada",
    stationCode: "BZA",
    airportCode: "VGA",
  },
];

// normalizedName must already be passed through server.js's normalize()
// (trim/lowercase/collapse whitespace) - this does exact-then-prefix
// matching, same idiom as the existing CATALOGUE origin/destination
// matching in server.js.
function resolveLocation(normalizedName) {
  if (!normalizedName) return null;

  for (const location of LOCATIONS) {
    const matches = location.aliases.some(
      (alias) => normalizedName === alias || normalizedName.startsWith(alias)
    );

    if (matches) return location;
  }

  return null;
}

module.exports = { resolveLocation };
