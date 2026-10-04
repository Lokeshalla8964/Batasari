import 'dart:convert';

import 'package:batasari/services/nearby_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A place as the backend sends it, its distance measured from
/// somewhere else - as a list kept on the server is.
Map<String, dynamic> _place(
  String name,
  double lat,
  double lng, {
  bool notable = false,
}) => {
  "id": "node/${name.hashCode.abs()}",
  "name": name,
  "kind": "Hospital",
  "lat": lat,
  "lng": lng,
  "distanceM": 12345,
  "notable": notable,
};

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {"content-type": "application/json; charset=utf-8"},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Charminar, and a spot half a kilometre north of it.
  const lat = 17.3616;
  const lng = 78.4747;
  const northLat = 17.3661;

  late int calls;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    NearbyService.forget();
    calls = 0;

    NearbyService.client = MockClient((request) async {
      calls++;

      return _json({
        "success": true,
        "attribution": "© OpenStreetMap contributors",
        "places": [
          _place("Far but famous", 17.3900, 78.4747, notable: true),
          _place("Near", 17.3620, 78.4747),
          _place("Middle", 17.3700, 78.4747),
        ],
      });
    });
  });

  test("a fetched list is measured from the traveller", () async {
    final result = await NearbyService.fetch(
      lat: lat,
      lng: lng,
      category: "emergency",
    );

    // Emergency: the nearest help first, famous or not.
    expect(result!.places.map((p) => p.name), ["Near", "Middle", "Far but famous"]);
    expect(result.places.first.distanceM, closeTo(44, 5));
  });

  test("a kept list is shown again at once, with no request", () async {
    await NearbyService.fetch(lat: lat, lng: lng, category: "emergency");
    expect(calls, 1);

    final kept = NearbyService.peek(
      lat: northLat,
      lng: lng,
      category: "emergency",
    );

    expect(kept, isNotNull);
    expect(calls, 1);

    // Measured again from where the traveller is now.
    expect(kept!.places.firstWhere((p) => p.name == "Middle").distanceM, closeTo(434, 10));
    expect(
      NearbyService.isFresh(lat: northLat, lng: lng, category: "emergency"),
      isTrue,
    );

    // Nothing kept for another category, or another city.
    expect(NearbyService.peek(lat: lat, lng: lng, category: "food"), isNull);
    expect(
      NearbyService.peek(lat: 19.076, lng: 72.877, category: "emergency"),
      isNull,
    );
  });

  test("food lists famous places first, then nearest", () async {
    final result = await NearbyService.fetch(lat: lat, lng: lng, category: "food");

    expect(result!.places.map((p) => p.name), ["Far but famous", "Near", "Middle"]);
  });

  test("sights keep the order the server ranked them in", () async {
    final result = await NearbyService.fetch(lat: lat, lng: lng, category: "sights");

    expect(result!.places.map((p) => p.name), ["Far but famous", "Near", "Middle"]);
  });

  test("kept lists survive a restart", () async {
    await NearbyService.fetch(lat: lat, lng: lng, category: "sights");

    // The save is not awaited by fetch.
    await Future<void>.delayed(const Duration(milliseconds: 20));

    NearbyService.forget();
    expect(NearbyService.peek(lat: lat, lng: lng, category: "sights"), isNull);

    await NearbyService.restore();
    expect(NearbyService.peek(lat: lat, lng: lng, category: "sights"), isNotNull);
  });

  test("a failed fetch is null, and keeps nothing", () async {
    NearbyService.client = MockClient((_) async => _json({"success": false}, 502));

    expect(
      await NearbyService.fetch(lat: lat, lng: lng, category: "stays"),
      isNull,
    );
    expect(NearbyService.peek(lat: lat, lng: lng, category: "stays"), isNull);
  });

  test("prefetch fetches each list once, skipping fresh ones", () async {
    await NearbyService.prefetch(lat: lat, lng: lng);
    expect(calls, 4);

    await NearbyService.prefetch(lat: northLat, lng: lng);
    expect(calls, 4);
  });
}
