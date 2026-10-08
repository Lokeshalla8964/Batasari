import 'package:batasari/services/saved_plans.dart';
import 'package:batasari/services/transport_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group("TransportHub.parse", () {
    test("reads code, name and km", () {
      final hub = TransportHub.parse("code=AWY&name=Aluva&km=45");

      expect(hub?.code, "AWY");
      expect(hub?.name, "Aluva");
      expect(hub?.km, 45);
    });

    test("names with spaces and brackets survive", () {
      final hub = TransportHub.parse("code=GOI&name=Goa+%28Dabolim%29&km=30");

      expect(hub?.name, "Goa (Dabolim)");
    });

    test("no km: unknown distance", () {
      expect(TransportHub.parse("code=IXL&name=Leh")?.km, isNull);
    });

    test("missing or broken headers are nothing", () {
      expect(TransportHub.parse(null), isNull);
      expect(TransportHub.parse(""), isNull);
      expect(TransportHub.parse("name=Aluva"), isNull);
      expect(TransportHub.parse("code=&name=Aluva"), isNull);
    });

    test("a missing name falls back to the code", () {
      expect(TransportHub.parse("code=SC")?.name, "SC");
    });
  });

  group("SavedPlan", () {
    Map<String, dynamic> saved(Map<String, dynamic> extra) => {
      "from": "Hyderabad",
      "to": "Munnar",
      "start": "2026-11-07T00:00:00.000",
      "end": "2026-11-08T00:00:00.000",
      "travellers": 2,
      "way": "bus",
      "local": true,
      "skippedPlaces": <String>[],
      "perPerson": 4200,
      "savedAt": "2026-10-08T10:00:00.000",
      ...extra,
    };

    test("plans saved before budgets keep what their choices cost", () {
      final plan = SavedPlan.fromJson(
        saved({"stay": 1, "food": 2, "extras": 300}),
      );

      expect(plan?.stay, 2500);
      expect(plan?.food, 1500);
    });

    test("an old 'left out' stays left out", () {
      final plan = SavedPlan.fromJson(saved({"stay": null, "food": null}));

      expect(plan?.stay, isNull);
      expect(plan?.food, isNull);
    });

    test("budgets saved now come back as they were", () {
      final plan = SavedPlan.fromJson(saved({"v": 2, "stay": 1800, "food": 1}));

      expect(plan?.stay, 1800);
      expect(plan?.food, 1);
    });

    test("saving writes budgets, marked as such", () {
      final plan = SavedPlan.fromJson(
        saved({"v": 2, "stay": 1800, "food": 700}),
      )!;
      final again = SavedPlan.fromJson(plan.toJson());

      expect(plan.toJson()["v"], 2);
      expect(plan.toJson().containsKey("extras"), isFalse);
      expect(again?.stay, 1800);
      expect(again?.food, 700);
    });
  });
}
