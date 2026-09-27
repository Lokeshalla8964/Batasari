import 'package:batasari/models/squad_model.dart';
import 'package:batasari/services/squad_service.dart';
import 'package:flutter_test/flutter_test.dart';

SquadMember _m(String id) => SquadMember(
      userId: id,
      fullName: id,
      imageUrl: null,
      upiId: "$id@okaxis",
      role: id == "a" ? "owner" : "member",
    );

SquadExpense _e(String paidBy, double amount) => SquadExpense(
      id: "$paidBy-$amount",
      groupId: "g",
      paidBy: paidBy,
      amount: amount,
      description: "x",
      createdBy: paidBy,
      createdAt: DateTime(2026),
    );

/// Net position per person after applying the settlements: every
/// balance should land on exactly zero.
Map<String, double> _afterSettling(
  List<SquadMember> members,
  List<SquadExpense> expenses,
  List<Settlement> settlements,
) {
  final total = expenses.fold<double>(0, (s, e) => s + e.amount);
  final share = total / members.length;
  final net = <String, double>{for (final m in members) m.userId: -share};

  for (final e in expenses) {
    net[e.paidBy] = (net[e.paidBy] ?? 0) + e.amount;
  }

  for (final s in settlements) {
    net[s.fromUserId] = net[s.fromUserId]! + s.amount;
    net[s.toUserId] = net[s.toUserId]! - s.amount;
  }

  return net;
}

void main() {
  final abc = [_m("a"), _m("b"), _m("c")];

  test("one payer: the other two each owe a third", () {
    final s = SquadService.settlements(members: abc, expenses: [_e("a", 900)]);

    expect(s.length, 2);
    expect(s.every((x) => x.toUserId == "a" && x.amount == 300), isTrue);
  });

  test("uneven split never leaves a stray paisa", () {
    // Rs 100 three ways is 33.34 + 33.33 + 33.33 - doubles would leave
    // Rs 0.01 that nobody can settle.
    final expenses = [_e("a", 100)];
    final s = SquadService.settlements(members: abc, expenses: expenses);

    final owedToA = s.fold<double>(0, (sum, x) => sum + x.amount);
    expect((owedToA * 100).round(), anyOf(6666, 6667));

    for (final v in _afterSettling(abc, expenses, s).values) {
      expect(v.abs(), lessThan(0.011));
    }
  });

  test("two payers net out to the fewest payments", () {
    // a paid 600, b paid 300, c paid nothing: share is 300 each.
    final expenses = [_e("a", 600), _e("b", 300)];
    final s = SquadService.settlements(members: abc, expenses: expenses);

    expect(s.length, 1);
    expect(s.single.fromUserId, "c");
    expect(s.single.toUserId, "a");
    expect(s.single.amount, 300);
  });

  test("everyone paid their share: nothing to settle", () {
    final expenses = [_e("a", 200), _e("b", 200), _e("c", 200)];

    expect(SquadService.settlements(members: abc, expenses: expenses), isEmpty);
  });

  test("no expenses: nothing to settle", () {
    expect(SquadService.settlements(members: abc, expenses: const []), isEmpty);
  });

  test("someone who paid and then left is still owed", () {
    // d paid 300 and left; a, b and c split it.
    final s = SquadService.settlements(members: abc, expenses: [_e("d", 300)]);

    expect(s.length, 3);
    expect(s.every((x) => x.toUserId == "d" && x.amount == 100), isTrue);
  });

  test("large mixed trip balances to zero for everyone", () {
    final five = ["a", "b", "c", "d", "e"].map(_m).toList();
    final expenses = [
      _e("a", 4235.50),
      _e("b", 1200),
      _e("c", 777.77),
      _e("a", 310.25),
      _e("e", 99.99),
    ];

    final s = SquadService.settlements(members: five, expenses: expenses);

    expect(s.length, lessThanOrEqualTo(4));

    for (final v in _afterSettling(five, expenses, s).values) {
      expect(v.abs(), lessThan(0.011));
    }
  });
}
