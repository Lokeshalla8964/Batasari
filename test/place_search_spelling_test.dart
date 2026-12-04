// flutter test test/place_search_spelling_test.dart
//
// Places are found by the names people use (Lokesh's notes, 3 Dec 2026:
// "not showing some locations of their names"): towns the list used to
// leave out, areas of a city, old names, and the other ways a name is
// spelt in English.

import 'dart:io';

import 'package:batasari/data/india_places.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final tsv = File("assets/data/india_places.tsv").readAsStringSync();

  setUpAll(() {
    IndiaPlaceIndex.use(mergePlaces(indiaPlaces, parsePlaceIndex(tsv)));
  });

  String? first(String q) => searchIndiaPlaces(q).firstOrNull?.name;

  test("towns that were left out for a mandal in their description", () {
    // "town in Kodad mandal of Suryapet district" - the word "mandal"
    // anywhere used to drop it.
    for (final town in [
      "Miryalaguda",
      "Kodad",
      "Bodhan",
      "Tuni",
      "Tandur",
      "Yellandu",
      "Mandapeta",
      "Piduguralla",
      "Karwar",
    ]) {
      expect(first(town), town, reason: town);
    }
  });

  test("towns Wikidata barely covers are in too", () {
    expect(first("Shadnagar"), "Shadnagar");
    expect(first("Narsampet"), "Narsampet");
    expect(first("Paderu"), "Paderu");
  });

  test("areas of a city to start a trip from", () {
    for (final area in [
      "Kukatpally",
      "Gachibowli",
      "Ameerpet",
      "Miyapur",
      "Dilsukhnagar",
      "Banjara Hills",
    ]) {
      expect(first(area), area, reason: area);
    }
  });

  test("old names lead to the city, not a fort or a court", () {
    expect(first("Bangalore"), "Bengaluru");
    expect(first("Bombay"), "Mumbai");
    expect(first("Calcutta"), "Kolkata");
    expect(first("Madras"), "Chennai");
    expect(first("Vizag"), "Visakhapatnam");
    expect(first("Trivandrum"), "Thiruvananthapuram");
    expect(first("Shivamogga"), "Shimoga");
    expect(first("Berhampur"), "Brahmapur");
    expect(first("Samalkot"), "Samarlakota");
  });

  test("a renamed page still answers to the name people know", () {
    // English Wikipedia renamed Mount Abu "Abu Raj" in 2026.
    expect(first("Mount Abu"), "Mount Abu");
    expect(first("Bhongir"), "Bhongir");
  });

  test("other spellings of the same name", () {
    expect(first("Tirupathi"), "Tirupati");
    expect(first("Vishakapatnam"), "Visakhapatnam");
    expect(first("Kanya Kumari"), "Kanyakumari");
    expect(first("LB Nagar"), "L. B. Nagar");
    expect(first("Rajamundry"), "Rajahmundry");
    expect(first("Badrachalam"), "Bhadrachalam");
  });

  test("a letter off in a longer name", () {
    expect(first("Srisailum"), "Srisailam");
    expect(first("Hyderbad"), "Hyderabad");
  });

  test("spelling matches come after real matches", () {
    // Short queries still lead with places that start with them.
    final ra = [for (final p in searchIndiaPlaces("ra")) p.name];
    expect(ra.first, "Rajasthan");
    expect(ra, isNot(contains("Ananthagiri Hills")));
  });

  test("soundKey", () {
    expect(soundKey("tirupathi"), soundKey("tirupati"));
    expect(soundKey("vishakapatnam"), soundKey("visakhapatnam"));
    expect(soundKey("kanya kumari"), soundKey("kanyakumari"));
    expect(soundKey("puttaparthi"), soundKey("puttaparti"));
    expect(soundKey("hyderabad").startsWith("h"), isTrue);
    expect(soundKey("goa"), isNot(soundKey("gaya")));
  });
}
