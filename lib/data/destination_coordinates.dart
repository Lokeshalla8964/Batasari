/// Where each destination actually is, for live nearby places.
///
/// Kept apart from destination_data.dart so that file's content - the
/// descriptions and highlights people wrote - is not tangled up with
/// map points. The backend caches OpenStreetMap answers keyed on these
/// coordinates rounded to two decimals, and the caches for every
/// destination were filled ahead of time from exactly these values: a
/// change here means a fresh (slow) fetch the first time, not a wrong
/// answer.
const Map<String, ({double lat, double lng})> destinationCoordinates = {
  "Ananthagiri Hills": (lat: 17.3197, lng: 77.8664),
  "Tirupati": (lat: 13.6288, lng: 79.4192),
  "Araku Valley": (lat: 18.3273, lng: 82.8756),
  "Warangal": (lat: 17.9689, lng: 79.5941),
  "Srisailam": (lat: 16.0725, lng: 78.8686),
  "Nagarjuna Sagar": (lat: 16.575, lng: 79.312),
  "Gandikota": (lat: 14.8156, lng: 78.2859),
  "Bhadrachalam": (lat: 17.6688, lng: 80.8936),
  "Bhongir": (lat: 17.5105, lng: 78.8889),
  // The falls (Wikipedia), by Kuntala village; it read a point 10 km
  // north-west, at Kumari.
  "Kuntala": (lat: 19.285, lng: 78.503),
  "Gulbarga": (lat: 17.3297, lng: 76.8343),
  "Hyderabad Old City": (lat: 17.3616, lng: 78.4747),
};

({double lat, double lng})? coordinatesFor(String destination) {
  final wanted = destination.trim().toLowerCase();

  for (final entry in destinationCoordinates.entries) {
    if (entry.key.toLowerCase() == wanted) return entry.value;
  }

  return null;
}
