// Routes the website is allowed to offer.
//
// Not the app's full destination list - the routes that actually
// return buses from /api/transport. Verified against the live API on
// 2026-09-12: of the 13 destinations in destination_data.dart, only
// these three have any bus data at all, and all of them run from
// Hyderabad.
//
// The website offers only these on purpose. The same rule the app's
// Explore tiles follow ("a tile is never shown empty"): a dropdown
// listing all 13 would dead-end 10 of them on "no buses found", which
// reads as a broken site rather than an honest one.
//
// When the supplier integration lands and the backend returns real
// inventory, this file stops being a hand-maintained list - replace it
// with a /api/routes endpoint that reports what the provider actually
// covers. Until then, re-probe before editing:
//
//   curl "$API/api/transport?fromCity=Hyderabad&destination=X\
//   &transportType=bus&departureDate=2026-09-20"
//
// and add a destination here only when it returns a non-empty array.

var ROUTES = {
  "Hyderabad": [
    "Ananthagiri Hills",
    "Tirupati",
    "Araku Valley"
  ]
};
