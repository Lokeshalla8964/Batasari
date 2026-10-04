import 'dart:io';

import 'package:batasari/data/destination_data.dart';
import 'package:batasari/data/india_places.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final tsv = File("assets/data/india_places.tsv").readAsStringSync();

  setUpAll(() {
    IndiaPlaceIndex.use(mergePlaces(indiaPlaces, parsePlaceIndex(tsv)));
  });

  List<String> names(String q, [int limit = 8]) => [
    for (final p in searchIndiaPlaces(q, limit: limit)) p.name,
  ];

  test("the index holds thousands of places, each with a position and id", () {
    final places = parsePlaceIndex(tsv);

    expect(places.length, greaterThan(3000));
    expect(
      places.every((p) => p.lat != null && p.lng != null && p.wikidata != null),
      isTrue,
    );
    expect(places.where((p) => p.kindLabel == "State").length, greaterThan(25));
  });

  test("two letters offer the best-known places starting with them", () {
    final ra = names("ra");

    expect(ra.first, "Rajasthan");
    expect(ra, containsAll(["Raipur", "Ranchi", "Rajkot"]));
    expect(names("ra", 40), contains("Rameswaram"));

    // Never a match inside a word.
    expect(ra, isNot(contains("Ananthagiri Hills")));
    expect(names("go", 40), isNot(contains("Ongole")));
  });

  test("old names find a place, under the name people use", () {
    expect(names("bangalore").first, "Bengaluru");
    expect(names("bombay").first, "Mumbai");
    expect(names("rajamahendravaram").first, "Rajahmundry");
  });

  test("a hand-picked place takes the index's position and id", () {
    final ooty = IndiaPlaceIndex.named("Ooty")!;

    expect(ooty.wikidata, isNotNull);
    expect(ooty.lat, closeTo(11.4, 0.3));
    expect(ooty.lng, closeTo(76.7, 0.3));
  });

  test("a later word in a name matches too", () {
    expect(names("kutch", 3), containsAll(["Kutch", "Rann of Kutch"]));
  });

  test("a place named in full is recognised for its famous sights", () {
    expect(exactIndiaPlace("goa")?.kindLabel, "State");
    expect(exactIndiaPlace("Bombay")?.name, "Mumbai");
    expect(exactIndiaPlace("go"), isNull);
  });

  test("a place's photo comes straight from Wikimedia, with its page", () {
    final charminar = IndiaPlaceIndex.named("Charminar")!;

    expect(
      charminar.photoUrl(120),
      "https://upload.wikimedia.org/wikipedia/commons/thumb/d/d1/"
      "Charminar-Pride_of_Hyderabad.jpg/120px-Charminar-Pride_of_Hyderabad.jpg",
    );
    expect(charminar.photoPage, startsWith("https://commons.wikimedia.org/wiki/File:"));

    // Most places have one; maps and emblems never count as a photo.
    final places = parsePlaceIndex(tsv);
    expect(places.where((p) => p.photo != null).length, greaterThan(2500));
    expect(places.any((p) => (p.photo ?? "").toLowerCase().endsWith(".svg")), isFalse);
  });

  test("guides match the start of a word, never the middle", () {
    List<String> guides(String q) => [
      for (final d in destinations)
        if (d.matchesQuery(q)) d.name,
    ];

    expect(guides("ra"), isEmpty);
    expect(guides("ana"), contains("Ananthagiri Hills"));
    expect(guides("caves"), contains("Araku Valley"));
  });
}
