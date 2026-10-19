import 'package:batasari/models/companion_trip_model.dart';
import 'package:batasari/services/nearby_service.dart';
import 'package:batasari/widgets/fun_places.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  LivePlace place(String kind, {String? website, String? whatsapp}) =>
      LivePlace.fromJson({
        "id": "node/1",
        "name": "Test place",
        "kind": kind,
        "lat": 17.4,
        "lng": 78.4,
        "website": website,
        "whatsapp": whatsapp,
      });

  test("every kind the server sends has a Fun group", () {
    expect(funGroupOf("Amusement park").title, "Amusement & water parks");
    expect(funGroupOf("Water park").title, "Amusement & water parks");
    expect(funGroupOf("Zoo").title, "Zoos & wildlife");
    expect(funGroupOf("Go-karting").title, "Go-karting");
    expect(funGroupOf("Escape room").title, "Bowling & games");
    expect(funGroupOf("Snow & ice").title, "Snow & ice");
    expect(funGroupOf("Boating").title, "Boating");
    expect(funGroupOf("Something new").title, "Bowling & games");
  });

  test("a day out planned from a place is one Plan a day out knows", () {
    for (final kind in [
      "Amusement park",
      "Go-karting",
      "Bowling",
      "Zoo",
      "Boating",
      "Snow & ice",
    ]) {
      expect(CompanionTrip.activities, contains(funActivityOf(kind)));
    }
    expect(funActivityOf("Go-karting"), "Go-karting");
  });

  test("WhatsApp opens through wa.me; a page names what it is", () {
    final p = place("Go-karting", whatsapp: "919876543210");
    expect(p.whatsappLink, "https://wa.me/919876543210");
    expect(place("Zoo").whatsappLink, isNull);

    expect(
      place("Zoo", website: "https://zoo.example/").websiteLabel,
      "Website",
    );
    expect(
      place("Bowling", website: "https://www.instagram.com/lanes").websiteLabel,
      "Instagram",
    );
    expect(
      place("Bowling", website: "https://facebook.com/lanes").websiteLabel,
      "Facebook",
    );
  });

  test("the WhatsApp number survives being kept on the phone", () {
    final p = place("Go-karting", whatsapp: "919876543210");
    expect(LivePlace.fromJson(p.toJson()).whatsapp, "919876543210");
    expect(p.measuredFrom(17.3, 78.5).whatsapp, "919876543210");
  });
}
