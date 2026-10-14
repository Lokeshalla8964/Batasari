import 'package:batasari/data/destination_data.dart';
import 'package:batasari/models/destination_model.dart';
import 'package:batasari/models/guide_budget.dart';
import 'package:flutter_test/flutter_test.dart';

/// The trip guide's Budget box, worked out from where you are (Lokesh's
/// list, item 18) - the same figures the picture he approved showed.
void main() {
  Destination guide(String name) =>
      destinations.firstWhere((d) => d.name == name);

  test("Bhongir from 50 km: the rock climb is an extra, not added", () {
    final b = GuideBudget.of(guide("Bhongir"), kmFromYou: 50);

    expect(b.days, 1);
    expect(b.travel, (110, 200));
    expect(b.tickets, 25);
    expect(b.extras.map((p) => p.name), contains("Rock Climbing Site"));
    expect(b.total, (700, 1000));
    expect(b.label, "₹700 – 1,000");
  });

  test("Hyderabad Old City from 20 km: no bus, just autos", () {
    final b = GuideBudget.of(guide("Hyderabad Old City"), kmFromYou: 20);

    expect(b.travel, (0, 0));
    expect(b.tickets, 45);
    expect(b.label, "₹600 – 800");
  });

  test("Araku Valley costs less from Visakhapatnam than from Hyderabad", () {
    final near = GuideBudget.of(guide("Araku Valley"), kmFromYou: 115);
    final far = GuideBudget.of(guide("Araku Valley"), kmFromYou: 620);

    expect(near.nights, 1);
    expect(near.label, "₹2,100 – 3,000");
    expect(far.label, "₹3,200 – 5,000");
  });

  test("without your location: the costs there, plus travel", () {
    final b = GuideBudget.of(guide("Bhongir"));

    expect(b.knowsTravel, isFalse);
    expect(b.label, "₹600 – 800 + travel");
  });

  test("days come from the guide's duration", () {
    expect(GuideBudget.daysOf("1 Day"), 1);
    expect(GuideBudget.daysOf("2 Days"), 2);
    expect(GuideBudget.daysOf("Half a day"), 1);
  });
}
