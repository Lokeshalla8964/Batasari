import 'package:batasari/services/saved_plans.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Save plan is a toggle (Lokesh's list, item 9): save, unsave by the
/// same plan's id, and Undo saves it back.
void main() {
  SavedPlan plan() => SavedPlan(
    from: "Hyderabad",
    to: "Araku Valley",
    plan: "Coffee plantations and Borra Caves",
    start: DateTime(2026, 10, 17),
    end: DateTime(2026, 10, 18),
    travellers: 2,
    way: "train",
    stay: 1500,
    food: 500,
    local: true,
    skippedPlaces: const [],
    perPerson: 2400,
    savedAt: DateTime.now(),
  );

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test("save, unsave, undo", () async {
    expect(await SavedPlans.save(plan()), isTrue);
    expect((await SavedPlans.load()).map((p) => p.to), ["Araku Valley"]);

    // A second tap builds the plan again; its id is the same.
    await SavedPlans.remove(plan().id);
    expect(await SavedPlans.load(), isEmpty);

    expect(await SavedPlans.save(plan()), isTrue);
    expect(await SavedPlans.load(), hasLength(1));
  });
}
